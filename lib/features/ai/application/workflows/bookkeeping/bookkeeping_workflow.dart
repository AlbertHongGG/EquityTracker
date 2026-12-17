import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/bookkeeping_state.dart';
import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/workers/correction_worker.dart';
import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/workers/i_bookkeeping_worker.dart';
import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/workers/store_lookup_worker.dart';
import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/workers/validation_worker.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/ai/domain/workflows/i_ai_workflow.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_descriptor.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/correction_agent/correction_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/extraction_agent/extraction_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/store_lookup_agent/store_lookup_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/validation_agent/validation_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/map/i_map_search_service.dart';

class BookkeepingWorkflow implements IAIWorkflow {
  static const int maxIterationsPerRecord = 10;

  final ILedgerGateway ledgerGateway;
  final ExtractionAgent extractionAgent;
  final List<IBookkeepingWorker> workers;
  final DateTime Function() _now;

  BookkeepingWorkflow({
    required this.ledgerGateway,
    required this.extractionAgent,
    required StoreLookupAgent storeLookupAgent,
    required IMapSearchService mapSearchService,
    required ValidationAgent validationAgent,
    required CorrectionAgent correctionAgent,
    required bool isGoogleMapEnabled,
    DateTime Function()? nowProvider,
  })  : _now = nowProvider ?? DateTime.now,
        workers = [
          CorrectionWorker(correctionAgent),
          StoreLookupWorker(
            storeLookupAgent,
            mapSearchService,
            isGoogleMapEnabled: isGoogleMapEnabled,
          ),
          ValidationWorker(validationAgent),
        ];

  @override
  WorkflowDescriptor get descriptor => const WorkflowDescriptor(
        intent: AIIntent.addTransaction,
        displayName: '自動智慧記帳',
        description: '使用者想要記錄一筆或多筆消費、花費或收入。',
        examples: [
          '午餐吃排骨飯 100 元',
          '買了兩杯拿鐵 130',
          '昨天在全家花費 45',
          '今天發薪水 50000 元',
        ],
      );

  @override
  Future<WorkflowStepResult> start(
    String userInput, {
    void Function(String step)? onProgress,
  }) async {
    onProgress?.call('正在提取記帳資訊...');
    final categories = await ledgerGateway.getActiveCategories();

    final drafts = await extractionAgent.execute(
      ExtractionInput(
        text: userInput,
        categories: categories,
        currentDate: _now(),
      ),
    );

    if (drafts.isEmpty) {
      return const WorkflowCompleted(message: '未能在您的輸入中辨識出記帳資訊，請重新描述看看。');
    }

    final records = drafts.map((draft) {
      final safeCategoryId = _resolveSafeCategoryId(
        draft.categoryId,
        isExpense: draft.isExpense,
        categories: categories,
      );
      return BookkeepingRecord(draft.copyWith(categoryId: safeCategoryId));
    }).toList();

    return _runBlackboardLoop(
      records,
      userInput,
      categories,
      onProgress: onProgress,
    );
  }

  @override
  Future<WorkflowStepResult> resume(
    String userReply,
    WorkflowSuspendedState suspendedState, {
    void Function(String step)? onProgress,
  }) async {
    if (suspendedState is! BookkeepingSuspendedState) {
      return const WorkflowFailed('無效的工作流狀態');
    }

    final categories = await ledgerGateway.getActiveCategories();
    // 複製新陣列，確保不原地污染既有 suspendedState 快照
    final records = List<BookkeepingRecord>.from(suspendedState.records);
    final current = records[suspendedState.recordIndex];

    switch (suspendedState) {
      case StoreSelectionSuspendedState(:final options, :final message):
        if (options.contains(userReply)) {
          onProgress?.call('收到選項「$userReply」，已鎖定店家名稱...');
          records[suspendedState.recordIndex] = current.copyWith(
            data: current.data.copyWith(store: userReply),
            storeResolvedByUser: true,
            lastStoreLookupKey: '${current.data.locationClue}|$userReply',
          );
        } else {
          records[suspendedState.recordIndex] = current.copyWith(
            pendingCorrection: PendingCorrection(
              userInput: userReply,
              question: message,
            ),
            storeResolvedByUser: true,
          );
        }

      case CorrectionSuspendedState(:final question):
        records[suspendedState.recordIndex] = current.copyWith(
          pendingCorrection: PendingCorrection(
            userInput: userReply,
            question: question,
          ),
        );
    }

    return _runBlackboardLoop(
      records,
      suspendedState.originalText,
      categories,
      onProgress: onProgress,
    );
  }

  Future<WorkflowStepResult> _runBlackboardLoop(
    List<BookkeepingRecord> initialRecords,
    String originalText,
    List<AICategoryRef> categories, {
    void Function(String)? onProgress,
  }) async {
    final records = List<BookkeepingRecord>.from(initialRecords);
    final now = _now();

    for (int i = 0; i < records.length; i++) {
      var record = records[i];
      if (record.isResolved) continue;

      bool changed = true;
      int iterations = 0;

      while (changed && !record.isResolved) {
        if (++iterations > maxIterationsPerRecord) {
          return const WorkflowFailed('記帳資料驗證次數超過上限，請重新輸入更明確的消費資訊。');
        }

        changed = false;
        for (final worker in workers) {
          if (await worker.requiresProcessing(record)) {
            final outcome = await worker.process(
              record,
              BookkeepingContext(
                recordIndex: i,
                allRecords: List<BookkeepingRecord>.unmodifiable(records),
                originalText: originalText,
                categories: categories,
                currentDate: now,
              ),
              onProgress: onProgress,
            );

            switch (outcome) {
              case WorkerSuspended(:final stepResult):
                return stepResult;
              case WorkerRecordUpdated(:final updatedRecord):
                record = updatedRecord;
                records[i] = updatedRecord;
                changed = true;
            }
            break;
          }
        }
      }

      if (!changed && !record.isResolved) {
        records[i] = record.copyWith(isResolved: true);
      }
    }

    onProgress?.call('正在儲存 ${records.length} 筆資料...');
    final drafts = records.map((r) => r.data).toList();
    final createdItems = await ledgerGateway.createTransactions(drafts);

    return WorkflowCompleted(
      message: '已新增 **${createdItems.length} 筆**記帳紀錄。',
      payload: CreatedTransactionsAttachment(createdItems),
    );
  }

  String _resolveSafeCategoryId(
    String? candidateId, {
    required bool isExpense,
    required List<AICategoryRef> categories,
  }) {
    final matchingPool =
        categories.where((c) => c.isExpense == isExpense).toList();
    final pool = matchingPool.isNotEmpty ? matchingPool : categories;
    if (pool.isEmpty) return candidateId ?? 'other';

    final validIds = pool.map((c) => c.id).toSet();
    if (candidateId != null && validIds.contains(candidateId)) {
      return candidateId;
    }

    return pool
        .firstWhere(
          (c) => c.name == '其他',
          orElse: () => pool.first,
        )
        .id;
  }
}
