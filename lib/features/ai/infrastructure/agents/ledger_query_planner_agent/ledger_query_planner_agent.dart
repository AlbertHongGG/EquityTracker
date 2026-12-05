import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_query_planner_agent/ledger_query_planner_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_query_planner_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class LedgerQueryPlannerAgent
    extends BaseAgent<LedgerQueryPlanInput, LedgerQueryPlanResult> {
  LedgerQueryPlannerAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'LedgerQueryPlanner',
          provider,
          category: ApiLogCategory.aiLedgerQuery,
          logManager: logManager,
        );

  @override
  Future<LedgerQueryPlanResult> execute(
    LedgerQueryPlanInput input, {
    void Function(String)? onChunk,
  }) async {
    final systemPrompt = buildLedgerQueryPlannerSystemPrompt(
      currentDate: input.currentDate,
      categories: input.categories,
    );
    final userPrompt = buildLedgerQueryPlannerUserPrompt(input.userInput);

    final map = await executeJsonObject(
      userPrompt,
      systemPrompt,
      onChunk: onChunk,
    );

    if (map['needs_clarification'] == true) {
      final question = (map['clarification_question'] as String?)?.trim();
      return LedgerQueryNeedsClarification(
        (question != null && question.isNotEmpty)
            ? question
            : '請指定具體的店家名稱、品項關鍵字或系統分類，讓我幫您精確查詢。',
      );
    }

    final plan = LedgerQueryPlan.fromJson(map);
    if (!plan.hasSubstantiveFilter) {
      return const LedgerQueryNeedsClarification(
        '查詢條件過於寬泛，請告訴我具體的店家、品項或想查詢的時間／分類。',
      );
    }

    return LedgerQueryPlanned(plan);
  }
}
