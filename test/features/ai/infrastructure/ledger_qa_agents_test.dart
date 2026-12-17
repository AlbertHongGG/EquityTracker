import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_match_group.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/services/ledger_analytics_engine.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_answer_agent/ledger_answer_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_answer_agent/ledger_answer_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_disambiguation_agent/ledger_disambiguation_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_disambiguation_agent/ledger_disambiguation_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_query_planner_agent/ledger_query_planner_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_query_planner_agent/ledger_query_planner_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class _StubAIProvider extends AIProvider {
  final String responseText;
  _StubAIProvider(this.responseText);

  @override
  String get name => 'Stub';

  @override
  String get model => 'stub-model';

  @override
  Future<GenerateResponse> generate(GenerateRequest request) async =>
      GenerateResponse(text: responseText);

  @override
  Stream<GenerateResponse> generateStream(GenerateRequest request) async* {
    yield GenerateResponse(text: responseText);
  }
}

void main() {
  group('LedgerQueryPlannerAgent', () {
    test('解析精確查詢回傳 LedgerQueryPlanned', () async {
      final agent = LedgerQueryPlannerAgent(
        _StubAIProvider('''
        {
          "needs_clarification": false,
          "aspects": ["first_occurrence", "last_occurrence"],
          "subject_label": "麥當勞",
          "keyword": "麥當勞",
          "category_ids": [],
          "start_date": null,
          "end_date": null,
          "is_expense": true
        }
        '''),
      );

      final result = await agent.execute(
        LedgerQueryPlanInput(
          userInput: '第一次和上次吃麥當勞是什麼時候？',
          currentDate: DateTime(2026, 12, 5),
          categories: const [
            AICategoryRef(id: 'food', name: '餐飲', isExpense: true),
          ],
        ),
      );

      expect(result, isA<LedgerQueryPlanned>());
      final plan = (result as LedgerQueryPlanned).plan;
      expect(plan.aspects, {
        LedgerQueryAspect.firstOccurrence,
        LedgerQueryAspect.lastOccurrence,
      });
      expect(plan.keyword, '麥當勞');
      expect(plan.startDate, isNull);
    });

    test('寬泛查詢回傳 LedgerQueryNeedsClarification', () async {
      final agent = LedgerQueryPlannerAgent(
        _StubAIProvider('''
        {
          "needs_clarification": true,
          "clarification_question": "系統沒有「飲料」分類，請問您想查哪家飲料店或飲品？"
        }
        '''),
      );

      final result = await agent.execute(
        LedgerQueryPlanInput(
          userInput: '最近喝飲料頻率高嗎？',
          currentDate: DateTime(2026, 12, 5),
          categories: const [
            AICategoryRef(id: 'food', name: '餐飲', isExpense: true),
          ],
        ),
      );

      expect(result, isA<LedgerQueryNeedsClarification>());
      expect(
        (result as LedgerQueryNeedsClarification).question,
        contains('飲料'),
      );
    });
  });

  group('LedgerDisambiguationAgent', () {
    final groups = [
      LedgerMatchGroup(
        groupId: 'g0',
        displayLabel: '翡翠紅茶',
        categoryNames: const ['飲料'],
        count: 5,
        latestDate: DateTime(2026, 12, 1),
        transactionIds: const [1, 2, 3, 4, 5],
      ),
      LedgerMatchGroup(
        groupId: 'g1',
        displayLabel: '紅茶蛋糕',
        categoryNames: const ['點心'],
        count: 1,
        latestDate: DateTime(2026, 11, 20),
        transactionIds: const [6],
      ),
    ];

    test('異質歧義時過濾無效 groupId 並回傳 DisambiguationNeedsSelection', () async {
      final agent = LedgerDisambiguationAgent(
        _StubAIProvider('''
        {
          "action": "needs_selection",
          "question": "找到飲品與蛋糕項目，想查詢哪一種？",
          "options": [
            {"label": "只看紅茶飲品", "group_ids": ["g0", "hallucinated_id"]},
            {"label": "全部紅茶相關", "group_ids": ["g0", "g1"]}
          ]
        }
        '''),
      );

      final result = await agent.execute(
        LedgerDisambiguationInput(
          originalUserQuery: '我最近喝紅茶幾次？',
          subjectLabel: '紅茶',
          candidateGroups: groups,
        ),
      );

      expect(result, isA<DisambiguationNeedsSelection>());
      final selection = result as DisambiguationNeedsSelection;
      expect(selection.options.length, 2);
      expect(selection.options[0].groupIds, ['g0']);
      expect(selection.options[1].groupIds, ['g0', 'g1']);
    });

    test('resolveReply 支援重規劃 DisambiguationReplan', () async {
      final agent = LedgerDisambiguationAgent(
        _StubAIProvider('''
        {
          "action": "replan",
          "revised_query": "改查綠茶"
        }
        '''),
      );

      final result = await agent.resolveReply(
        LedgerDisambiguationReplyInput(
          originalUserQuery: '紅茶',
          userReply: '算了改查綠茶',
          candidateGroups: groups,
        ),
      );

      expect(result, isA<DisambiguationReplan>());
      expect((result as DisambiguationReplan).revisedQuery, '改查綠茶');
    });
  });

  group('LedgerAnswerAgent', () {
    test('透過 executeText 回傳簡潔回答', () async {
      final agent = LedgerAnswerAgent(
        _StubAIProvider('最近一次吃麥當勞是 2026/12/01（4 天前），消費 NT\$150。'),
      );
      final report = LedgerAnalyticsEngine(
        nowProvider: () => DateTime(2026, 12, 5),
      ).analyze(
        plan: const LedgerQueryPlan(
          aspects: {LedgerQueryAspect.lastOccurrence},
          subjectLabel: '麥當勞',
          keyword: '麥當勞',
        ),
        transactions: [
          AITransactionSummary(
            id: 1,
            title: '麥當勞',
            money: Money(minorUnits: 150, currencyCode: 'TWD'),
            categoryId: 'food',
            date: DateTime(2026, 12, 1),
          ),
        ],
      );

      final answer = await agent.execute(
        LedgerAnswerInput(
          originalUserQuery: '我上次吃麥當勞是什麼時候？',
          report: report,
        ),
      );

      expect(answer, contains('2026/12/01'));
    });
  });
}
