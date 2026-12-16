import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_plan_agent/modification_plan_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_plan_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class ModificationPlanAgent
    extends BaseAgent<ModificationPlanInput, ModificationPlan> {
  ModificationPlanAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'ModificationPlan',
          provider,
          category: ApiLogCategory.aiModifyTransactions,
          logManager: logManager,
        );

  @override
  Future<ModificationPlan> execute(
    ModificationPlanInput input, {
    void Function(String)? onChunk,
  }) async {
    final map = await executeJsonObject(
      buildModificationPlanUserPrompt(input),
      buildModificationPlanSystemPrompt(
        currentDate: input.currentDate,
        categories: input.categories,
      ),
      onChunk: onChunk,
    );
    return parseModificationPlanJson(map);
  }
}
