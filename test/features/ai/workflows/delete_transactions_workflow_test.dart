import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/application/workflows/delete_transactions/delete_transactions_state.dart';
import 'package:equity_tracker/features/ai/application/workflows/delete_transactions/delete_transactions_workflow.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_update.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/delete_selection_mode.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_extraction_agent/range_extraction_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_extraction_agent/range_extraction_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_revision_agent/range_revision_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_revision_agent/range_revision_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class FakeAIProvider implements AIProvider {
  @override
  String get name => 'fake';

  @override
  String get model => 'fake-model';

  @override
  Future<GenerateResponse> generate(GenerateRequest request) async =>
      GenerateResponse(text: '{}');

  @override
  Stream<GenerateResponse> generateStream(GenerateRequest request) async* {
    yield GenerateResponse(text: '{}');
  }
}

class FakeRangeExtractionAgent extends RangeExtractionAgent {
  RangeExtractionResult nextResult =
      const RangeExtractionNeedsClarification('請指定範圍');
  int callCount = 0;

  FakeRangeExtractionAgent() : super(FakeAIProvider());

  @override
  Future<RangeExtractionResult> execute(
    RangeExtractionInput input, {
    void Function(String)? onChunk,
  }) async {
    callCount++;
    return nextResult;
  }
}

class FakeRangeRevisionAgent extends RangeRevisionAgent {
  RangeRevisionDecision nextDecision =
      const RevisionClarificationDecision('請說明要調整的範圍');
  RangeRevisionInput? lastInput;
  int callCount = 0;

  FakeRangeRevisionAgent() : super(FakeAIProvider());

  @override
  Future<RangeRevisionDecision> execute(
    RangeRevisionInput input, {
    void Function(String)? onChunk,
  }) async {
    callCount++;
    lastInput = input;
    return nextDecision;
  }
}

class FakeLedgerGateway implements ILedgerGateway {
  List<AICategoryRef> activeCategories = const [
    AICategoryRef(id: 'cat_food', name: '餐飲'),
    AICategoryRef(id: 'cat_traffic', name: '交通'),
  ];
  List<AITransactionSummary> queryResult = [];
  TransactionQueryCriteria? lastQueriedCriteria;
  List<int>? lastDeletedIds;

  @override
  Future<List<AICategoryRef>> getActiveCategories({bool? isExpense}) async =>
      activeCategories;

  @override
  Future<AICategoryRef?> findCategoryByName(String name,
          {bool? isExpense}) async =>
      null;

  @override
  Future<List<AITransactionSummary>> queryTransactions(
    TransactionQueryCriteria criteria,
  ) async {
    lastQueriedCriteria = criteria;
    return queryResult;
  }

  @override
  Future<List<AITransactionSummary>> queryTransactionsForAnalysis(
    LedgerQueryPlan plan, {
    int limit = 2000,
  }) async =>
      queryResult;

  @override
  Future<List<AITransactionViewItem>> createTransactions(
          List<AITransactionDraft> drafts) async =>
      const [];

  @override
  Future<void> batchUpdateCategories(
      Map<int, String> txIdToNewCategoryId) async {}

  @override
  Future<void> batchUpdateTitles(Map<int, String> txIdToNewTitle) async {}

  @override
  Future<void> batchUpdateTransactions(List<AITransactionUpdate> updates) async {}

  @override
  Future<void> batchDeleteTransactions(List<int> transactionIds) async {
    lastDeletedIds = List<int>.from(transactionIds);
  }
}

