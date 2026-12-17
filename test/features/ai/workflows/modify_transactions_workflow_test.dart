import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/application/workflows/modify_transactions/modify_transactions_state.dart';
import 'package:equity_tracker/features/ai/application/workflows/modify_transactions/modify_transactions_workflow.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_update.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_plan_agent/modification_plan_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_plan_agent/modification_plan_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_proposal_agent/modification_proposal_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_proposal_agent/modification_proposal_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_revision_agent/modification_revision_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_revision_agent/modification_revision_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class _DummyProvider implements AIProvider {
  @override
  String get name => 'dummy';

  @override
  String get model => 'dummy-model';

  @override
  Future<GenerateResponse> generate(GenerateRequest request) async =>
      GenerateResponse(text: '');

  @override
  Stream<GenerateResponse> generateStream(GenerateRequest request) async* {}
}

class _FakeLedgerGateway implements ILedgerGateway {
  List<AICategoryRef> categories = const [
    AICategoryRef(id: 'cat_cc', name: '信用卡', isExpense: true),
    AICategoryRef(id: 'cat_traffic', name: '交通', isExpense: true),
    AICategoryRef(id: 'cat_food', name: '伙食', isExpense: true),
    AICategoryRef(id: 'cat_drink', name: '飲品', isExpense: true),
  ];

  List<AITransactionSummary> queryResults = const [];
  TransactionQueryCriteria? lastCriteria;
  int queryCount = 0;
  List<AITransactionUpdate>? lastAppliedUpdates;

  @override
  Future<List<AICategoryRef>> getActiveCategories({bool? isExpense}) async =>
      categories;

  @override
  Future<AICategoryRef?> findCategoryByName(
    String name, {
    bool? isExpense,
  }) async =>
      null;

  @override
  Future<List<AITransactionSummary>> queryTransactions(
    TransactionQueryCriteria criteria,
  ) async {
    queryCount++;
    lastCriteria = criteria;
    return queryResults;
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
  Future<void> batchUpdateTitles(Map<int, String> txIdToNewTitle) async {}

  @override
  Future<void> batchUpdateTransactions(
    List<AITransactionUpdate> updates,
  ) async {
    lastAppliedUpdates = List<AITransactionUpdate>.from(updates);
  }

  @override
  Future<void> batchDeleteTransactions(List<int> transactionIds) async {}
}

class _FakePlanAgent extends ModificationPlanAgent {
  final List<ModificationPlan> queue = [];
  int callCount = 0;

  _FakePlanAgent() : super(_DummyProvider());

  @override
  Future<ModificationPlan> execute(
    ModificationPlanInput input, {
    void Function(String)? onChunk,
  }) async {
    callCount++;
    return queue.removeAt(0);
  }
}

class _FakeProposalAgent extends ModificationProposalAgent {
  final List<List<RawProposalPatch>> queue = [];
  ModificationProposalInput? lastInput;
  int callCount = 0;

  _FakeProposalAgent() : super(_DummyProvider());

  @override
  Future<List<RawProposalPatch>> execute(
    ModificationProposalInput input, {
    void Function(String)? onChunk,
  }) async {
    callCount++;
    lastInput = input;
    return queue.removeAt(0);
  }
}

class _FakeRevisionAgent extends ModificationRevisionAgent {
  final List<ModificationRevisionDecision> queue = [];
  int callCount = 0;

  _FakeRevisionAgent() : super(_DummyProvider());

