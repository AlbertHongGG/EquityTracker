import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/application/workflows/ledger_query/ledger_query_state.dart';
import 'package:equity_tracker/features/ai/application/workflows/ledger_query/ledger_query_workflow.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_update.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_match_group.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_answer_agent/ledger_answer_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_answer_agent/ledger_answer_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_disambiguation_agent/ledger_disambiguation_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_disambiguation_agent/ledger_disambiguation_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_query_planner_agent/ledger_query_planner_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_query_planner_agent/ledger_query_planner_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class _DummyProvider extends AIProvider {
  @override
  String get name => 'Dummy';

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
    AICategoryRef(id: 'food', name: '餐飲', isExpense: true),
    AICategoryRef(id: 'drink', name: '飲料', isExpense: true),
    AICategoryRef(id: 'dessert', name: '點心', isExpense: true),
  ];
  List<AITransactionSummary> analysisResult = [];

  @override
  Future<List<AICategoryRef>> getActiveCategories({bool? isExpense}) async =>
      categories;

  @override
  Future<List<AITransactionSummary>> queryTransactionsForAnalysis(
    LedgerQueryPlan plan, {
    int limit = 2000,
  }) async =>
      analysisResult;

  @override
  Future<AICategoryRef?> findCategoryByName(String name, {bool? isExpense}) async => null;
  @override
  Future<List<AITransactionSummary>> queryTransactions(TransactionQueryCriteria criteria) async => const [];
  @override
  Future<List<AITransactionViewItem>> createTransactions(List<AITransactionDraft> drafts) async => const [];
  @override
  Future<void> batchUpdateCategories(Map<int, String> txIdToNewCategoryId) async {}
  @override
  Future<void> batchUpdateTitles(Map<int, String> txIdToNewTitle) async {}
  @override
  Future<void> batchUpdateTransactions(List<AITransactionUpdate> updates) async {}
  @override
  Future<void> batchDeleteTransactions(List<int> transactionIds) async {}
}

class _FakePlannerAgent extends LedgerQueryPlannerAgent {
  final List<LedgerQueryPlanResult> queue = [];
  int callCount = 0;

  _FakePlannerAgent() : super(_DummyProvider());

  @override
  Future<LedgerQueryPlanResult> execute(
    LedgerQueryPlanInput input, {
    void Function(String)? onChunk,
  }) async {
    callCount++;
    return queue.removeAt(0);
  }
}

class _FakeDisambiguationAgent extends LedgerDisambiguationAgent {
  LedgerDisambiguationResult? inspectResult;
  LedgerDisambiguationResult? replyResult;
  int inspectCallCount = 0;
  int replyCallCount = 0;

  _FakeDisambiguationAgent() : super(_DummyProvider());

  @override
  Future<LedgerDisambiguationResult> execute(
    LedgerDisambiguationInput input, {
    void Function(String)? onChunk,
  }) async {
    inspectCallCount++;
    return inspectResult!;
  }

  @override
  Future<LedgerDisambiguationResult> resolveReply(
    LedgerDisambiguationReplyInput input, {
    void Function(String)? onChunk,
  }) async {
    replyCallCount++;
    return replyResult!;
  }
}

class _FakeAnswerAgent extends LedgerAnswerAgent {
  int callCount = 0;
  LedgerAnswerInput? lastInput;
  String responseText = '統計完成。';

  _FakeAnswerAgent() : super(_DummyProvider());

  @override
  Future<String> execute(
    LedgerAnswerInput input, {
    void Function(String)? onChunk,
  }) async {
    callCount++;
    lastInput = input;
    return responseText;
  }
}

AITransactionSummary _tx(int id, String title, String? note, String catId, int day) {
  return AITransactionSummary(
    id: id,
    title: title,
    note: note,
    money: Money(minorUnits: 60, currencyCode: 'TWD'),
    categoryId: catId,
    date: DateTime(2026, 12, day),
  );
}

