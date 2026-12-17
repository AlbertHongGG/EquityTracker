import 'package:equity_tracker/features/ai/domain/entities/receipt_title_normalize_scope.dart';
import 'package:equity_tracker/features/ai/domain/entities/title_correction_item.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/ai/domain/services/merchant_grouper.dart';
import 'package:equity_tracker/features/ai/domain/workflows/i_ai_workflow.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_descriptor.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/batch_merchant_name_agent/batch_merchant_name_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/batch_merchant_name_agent/batch_merchant_name_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/map/i_map_search_service.dart';

class ReceiptTitleNormalizeWorkflow implements IAIWorkflow {
  static const int _chunkSize = 10;

  final ILedgerGateway ledgerGateway;
  final BatchMerchantNameAgent merchantNameAgent;
  final IMapSearchService mapSearchService;
  final bool isGoogleMapEnabled;
  final MerchantGrouper merchantGrouper;
  final ReceiptTitleNormalizeScope scope;

  ReceiptTitleNormalizeWorkflow({
    required this.ledgerGateway,
    required this.merchantNameAgent,
    required this.mapSearchService,
    required this.isGoogleMapEnabled,
    this.merchantGrouper = const MerchantGrouper(),
    this.scope = ReceiptTitleNormalizeScope.taiwanInvoice,
  });

  @override
  WorkflowDescriptor get descriptor => const WorkflowDescriptor(
        intent: AIIntent.normalizeReceiptTitles,
        displayName: '台灣發票店名智慧修正',
        description:
            '使用者希望將類別為「發票」且幣別為新台幣（TWD）的台灣電子發票記帳項目，依據營業人名稱、統一編號與地址資訊，批次判別並修正為真實店名（例如將「統一超商股份有限公司…」修正為「7-ELEVEN 大龍門市」）。不處理外幣或國外收據。',
        examples: [
          '幫我把發票的名稱修正為真實店名',
          '整理台灣發票店名',
          '把台幣發票項目的營業人名稱改成實際店家',
        ],
      );

  @override
  Future<WorkflowStepResult> start(
    String userInput, {
    void Function(String step)? onProgress,
  }) async {
    onProgress?.call(
      '正在搜尋類別為「${scope.categoryName}」且幣別為 ${scope.currencyDisplayLabel} 的記帳項目...',
    );
    final invoiceCat = await ledgerGateway.findCategoryByName(
      scope.categoryName,
      isExpense: scope.isExpense,
    );

    if (invoiceCat == null) {
      return WorkflowCompleted(
        message: '系統目前沒有找到「${scope.categoryName}」這個類別，無需進行名稱修正。',
      );
    }

    final invoiceTransactions = await ledgerGateway.queryTransactions(
      scope.toQueryCriteria(invoiceCat.id),
    );

    if (invoiceTransactions.isEmpty) {
      return WorkflowCompleted(
        message:
            '目前沒有任何${scope.currencyDisplayLabel}的「${scope.categoryName}」記帳項目需要修正名稱。',
      );
    }

    // 1. 確定性營業人指紋去重分組
    final groups = merchantGrouper.group(invoiceTransactions);
    if (groups.isEmpty) {
      return const WorkflowCompleted(
        message: '發票項目皆缺少營業人與標題線索，無法辨識店名。',
      );
    }

    onProgress?.call(
      '共找到 ${invoiceTransactions.length} 筆發票（歸併為 ${groups.length} 組不重複營業人）...',
    );

    // 2. 兩段式地圖實證檢索（若已啟用 Google Map）
    final candidates = <MerchantResolutionCandidate>[];
    for (var i = 0; i < groups.length; i++) {
      final group = groups[i];
      List<StoreSearchResult> mapResults = const [];

      if (isGoogleMapEnabled && group.primaryMapQuery != null) {
        onProgress?.call(
          '正在查詢地圖實證 (${i + 1}/${groups.length}): ${group.merchantInfo.name ?? group.sampleTitle}...',
        );
        mapResults = await mapSearchService.search(group.primaryMapQuery!);

        // 若主查詢查無結果且具備地址，改以純地址擴大搜尋該門牌真實店家
        if (mapResults.isEmpty && group.fallbackMapQuery != null) {
          mapResults = await mapSearchService.search(group.fallbackMapQuery!);
        }
      }

      candidates.add(
        MerchantResolutionCandidate(
          groupKey: group.groupKey,
          originalTitle: group.sampleTitle,
          merchantInfo: group.merchantInfo,
          mapCandidates: mapResults,
        ),
      );
    }

    // 3. 分批呼叫 BatchMerchantNameAgent 判別真實店名
    final proposalByGroup = <String, MerchantNameProposal>{};
    for (var i = 0; i < candidates.length; i += _chunkSize) {
      final end = (i + _chunkSize > candidates.length)
          ? candidates.length
          : i + _chunkSize;
      final chunk = candidates.sublist(i, end);

      onProgress?.call(
        '正在判別第 ${i + 1} ~ $end 組營業人真實店名 (共 ${candidates.length} 組)...',
      );

      final proposals = await merchantNameAgent.execute(
        BatchMerchantNameInput(candidates: chunk),
      );
      for (final prop in proposals) {
        proposalByGroup[prop.groupKey] = prop;
      }
    }

    // 4. 確定性驗收過濾：排除 low confidence、空值與未變更項目
    final txIdToNewTitle = <int, String>{};
    final correctionItems = <TitleCorrectionItem>[];

    for (final group in groups) {
      final proposal = proposalByGroup[group.groupKey];
      if (proposal == null ||
          proposal.resolvedName == null ||
          proposal.confidence == MerchantConfidence.low) {
        continue;
      }

      final newTitle = proposal.resolvedName!.trim();
      if (newTitle.isEmpty) continue;

      for (final tx in group.transactions) {
        final oldTitle = tx.title.trim();
        if (oldTitle == newTitle) continue;

        txIdToNewTitle[tx.id] = newTitle;
        correctionItems.add(
          TitleCorrectionItem(
            transactionId: tx.id,
            oldTitle: oldTitle,
            newTitle: newTitle,
            note: tx.note,
            money: tx.money,
            categoryId: tx.categoryId,
            date: tx.date,
            reason: proposal.reason.isNotEmpty ? proposal.reason : null,
          ),
        );
      }
    }

    if (txIdToNewTitle.isEmpty) {
      return const WorkflowCompleted(
        message: '發票營業人分析完畢，所有項目皆已為合適名稱或暫無足夠實證可修正。',
      );
    }

    // 5. 透過 ILedgerGateway 執行原子批次更新標題
    onProgress?.call('正在儲存 ${txIdToNewTitle.length} 筆修正後的店名...');
    await ledgerGateway.batchUpdateTitles(txIdToNewTitle);

    return WorkflowCompleted(
      message: '已修正 **${correctionItems.length} 筆**發票店家名稱。',
      payload: TitleCorrectionAttachment(correctionItems),
    );
  }

  @override
  Future<WorkflowStepResult> resume(
    String userReply,
    WorkflowSuspendedState suspendedState, {
    void Function(String step)? onProgress,
  }) async {
    return const WorkflowFailed('發票店名修正為一次性批次處理，無需補充回覆。');
  }
}
