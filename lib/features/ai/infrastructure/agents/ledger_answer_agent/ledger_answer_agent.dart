import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_answer_agent/ledger_answer_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_answer_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class LedgerAnswerAgent extends BaseAgent<LedgerAnswerInput, String> {
  LedgerAnswerAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'LedgerAnswer',
          provider,
          category: ApiLogCategory.aiLedgerQuery,
          logManager: logManager,
        );

  @override
  Future<String> execute(
    LedgerAnswerInput input, {
    void Function(String)? onChunk,
  }) {
    return executeText(
      buildLedgerAnswerUserPrompt(
        originalUserQuery: input.originalUserQuery,
        report: input.report,
      ),
      buildLedgerAnswerSystemPrompt(),
      onChunk: onChunk,
    );
  }
}