void main() {
  late _FakeLedgerGateway gateway;
  late _FakePlannerAgent planner;
  late _FakeDisambiguationAgent disambiguation;
  late _FakeAnswerAgent answer;
  late LedgerQueryWorkflow workflow;

  setUp(() {
    gateway = _FakeLedgerGateway();
    planner = _FakePlannerAgent();
    disambiguation = _FakeDisambiguationAgent();
    answer = _FakeAnswerAgent();
    workflow = LedgerQueryWorkflow(
      ledgerGateway: gateway,
      plannerAgent: planner,
      disambiguationAgent: disambiguation,
      answerAgent: answer,
      nowProvider: () => DateTime(2026, 12, 5),
    );
  });

  group('LedgerQueryWorkflow Closed-Loop Tests', () {
    test('1. 單一品項直接查詢（跳過 Disambiguation，2 次 LLM）', () async {
      planner.queue.add(
        const LedgerQueryPlanned(
          LedgerQueryPlan(
            aspects: {LedgerQueryAspect.lastOccurrence},
            subjectLabel: '麥當勞',
            keyword: '麥當勞',
          ),
        ),
      );
      gateway.analysisResult = [
        _tx(1, '麥當勞', null, 'food', 1),
        _tx(2, '麥當勞', null, 'food', 4),
      ];

      final result = await workflow.start('我上次吃麥當勞是什麼時候？');

      expect(result, isA<WorkflowCompleted>());
      expect(disambiguation.inspectCallCount, 0);
      expect(answer.callCount, 1);
      expect(answer.lastInput?.report.totalCount, 2);
      final completed = result as WorkflowCompleted;
      expect(completed.payload, isA<LedgerQueryResultAttachment>());
    });

    test('2. 純分類查詢（跳過 Disambiguation）', () async {
      planner.queue.add(
        const LedgerQueryPlanned(
          LedgerQueryPlan(
            aspects: {LedgerQueryAspect.frequency},
            subjectLabel: '飲料',
            categoryIds: ['drink'],
          ),
        ),
      );
      gateway.analysisResult = [
        _tx(1, '50嵐', '珍奶', 'drink', 1),
        _tx(2, '得正', '烏龍', 'drink', 3),
      ];

      final result = await workflow.start('我最近喝飲料頻率高嗎？');

      expect(result, isA<WorkflowCompleted>());
      expect(disambiguation.inspectCallCount, 0);
      expect(answer.callCount, 1);
    });

    test('3. 查前模糊攔截 → 使用者補充後完成回答', () async {
      planner.queue.addAll([
        const LedgerQueryNeedsClarification('系統沒有「餅乾」分類，請問想查哪個品牌或品項？'),
        const LedgerQueryPlanned(
          LedgerQueryPlan(
            aspects: {LedgerQueryAspect.frequency},
            subjectLabel: '義美小泡芙',
            keyword: '義美小泡芙',
          ),
        ),
      ]);
      gateway.analysisResult = [_tx(1, '義美小泡芙', null, 'dessert', 2)];

      final step1 = await workflow.start('我最近常買餅乾嗎？');
      expect(step1, isA<WorkflowRequiresInput>());
      final suspended = (step1 as WorkflowRequiresInput).suspendedState;
      expect(suspended, isA<LedgerQueryClarificationState>());

      final step2 = await workflow.resume('義美小泡芙', suspended);
      expect(step2, isA<WorkflowCompleted>());
      expect(planner.callCount, 2);
      expect(answer.callCount, 1);
    });

    test('4. 查後多品項無歧義 → DisambiguationProceed 直接統計回答', () async {
      planner.queue.add(
        const LedgerQueryPlanned(
          LedgerQueryPlan(
            aspects: {LedgerQueryAspect.frequency},
            subjectLabel: '星巴克',
            keyword: '星巴克',
          ),
        ),
      );
      gateway.analysisResult = [
        _tx(1, '星巴克 101店', null, 'drink', 1),
        _tx(2, '星巴克 市府店', null, 'drink', 3),
      ];
      disambiguation.inspectResult = const DisambiguationProceed(['g0', 'g1']);

      final result = await workflow.start('最近去星巴克幾次？');

      expect(result, isA<WorkflowCompleted>());
      expect(disambiguation.inspectCallCount, 1);
      expect(answer.callCount, 1);
      expect(answer.lastInput?.report.totalCount, 2);
    });

    test('5a. 查後異質歧義 → 點擊選項晶片（0 LLM 過濾鎖定 IDs）', () async {
      planner.queue.add(
        const LedgerQueryPlanned(
          LedgerQueryPlan(
            aspects: {LedgerQueryAspect.frequency},
            subjectLabel: '紅茶',
            keyword: '紅茶',
          ),
        ),
      );
      gateway.analysisResult = [
        _tx(1, '翡翠紅茶', null, 'drink', 1),
        _tx(2, '翡翠紅茶', null, 'drink', 2),
        _tx(3, '紅茶蛋糕', null, 'dessert', 3),
      ];
      disambiguation.inspectResult = const DisambiguationNeedsSelection(
        question: '找到紅茶飲品與紅茶蛋糕，請問想查詢哪一種？',
        options: [
          DisambiguationOptionFixtures.drinksOnly,
          DisambiguationOptionFixtures.all,
        ],
      );

      final step1 = await workflow.start('我最近喝紅茶幾次？');
      expect(step1, isA<WorkflowRequiresInput>());
      final suspended = (step1 as WorkflowRequiresInput).suspendedState;
      expect(suspended, isA<LedgerQueryDisambiguationState>());

      // 點擊選項晶片「只看紅茶飲品」→ 0 次 DisambiguationAgent 呼叫
      final step2 = await workflow.resume('只看紅茶飲品', suspended);
      expect(step2, isA<WorkflowCompleted>());
      expect(disambiguation.replyCallCount, 0);
      expect(answer.callCount, 1);
      expect(answer.lastInput?.report.totalCount, 2);
      expect(answer.lastInput?.report.subjectLabel, '只看紅茶飲品');
    });

    test('5b. 查後異質歧義 → 改用文字補充篩選（resolveReply）', () async {
      planner.queue.add(
        const LedgerQueryPlanned(
          LedgerQueryPlan(
            aspects: {LedgerQueryAspect.frequency},
            subjectLabel: '紅茶',
            keyword: '紅茶',
          ),
        ),
      );
      gateway.analysisResult = [
        _tx(1, '翡翠紅茶', null, 'drink', 1),
        _tx(2, '紅茶蛋糕', null, 'dessert', 3),
      ];
      disambiguation.inspectResult = const DisambiguationNeedsSelection(
        question: '請問想查詢哪一種？',
        options: [
          DisambiguationOptionFixtures.drinksOnly,
          DisambiguationOptionFixtures.all,
        ],
      );
      disambiguation.replyResult = const DisambiguationProceed(['g0']);

      final step1 = await workflow.start('喝紅茶幾次？');
      final suspended = (step1 as WorkflowRequiresInput).suspendedState;

      final step2 = await workflow.resume('只要飲料不要蛋糕', suspended);
      expect(step2, isA<WorkflowCompleted>());
      expect(disambiguation.replyCallCount, 1);
      expect(answer.lastInput?.report.totalCount, 1);
    });

    test('6. 查無資料零結果短路（不呼叫 Disambiguation 與 AnswerAgent）', () async {
      planner.queue.add(
        const LedgerQueryPlanned(
          LedgerQueryPlan(
            aspects: {LedgerQueryAspect.lastOccurrence},
            subjectLabel: '鼎泰豐',
            keyword: '鼎泰豐',
          ),
        ),
      );
      gateway.analysisResult = const [];

      final result = await workflow.start('我上次吃鼎泰豐是什麼時候？');

      expect(result, isA<WorkflowCompleted>());
      expect((result as WorkflowCompleted).message, contains('查無'));
      expect(disambiguation.inspectCallCount, 0);
      expect(answer.callCount, 0);
    });
  });
}

class DisambiguationOptionFixtures {
  static const drinksOnly = LedgerDisambiguationOption(
    label: '只看紅茶飲品',
    groupIds: ['g0'],
  );
  static const all = LedgerDisambiguationOption(
    label: '全部紅茶相關',
    groupIds: ['g0', 'g1'],
  );
}