  @override
  Future<ModificationRevisionDecision> execute(
    ModificationRevisionInput input, {
    void Function(String)? onChunk,
  }) async {
    callCount++;
    return queue.removeAt(0);
  }
}

void main() {
  late _FakeLedgerGateway gateway;
  late _FakePlanAgent planAgent;
  late _FakeProposalAgent proposalAgent;
  late _FakeRevisionAgent revisionAgent;
  late ModifyTransactionsWorkflow workflow;

  setUp(() {
    gateway = _FakeLedgerGateway();
    planAgent = _FakePlanAgent();
    proposalAgent = _FakeProposalAgent();
    revisionAgent = _FakeRevisionAgent();
    workflow = ModifyTransactionsWorkflow(
      ledgerGateway: gateway,
      planAgent: planAgent,
      proposalAgent: proposalAgent,
      revisionAgent: revisionAgent,
      nowProvider: () => DateTime(2026, 12, 15),
    );
  });

  group('ModifyTransactionsWorkflow 端對端案例測試', () {
    test('範例 1/2：280元玉山信用卡改高鐵花費 → 智慧分類至交通、保留備註、確認後原子寫入', () async {
      gateway.queryResults = [
        AITransactionSummary(
          id: 101,
          title: '玉山銀行',
          note: '保留原始備註',
          money: Money(minorUnits: 280, currencyCode: 'TWD'),
          categoryId: 'cat_cc',
          date: DateTime(2026, 12, 10),
        ),
      ];
      planAgent.queue.add(
        ModificationPlan(
          criteria: TransactionQueryCriteria(
            startDate: DateTime(2026, 11, 15),
            endDate: DateTime(2026, 12, 15),
            categoryIds: const ['cat_cc'],
            keyword: '玉山',
            minAmount: 280,
            maxAmount: 280,
          ),
          editSpec: const UniformModificationSpec(
            changes: ModificationFieldChanges(
              title: '高鐵',
              needsCategoryInference: true,
              semanticHint: '高鐵花費',
            ),
          ),
        ),
      );
      proposalAgent.queue.add(
        const [
          RawProposalPatch(
            transactionId: 101,
            title: '高鐵',
            note: 'LLM不該亂改備註',
            categoryId: 'cat_traffic',
          ),
        ],
      );

      final step1 = await workflow.start('將近期280元玉山銀行信用卡的記帳紀錄都改成高鐵花費');
      expect(step1, isA<WorkflowRequiresInput>());
      final confirmState =
          (step1 as WorkflowRequiresInput).suspendedState as ModificationConfirmationState;
      expect(confirmState.lockedProposals, hasLength(1));
      expect(confirmState.lockedProposals.first.afterTitle, '高鐵');
      expect(confirmState.lockedProposals.first.afterCategoryId, 'cat_traffic');
      expect(confirmState.lockedProposals.first.update.note, isNull); // 嚴格攔截！
      expect(proposalAgent.callCount, 1);

      // 點擊確認按鈕（0 LLM 延遲）
      final step2 = await workflow.resume(
        ModificationConfirmationState.confirmActionPayload,
        confirmState,
      );
      expect(step2, isA<WorkflowCompleted>());
      final completed = step2 as WorkflowCompleted;
      expect(completed.payload, isA<ModifiedTransactionsAttachment>());
      expect(gateway.lastAppliedUpdates, hasLength(1));
      expect(gateway.lastAppliedUpdates!.first.title, '高鐵');
      expect(gateway.lastAppliedUpdates!.first.categoryId, 'cat_traffic');
      expect(gateway.lastAppliedUpdates!.first.note, isNull);
    });

    test('範例 3：蘇打餅乾 29 元改 33 元 → 走 0ms 確定論快路徑（跳過 ProposalAgent）', () async {
      gateway.queryResults = [
        AITransactionSummary(
          id: 201,
          title: '全聯福利中心',
          note: '蘇打餅乾',
          money: Money(minorUnits: 29, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: DateTime(2026, 10, 20),
        ),
      ];
      planAgent.queue.add(
        ModificationPlan(
          criteria: TransactionQueryCriteria(
            startDate: DateTime(2026, 10, 11),
            endDate: DateTime(2026, 11, 13, 23, 59, 59),
            keyword: '蘇打餅乾',
            minAmount: 29,
            maxAmount: 29,
          ),
          editSpec: const UniformModificationSpec(
            changes: ModificationFieldChanges(amount: 33),
          ),
        ),
      );

      final step1 = await workflow.start('10/11~11/13 這段期間的蘇打餅乾只要是 29 元的都幫我改成 33 元');
      expect(step1, isA<WorkflowRequiresInput>());
      expect(proposalAgent.callCount, 0); // 確定論快路徑，零額外 LLM 呼叫！

      final confirmState =
          (step1 as WorkflowRequiresInput).suspendedState as ModificationConfirmationState;
      expect(confirmState.lockedProposals.first.changedFields, {
        ModificationField.amount,
      });
      expect(
        confirmState.lockedProposals.first.afterMoney,
        Money(minorUnits: 33, currencyCode: 'TWD'),
      );
    });

    test('範例 4 + Cycle B：近兩筆信用卡逐筆對應，預覽中支援順序互換與排除後再確認', () async {
      gateway.queryResults = [
        AITransactionSummary(
          id: 301,
          title: '信用卡消費',
          money: Money(minorUnits: 25, currencyCode: 'TWD'),
          categoryId: 'cat_cc',
          date: DateTime(2026, 12, 14),
        ),
        AITransactionSummary(
          id: 302,
          title: '信用卡消費',
          money: Money(minorUnits: 45, currencyCode: 'TWD'),
          categoryId: 'cat_cc',
          date: DateTime(2026, 12, 13),
        ),
      ];
      planAgent.queue.add(
        const ModificationPlan(
          criteria: TransactionQueryCriteria(
            categoryIds: ['cat_cc'],
            limit: 2,
          ),
          editSpec: OrderedModificationSpec(
            items: [
              OrderedModificationItem(
                orderIndex: 0,
                changes: ModificationFieldChanges(
                  title: '全聯',
                  note: '舒跑',
                  amount: 25,
                  needsCategoryInference: true,
                ),
              ),
              OrderedModificationItem(
                orderIndex: 1,
                changes: ModificationFieldChanges(
                  title: '50嵐',
                  note: '四季春',
                  amount: 45,
                  needsCategoryInference: true,
                ),
              ),
            ],
          ),
        ),
      );
      proposalAgent.queue.add(
        const [
          RawProposalPatch(
            transactionId: 301,
            title: '全聯',
            note: '舒跑',
            amount: 25,
            categoryId: 'cat_drink',
          ),
          RawProposalPatch(
            transactionId: 302,
            title: '50嵐',
            note: '四季春',
            amount: 45,
            categoryId: 'cat_drink',
          ),
        ],
      );

      final step1 = await workflow.start('近兩筆信用卡的消費分別是全聯舒跑25元以及50蘭四季春45元');
      final confirmState1 =
          (step1 as WorkflowRequiresInput).suspendedState as ModificationConfirmationState;
      expect(confirmState1.lockedProposals, hasLength(2));
      expect(gateway.queryCount, 1);

      // Cycle B：文字輸入「兩筆順序反過來」→ 不重查 DB 直接互換提案！
      revisionAgent.queue.add(
        const AdjustProposalsDecision(swapPair: (301, 302)),
      );
      final step2 = await workflow.resume('兩筆順序反過來', confirmState1);
      final confirmState2 =
          (step2 as WorkflowRequiresInput).suspendedState as ModificationConfirmationState;
      expect(gateway.queryCount, 1); // 零 DB 重查！
      expect(confirmState2.lockedProposals[0].afterTitle, '50嵐');
      expect(confirmState2.lockedProposals[1].afterTitle, '全聯');

      // Cycle B：文字輸入「確認」→ 防誤觸，不寫庫，保持掛起
      revisionAgent.queue.add(const ConfirmModificationHintDecision());
      final step3 = await workflow.resume('好，確認', confirmState2);
      expect(step3, isA<WorkflowRequiresInput>());
      expect(gateway.lastAppliedUpdates, isNull);

      // 點擊取消 → 安全結束，零異動
      final step4 = await workflow.resume(
        ModificationConfirmationState.cancelActionPayload,
        confirmState2,
      );
      expect(step4, isA<WorkflowCompleted>());
      expect(gateway.lastAppliedUpdates, isNull);
    });

    test('Cycle A：逐筆指定 2 項但資料庫僅找到 1 筆時，進入澄清循環而非錯位寫入', () async {
      gateway.queryResults = [
        AITransactionSummary(
          id: 401,
          title: '信用卡消費',
          money: Money(minorUnits: 25, currencyCode: 'TWD'),
          categoryId: 'cat_cc',
          date: DateTime(2026, 12, 14),
        ),
      ];
      planAgent.queue.add(
        const ModificationPlan(
          criteria: TransactionQueryCriteria(
            categoryIds: ['cat_cc'],
            limit: 2,
          ),
          editSpec: OrderedModificationSpec(
            items: [
              OrderedModificationItem(
                orderIndex: 0,
                changes: ModificationFieldChanges(title: '全聯', note: '舒跑'),
              ),
              OrderedModificationItem(
                orderIndex: 1,
                changes: ModificationFieldChanges(title: '50嵐', note: '四季春'),
              ),
            ],
          ),
        ),
      );

      final step1 = await workflow.start('近兩筆信用卡分別是全聯舒跑以及50嵐四季春');
      expect(step1, isA<WorkflowRequiresInput>());
      expect(
        (step1 as WorkflowRequiresInput).suspendedState,
        isA<ModificationClarificationState>(),
      );
      expect(proposalAgent.callCount, 0);
    });

    test('Cycle A 多輪澄清後完整傳遞累積脈絡給 ProposalAgent，絕不發生狀態遺失鬼打牆', () async {
      gateway.queryResults = [
        AITransactionSummary(
          id: 501,
          title: '信用卡消費',
          money: Money(minorUnits: 280, currencyCode: 'TWD'),
          categoryId: 'cat_cc',
          date: DateTime(2026, 12, 10),
        ),
      ];
      planAgent.queue.addAll([
        const ModificationPlan(
          criteria: TransactionQueryCriteria(categoryIds: ['cat_cc']),
          needsClarification: true,
          clarificationQuestion: '請問要將這些信用卡消費改成什麼？',
        ),
        ModificationPlan(
          criteria: TransactionQueryCriteria(
            startDate: DateTime(2026, 12, 1),
            endDate: DateTime(2026, 12, 31),
            categoryIds: const ['cat_cc'],
            minAmount: 280,
            maxAmount: 280,
          ),
          editSpec: const UniformModificationSpec(
            changes: ModificationFieldChanges(
              title: '高鐵',
              needsCategoryInference: true,
            ),
          ),
        ),
      ]);
      proposalAgent.queue.add(
        const [
          RawProposalPatch(
            transactionId: 501,
            title: '高鐵',
            categoryId: 'cat_traffic',
          ),
        ],
      );

      final step1 = await workflow.start('幫我改 12 月份 280 元信用卡消費');
      final clarifyState = (step1 as WorkflowRequiresInput).suspendedState
          as ModificationClarificationState;

      final step2 = await workflow.resume('全部改成高鐵消費', clarifyState);
      expect(step2, isA<WorkflowRequiresInput>());
      expect(
        (step2 as WorkflowRequiresInput).suspendedState,
        isA<ModificationConfirmationState>(),
      );
      expect(proposalAgent.lastInput?.originalRequest, contains('全部改成高鐵消費'));
      expect(proposalAgent.lastInput?.clarificationHistory, isNotEmpty);
    });
  });
}