void main() {
  group('DeleteTransactionsWorkflow Tests (雙專責 Agent + 確定性驗證與標籤)', () {
    late FakeLedgerGateway gateway;
    late FakeRangeExtractionAgent extractionAgent;
    late FakeRangeRevisionAgent revisionAgent;
    late DeleteTransactionsWorkflow workflow;

    setUp(() {
      gateway = FakeLedgerGateway();
      extractionAgent = FakeRangeExtractionAgent();
      revisionAgent = FakeRangeRevisionAgent();
      workflow = DeleteTransactionsWorkflow(
        ledgerGateway: gateway,
        rangeExtractionAgent: extractionAgent,
        rangeRevisionAgent: revisionAgent,
        nowProvider: () => DateTime(2026, 11, 28, 18, 0),
      );
    });

    test('首次輸入明確範圍 → 確定性格式化標題並掛起確認卡片', () async {
      final criteria = TransactionQueryCriteria(
        startDate: DateTime(2026, 11, 27, 0, 0, 0),
        endDate: DateTime(2026, 11, 27, 23, 59, 59),
      );
      extractionAgent.nextResult = RangeExtracted(criteria);
      gateway.queryResult = [
        AITransactionSummary(
          id: 10,
          title: '便當',
          money: Money(minorUnits: 120, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 11, 27, 12, 0),
        ),
        AITransactionSummary(
          id: 11,
          title: '拿鐵',
          money: Money(minorUnits: 80, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 11, 27, 15, 0),
        ),
      ];

      final result = await workflow.start('幫我刪除昨天的帳目');

      expect(extractionAgent.callCount, 1);
      expect(revisionAgent.callCount, 0);
      expect(result, isA<WorkflowRequiresInput>());

      final confirmState =
          (result as WorkflowRequiresInput).suspendedState as DeleteConfirmationState;
      final spec = confirmState.interactionSpec as DestructiveConfirmationSpec;
      expect(spec.title, '確認刪除項目');
      expect(spec.scopeSummary, '2026/11/27');
      expect(confirmState.totalAmountSummary, 'NT\$200');
      expect(confirmState.lockedTransactionIds, [10, 11]);
    });

    test('按下確認刪除按鈕 → 零 LLM 呼叫，直接刪除快照鎖定的 IDs', () async {
      final confirmState = DeleteConfirmationState(
        criteria: TransactionQueryCriteria(
          startDate: DateTime(2026, 11, 27),
          endDate: DateTime(2026, 11, 27, 23, 59, 59),
        ),
        rangeLabel: '2026/11/27',
        matchedTransactions: [
          AITransactionSummary(
            id: 21,
            title: '午餐',
            money: Money(minorUnits: 150, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: DateTime(2026, 11, 27),
          ),
        ],
      );

      final result = await workflow.resume(
        DeleteConfirmationActions.confirmPayload,
        confirmState,
      );

      expect(extractionAgent.callCount, 0);
      expect(revisionAgent.callCount, 0);
      expect(gateway.lastDeletedIds, [21]);
      expect(result, isA<WorkflowCompleted>());
      expect(
        (result as WorkflowCompleted).payload,
        isA<DeletedTransactionsAttachment>(),
      );
    });

    test('更正範圍 (refine 疊加條件) → 純 Dart 保留原時間區間並疊加分類，重新確認後刪除新快照', () async {
      final oldCriteria = TransactionQueryCriteria(
        startDate: DateTime(2026, 11, 20, 0, 0, 0),
        endDate: DateTime(2026, 11, 27, 23, 59, 59),
      );
      final confirmState = DeleteConfirmationState(
        criteria: oldCriteria,
        rangeLabel: '2026/11/20 ~ 2026/11/27',
        matchedTransactions: [
          AITransactionSummary(
            id: 40,
            title: '便當',
            money: Money(minorUnits: 100, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: DateTime(2026, 11, 25),
          ),
          AITransactionSummary(
            id: 41,
            title: '高鐵',
            money: Money(minorUnits: 1490, currencyCode: 'TWD'),
            categoryId: 'cat_traffic',
            date: DateTime(2026, 11, 26),
          ),
        ],
      );

      revisionAgent.nextDecision = const RefineRangeDecision(
        TransactionQueryPatch(categoryIds: ['cat_food']),
      );
      gateway.queryResult = [
        AITransactionSummary(
          id: 40,
          title: '便當',
          money: Money(minorUnits: 100, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 11, 25),
        ),
      ];

      final revisedResult = await workflow.resume('只要刪餐飲類', confirmState);

      expect(revisionAgent.callCount, 1);
      expect(gateway.lastQueriedCriteria?.startDate, oldCriteria.startDate);
      expect(gateway.lastQueriedCriteria?.endDate, oldCriteria.endDate);
      expect(gateway.lastQueriedCriteria?.categoryIds, ['cat_food']);
      expect(gateway.lastDeletedIds, isNull);

      final newConfirmState = (revisedResult as WorkflowRequiresInput)
          .suspendedState as DeleteConfirmationState;
      final spec = newConfirmState.interactionSpec as DestructiveConfirmationSpec;
      expect(spec.title, '確認刪除項目');
      expect(spec.scopeSummary, '2026/11/20 ~ 2026/11/27 的「餐飲」分類');
      expect(newConfirmState.lockedTransactionIds, [40]);

      await workflow.resume(
        DeleteConfirmationActions.confirmPayload,
        newConfirmState,
      );
      expect(gateway.lastDeletedIds, [40]);
    });

    test('更正範圍 (refine 清除分類限制) → 保留原時間並清空分類', () async {
      final oldCriteria = TransactionQueryCriteria(
        startDate: DateTime(2026, 11, 20),
        endDate: DateTime(2026, 11, 27, 23, 59, 59),
        categoryIds: const ['cat_food'],
      );
      final confirmState = DeleteConfirmationState(
        criteria: oldCriteria,
        rangeLabel: '2026/11/20 ~ 2026/11/27 的「餐飲」分類',
        matchedTransactions: [
          AITransactionSummary(
            id: 40,
            title: '便當',
            money: Money(minorUnits: 100, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: DateTime(2026, 11, 25),
          ),
        ],
      );

      revisionAgent.nextDecision = const RefineRangeDecision(
        TransactionQueryPatch(clearCategories: true),
      );
      gateway.queryResult = [
        AITransactionSummary(
          id: 40,
          title: '便當',
          money: Money(minorUnits: 100, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 11, 25),
        ),
        AITransactionSummary(
          id: 41,
          title: '高鐵',
          money: Money(minorUnits: 1490, currencyCode: 'TWD'),
          categoryId: 'cat_traffic',
          date: DateTime(2026, 11, 26),
        ),
      ];

      final revisedResult =
          await workflow.resume('不要限定餐飲了，整個這週都刪', confirmState);
      final newConfirmState = (revisedResult as WorkflowRequiresInput)
          .suspendedState as DeleteConfirmationState;

      expect(gateway.lastQueriedCriteria?.categoryIds, isEmpty);
      expect(gateway.lastQueriedCriteria?.startDate, oldCriteria.startDate);
      expect(newConfirmState.rangeLabel, '2026/11/20 ~ 2026/11/27');
    });

    test('重新選取範圍 (replace) → 徹底清空舊條件並以全新條件重查', () async {
      final confirmState = DeleteConfirmationState(
        criteria: TransactionQueryCriteria(
          startDate: DateTime(2026, 11, 20),
          endDate: DateTime(2026, 11, 27, 23, 59, 59),
          categoryIds: const ['cat_food'],
        ),
        rangeLabel: '2026/11/20 ~ 2026/11/27 的「餐飲」分類',
        matchedTransactions: [
          AITransactionSummary(
            id: 40,
            title: '便當',
            money: Money(minorUnits: 100, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: DateTime(2026, 11, 25),
          ),
        ],
      );

      revisionAgent.nextDecision = const ReplaceRangeDecision(
        TransactionQueryCriteria(keyword: '星巴克'),
      );
      gateway.queryResult = [
        AITransactionSummary(
          id: 99,
          title: '星巴克',
          money: Money(minorUnits: 165, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 11, 28),
        ),
      ];

      final result = await workflow.resume('不對，改成刪星巴克的', confirmState);
      final newConfirmState = (result as WorkflowRequiresInput).suspendedState
          as DeleteConfirmationState;

      expect(gateway.lastQueriedCriteria?.startDate, isNull);
      expect(gateway.lastQueriedCriteria?.categoryIds, isEmpty);
      expect(gateway.lastQueriedCriteria?.keyword, '星巴克');
      expect(newConfirmState.rangeLabel, '包含「星巴克」');
    });

    test('確認階段打字說「好，刪掉」(confirm_hint) → 維持原快照不誤刪並提示按按鈕', () async {
      final confirmState = DeleteConfirmationState(
        criteria: TransactionQueryCriteria(startDate: DateTime(2026, 11, 27)),
        rangeLabel: '2026/11/27 起',
        matchedTransactions: [
          AITransactionSummary(
            id: 50,
            title: '測試',
            money: Money(minorUnits: 100, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: DateTime(2026, 11, 27),
          ),
        ],
      );

      revisionAgent.nextDecision = const ConfirmHintDecision();
      final result = await workflow.resume('好，幫我刪掉', confirmState);

      expect(gateway.lastDeletedIds, isNull);
      expect(result, isA<WorkflowRequiresInput>());
      final req = result as WorkflowRequiresInput;
      expect(identical(req.suspendedState, confirmState), isTrue);
      expect(req.promptMessage, contains('確認刪除'));
    });

    test('確認階段以自然語言取消 (CancelRevisionDecision) → 安全取消', () async {
      final confirmState = DeleteConfirmationState(
        criteria: TransactionQueryCriteria(startDate: DateTime(2026, 11, 27)),
        rangeLabel: '2026/11/27 起',
        matchedTransactions: [
          AITransactionSummary(
            id: 50,
            title: '測試',
            money: Money(minorUnits: 100, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: DateTime(2026, 11, 27),
          ),
        ],
      );

      revisionAgent.nextDecision = const CancelRevisionDecision();
      final result = await workflow.resume('算了不要刪', confirmState);

      expect(gateway.lastDeletedIds, isNull);
      expect(result, isA<WorkflowCompleted>());
      expect((result as WorkflowCompleted).message, contains('已取消刪除'));
    });

    test('驗證失敗（例如日期反轉或僅有 isExpense）→ 不查帳本並退回補問狀態', () async {
      extractionAgent.nextResult = RangeExtracted(
        TransactionQueryCriteria(
          startDate: DateTime(2026, 11, 28),
          endDate: DateTime(2026, 11, 20),
        ),
      );

      final result = await workflow.start('刪除 11/28 到 11/20 的帳目');

      expect(gateway.lastQueriedCriteria, isNull);
      expect(result, isA<WorkflowRequiresInput>());
      final state = (result as WorkflowRequiresInput).suspendedState;
      expect(state, isA<DeleteRangeClarificationState>());
    });

    test('首次輸入直接指定刪除重複項目 (duplicatesOnly) → 只鎖定多餘副本，無重複時安全結束', () async {
      final pxCriteria = TransactionQueryCriteria(
        startDate: DateTime(2026, 12, 15),
        endDate: DateTime(2026, 12, 15, 23, 59, 59),
        keyword: '全聯',
      );
      extractionAgent.nextResult = RangeExtracted(
        pxCriteria,
        selectionMode: DeleteSelectionMode.duplicatesOnly,
      );
      gateway.queryResult = [
        AITransactionSummary(
          id: 201,
          title: '全聯福利中心 新竹金山',
          note: '可可好朋友 x1',
          money: Money(minorUnits: 75, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 12, 15, 18, 0),
        ),
        AITransactionSummary(
          id: 101,
          title: '全聯福利中心 新竹金山',
          note: '可可好朋友 x1',
          money: Money(minorUnits: 75, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 12, 15, 18, 0),
        ),
        AITransactionSummary(
          id: 102,
          title: '全聯福利中心 新竹金山',
          note: '鮮奶',
          money: Money(minorUnits: 99, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 12, 15, 18, 0),
        ),
      ];

      final res = await workflow.start('刪除 12/15 全聯重複的項目');
      expect(res, isA<WorkflowRequiresInput>());
      final confirmState =
          (res as WorkflowRequiresInput).suspendedState as DeleteConfirmationState;
      expect(confirmState.selectionMode, DeleteSelectionMode.duplicatesOnly);
      expect(confirmState.allMatchedTransactions, hasLength(3));
      expect(confirmState.lockedTransactionIds, [201]);
      expect(confirmState.displayScopeSummary, contains('僅重複副本'));

      // 若該範圍沒有任何重複，應直接回報並結束
      gateway.queryResult = [
        AITransactionSummary(
          id: 101,
          title: '全聯福利中心 新竹金山',
          note: '可可好朋友 x1',
          money: Money(minorUnits: 75, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 12, 15, 18, 0),
        ),
      ];
      final noDup = await workflow.start('刪除 12/15 全聯重複的項目');
      expect(noDup, isA<WorkflowCompleted>());
      expect((noDup as WorkflowCompleted).message, contains('未發現重複項目'));
    });

    test('確認階段回覆「刪除重複的就好」→ 零 DB 重查從 4 筆縮成 2 筆副本，再支援排除特定筆與還原全刪',
        () async {
      final allFour = [
        AITransactionSummary(
          id: 201,
          title: '全聯福利中心 新竹金山',
          note: '可可好朋友 x1',
          money: Money(minorUnits: 75, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 12, 15),
        ),
        AITransactionSummary(
          id: 202,
          title: '全聯福利中心 新竹金山',
          note: '洗衣精',
          money: Money(minorUnits: 129, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 12, 15),
        ),
        AITransactionSummary(
          id: 101,
          title: '全聯福利中心 新竹金山',
          note: '可可好朋友 x1',
          money: Money(minorUnits: 75, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 12, 15),
        ),
        AITransactionSummary(
          id: 102,
          title: '全聯福利中心 新竹金山',
          note: '洗衣精',
          money: Money(minorUnits: 129, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 12, 15),
        ),
      ];

      final initialState = DeleteConfirmationState(
        criteria: TransactionQueryCriteria(
          startDate: DateTime(2026, 12, 15),
          endDate: DateTime(2026, 12, 15, 23, 59, 59),
          keyword: '全聯',
        ),
        rangeLabel: '2026/12/15 的包含「全聯」',
        allMatchedTransactions: allFour,
        matchedTransactions: allFour,
      );

      // 1. 切換為僅刪重複副本（零 DB 重查）
      revisionAgent.nextDecision = const FilterCandidatesDecision(
        selectionMode: DeleteSelectionMode.duplicatesOnly,
      );
      final stepDedup = await workflow.resume('刪除重複的項目就好不要把全部都刪除', initialState);
      expect(gateway.lastQueriedCriteria, isNull); // 確認零 DB 重查
      final dedupState = (stepDedup as WorkflowRequiresInput).suspendedState
          as DeleteConfirmationState;
      expect(dedupState.lockedTransactionIds, [201, 202]);
      expect(dedupState.displayScopeSummary, contains('僅重複副本'));

      // 2. 排除 129 元（id 202）
      revisionAgent.nextDecision = const FilterCandidatesDecision(
        excludeIds: [202],
      );
      final stepExclude = await workflow.resume('不要刪 129 元那筆', dedupState);
      final excludeState = (stepExclude as WorkflowRequiresInput).suspendedState
          as DeleteConfirmationState;
      expect(excludeState.lockedTransactionIds, [201]);
      expect(excludeState.displayScopeSummary, contains('已調整清單'));

      // 3. 反悔還原全部 4 筆（零 DB 重查）
      revisionAgent.nextDecision = const FilterCandidatesDecision(
        selectionMode: DeleteSelectionMode.allMatched,
      );
      final stepAll = await workflow.resume('還是全部都刪', excludeState);
      final allState = (stepAll as WorkflowRequiresInput).suspendedState
          as DeleteConfirmationState;
      expect(allState.lockedTransactionIds, [201, 202, 101, 102]);
      expect(allState.selectionMode, DeleteSelectionMode.allMatched);
    });
  });
}
