import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/application/workflows/receipt_title_normalize/receipt_title_normalize_workflow.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_merchant_info.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_update.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/batch_merchant_name_agent/batch_merchant_name_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/batch_merchant_name_agent/batch_merchant_name_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/map/i_map_search_service.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class _FakeAIProvider implements AIProvider {
  @override
  String get name => 'fake';

  @override
  String get model => 'fake-model';

  @override
  Future<GenerateResponse> generate(GenerateRequest request) async =>
      GenerateResponse(text: '[]');

  @override
  Stream<GenerateResponse> generateStream(GenerateRequest request) async* {
    yield GenerateResponse(text: '[]');
  }
}

class _FakeBatchMerchantNameAgent extends BatchMerchantNameAgent {
  List<MerchantNameProposal> mockProposals = [];
  BatchMerchantNameInput? lastInput;
  int callCount = 0;

  _FakeBatchMerchantNameAgent() : super(_FakeAIProvider());

  @override
  Future<List<MerchantNameProposal>> execute(
    BatchMerchantNameInput input, {
    void Function(String)? onChunk,
  }) async {
    callCount++;
    lastInput = input;
    return mockProposals;
  }
}

class _FakeMapSearchService implements IMapSearchService {
  final Map<String, List<StoreSearchResult>> responsesByQuery = {};
  final List<String> searchedQueries = [];

  @override
  Future<List<StoreSearchResult>> search(String query) async {
    searchedQueries.add(query);
    return responsesByQuery[query] ?? const [];
  }
}

class _MockLedgerGateway implements ILedgerGateway {
  AICategoryRef? invoiceCategory;
  List<AITransactionSummary> invoiceTransactions = [];
  TransactionQueryCriteria? lastQueryCriteria;
  Map<int, String>? lastBatchTitleUpdates;

  @override
  Future<AICategoryRef?> findCategoryByName(
    String name, {
    bool? isExpense,
  }) async =>
      name == '發票' ? invoiceCategory : null;

  @override
  Future<List<AICategoryRef>> getActiveCategories({bool? isExpense}) async =>
      const [];

  @override
  Future<List<AITransactionSummary>> queryTransactions(
    TransactionQueryCriteria criteria,
  ) async {
    lastQueryCriteria = criteria;
    if (invoiceCategory == null) return const [];
    return invoiceTransactions.where((tx) {
      if (criteria.categoryIds.isNotEmpty &&
          !criteria.categoryIds.contains(tx.categoryId)) {
        return false;
      }
      if (criteria.currencyCode != null &&
          tx.money.currencyCode != criteria.currencyCode) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<List<AITransactionSummary>> queryTransactionsForAnalysis(
    LedgerQueryPlan plan, {
    int limit = 2000,
  }) async =>
      const [];

  @override
  Future<List<AITransactionViewItem>> createTransactions(
    List<AITransactionDraft> drafts,
  ) async =>
      const [];

  @override
  Future<void> batchUpdateCategories(
    Map<int, String> txIdToNewCategoryId,
  ) async {}

  @override
  Future<void> batchUpdateTransactions(
    List<AITransactionUpdate> updates,
  ) async {}

  @override
  Future<void> batchUpdateTitles(Map<int, String> txIdToNewTitle) async {
    lastBatchTitleUpdates = Map<int, String>.from(txIdToNewTitle);
  }

  @override
  Future<void> batchDeleteTransactions(List<int> transactionIds) async {}
}

void main() {
  group('ReceiptTitleNormalizeWorkflow Tests', () {
    late _MockLedgerGateway gateway;
    late _FakeBatchMerchantNameAgent agent;
    late _FakeMapSearchService mapService;
    late ReceiptTitleNormalizeWorkflow workflow;

    setUp(() {
      gateway = _MockLedgerGateway();
      agent = _FakeBatchMerchantNameAgent();
      mapService = _FakeMapSearchService();
      workflow = ReceiptTitleNormalizeWorkflow(
        ledgerGateway: gateway,
        merchantNameAgent: agent,
        mapSearchService: mapService,
        isGoogleMapEnabled: true,
      );
    });

    test('無發票類別或無發票交易時，安全回傳提示不呼叫地圖與 Agent', () async {
      gateway.invoiceCategory = null;
      final res1 = await workflow.start('整理發票店名');
      expect((res1 as WorkflowCompleted).message, contains('沒有找到「發票」'));
      expect(mapService.searchedQueries, isEmpty);
      expect(agent.callCount, 0);

      gateway.invoiceCategory = const AICategoryRef(id: 'cat_inv', name: '發票');
      gateway.invoiceTransactions = [];
      final res2 = await workflow.start('整理發票店名');
      expect((res2 as WorkflowCompleted).message, contains('新台幣 (TWD)'));
      expect(gateway.lastQueryCriteria?.currencyCode, 'TWD');
      expect(gateway.lastQueryCriteria?.categoryIds, ['cat_inv']);
      expect(gateway.lastQueryCriteria?.isExpense, isTrue);
      expect(agent.callCount, 0);
    });

    test('同營業人多筆發票去重只查一次地圖，主查詢失敗時自動以純地址擴大搜尋，並批次更新全部所屬交易', () async {
      final txDate = DateTime(2026, 10, 21);
      gateway.invoiceCategory = const AICategoryRef(id: 'cat_inv', name: '發票');

      const sevenElevenMerchant = AIMerchantInfo(
        name: '統一超商股份有限公司台北市第一五七分公司',
        taxId: '27254321',
        address: '台北市大同區大龍街100號',
      );
      gateway.invoiceTransactions = [
        AITransactionSummary(
          id: 1,
          title: '統一超商股份有限公司台北市第一五七分公司',
          money: Money(minorUnits: 39, currencyCode: 'TWD'),
          categoryId: 'cat_inv',
          date: txDate,
          merchantInfo: sevenElevenMerchant,
        ),
        AITransactionSummary(
          id: 2,
          title: '統一超商股份有限公司台北市第一五七分公司',
          money: Money(minorUnits: 75, currencyCode: 'TWD'),
          categoryId: 'cat_inv',
          date: txDate,
          merchantInfo: sevenElevenMerchant,
        ),
      ];

      // 模擬主查詢查無結果，純地址備援查詢命中 7-ELEVEN 大龍門市
      mapService.responsesByQuery['台北市大同區大龍街100號'] = [
        StoreSearchResult(
          name: '7-ELEVEN 大龍門市',
          address: '103台灣台北市大同區大龍街100號',
          rating: 4.2,
          userRatingsTotal: 120,
          types: ['convenience_store'],
        ),
      ];

      agent.mockProposals = const [
        MerchantNameProposal(
          groupKey: 'G1',
          resolvedName: '7-ELEVEN 大龍門市',
          confidence: MerchantConfidence.high,
          reason: '依地址與統一超商營業人比對地圖實證',
        ),
      ];

      final result = await workflow.start('修正發票店名');

      // 兩筆同營業人發票，只做 1 組主查詢 + 1 次純地址備援查詢
      expect(mapService.searchedQueries, [
        '統一超商台北市 台北市大同區大龍街100號',
        '台北市大同區大龍街100號',
      ]);
      expect(agent.callCount, 1);
      expect(agent.lastInput?.candidates.length, 1);
      expect(agent.lastInput?.candidates.first.mapCandidates.first.name,
          '7-ELEVEN 大龍門市');

      // 驗證兩筆交易皆被原子更新為 7-ELEVEN 大龍門市
      expect(gateway.lastBatchTitleUpdates, {
        1: '7-ELEVEN 大龍門市',
        2: '7-ELEVEN 大龍門市',
      });

      expect(result, isA<WorkflowCompleted>());
      final completed = result as WorkflowCompleted;
      expect(completed.message, contains('已修正 **2 筆**發票店家名稱'));
      expect(completed.payload, isA<TitleCorrectionAttachment>());

      final attachment = completed.payload as TitleCorrectionAttachment;
      expect(attachment.items.length, 2);
      expect(attachment.items.first.oldTitle, '統一超商股份有限公司台北市第一五七分公司');
      expect(attachment.items.first.newTitle, '7-ELEVEN 大龍門市');
      expect(attachment.items.first.date, txDate);
    });

    test('低信心 (low)、空值或與原標題相同時安全略過，不執行無效寫入', () async {
      gateway.invoiceCategory = const AICategoryRef(id: 'cat_inv', name: '發票');
      gateway.invoiceTransactions = [
        AITransactionSummary(
          id: 10,
          title: '某神秘商行',
          money: Money(minorUnits: 200, currencyCode: 'TWD'),
          categoryId: 'cat_inv',
          date: DateTime(2026, 10, 21),
          merchantInfo: const AIMerchantInfo(name: '某神秘商行'),
        ),
      ];

      agent.mockProposals = const [
        MerchantNameProposal(
          groupKey: 'G1',
          resolvedName: '亂猜店名',
          confidence: MerchantConfidence.low,
          reason: '無實證',
        ),
      ];

      final result = await workflow.start('修正發票店名');
      expect(gateway.lastBatchTitleUpdates, isNull);
      expect((result as WorkflowCompleted).message, contains('暫無足夠實證可修正'));
    });

    test('未啟用 Google Map 時不呼叫地圖 API，仍可依高度確定品牌正常降級運作', () async {
      final noMapWorkflow = ReceiptTitleNormalizeWorkflow(
        ledgerGateway: gateway,
        merchantNameAgent: agent,
        mapSearchService: mapService,
        isGoogleMapEnabled: false,
      );
      gateway.invoiceCategory = const AICategoryRef(id: 'cat_inv', name: '發票');
      gateway.invoiceTransactions = [
        AITransactionSummary(
          id: 20,
          title: '統一超商股份有限公司',
          money: Money(minorUnits: 50, currencyCode: 'TWD'),
          categoryId: 'cat_inv',
          date: DateTime(2026, 10, 21),
          merchantInfo: const AIMerchantInfo(name: '統一超商股份有限公司'),
        ),
      ];

      agent.mockProposals = const [
        MerchantNameProposal(
          groupKey: 'G1',
          resolvedName: '7-ELEVEN',
          confidence: MerchantConfidence.medium,
          reason: '統一超商標準品牌名',
        ),
      ];

      final result = await noMapWorkflow.start('修正發票店名');

      expect(mapService.searchedQueries, isEmpty);
      expect(gateway.lastBatchTitleUpdates, {20: '7-ELEVEN'});
      expect((result as WorkflowCompleted).payload,
          isA<TitleCorrectionAttachment>());
    });

    test('同時存在台幣台灣發票與外幣收據時，僅處理 TWD 項目，外幣完全隔離不送地圖與 LLM', () async {
      final txDate = DateTime(2026, 10, 21);
      gateway.invoiceCategory = const AICategoryRef(id: 'cat_inv', name: '發票');
      gateway.invoiceTransactions = [
        AITransactionSummary(
          id: 1,
          title: '統一超商股份有限公司',
          money: Money(minorUnits: 50, currencyCode: 'TWD'),
          categoryId: 'cat_inv',
          date: txDate,
          merchantInfo: const AIMerchantInfo(name: '統一超商股份有限公司'),
        ),
        AITransactionSummary(
          id: 2,
          title: 'LAWSON SHIBUYA',
          money: Money(minorUnits: 500, currencyCode: 'JPY'),
          categoryId: 'cat_inv',
          date: txDate,
          merchantInfo: const AIMerchantInfo(name: 'LAWSON SHIBUYA'),
        ),
        AITransactionSummary(
          id: 3,
          title: 'TRADER JOES #102',
          money: Money(minorUnits: 1299, currencyCode: 'USD'),
          categoryId: 'cat_inv',
          date: txDate,
          merchantInfo: const AIMerchantInfo(name: 'TRADER JOES #102'),
        ),
      ];

      agent.mockProposals = const [
        MerchantNameProposal(
          groupKey: 'G1',
          resolvedName: '7-ELEVEN',
          confidence: MerchantConfidence.medium,
          reason: '統一超商標準品牌名',
        ),
      ];

      final result = await workflow.start('修正發票店名');

      expect(gateway.lastQueryCriteria?.currencyCode, 'TWD');
      expect(gateway.lastQueryCriteria?.categoryIds, ['cat_inv']);
      expect(gateway.lastQueryCriteria?.isExpense, isTrue);

      // 外幣收據未進入地圖搜尋也未進入 Agent
      expect(mapService.searchedQueries, ['統一超商']);
      expect(agent.callCount, 1);
      expect(agent.lastInput?.candidates.length, 1);
      expect(agent.lastInput?.candidates.first.originalTitle, '統一超商股份有限公司');

      // 僅更新台幣發票
      expect(gateway.lastBatchTitleUpdates, {1: '7-ELEVEN'});
      expect((result as WorkflowCompleted).message, contains('1 筆'));
    });

    test('僅有外幣發票、無台幣發票時，明確提示無新台幣項目且不呼叫地圖與 Agent', () async {
      final txDate = DateTime(2026, 10, 21);
      gateway.invoiceCategory = const AICategoryRef(id: 'cat_inv', name: '發票');
      gateway.invoiceTransactions = [
        AITransactionSummary(
          id: 2,
          title: 'LAWSON SHIBUYA',
          money: Money(minorUnits: 500, currencyCode: 'JPY'),
          categoryId: 'cat_inv',
          date: txDate,
          merchantInfo: const AIMerchantInfo(name: 'LAWSON SHIBUYA'),
        ),
      ];

      final result = await workflow.start('修正發票店名');

      expect(mapService.searchedQueries, isEmpty);
      expect(agent.callCount, 0);
      expect(gateway.lastBatchTitleUpdates, isNull);
      expect((result as WorkflowCompleted).message, contains('新台幣 (TWD)'));
    });
  });
}
