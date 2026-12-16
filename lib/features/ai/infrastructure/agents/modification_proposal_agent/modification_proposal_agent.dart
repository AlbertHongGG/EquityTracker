import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_proposal_agent/modification_proposal_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_proposal_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class ModificationProposalAgent
    extends BaseAgent<ModificationProposalInput, ModificationProposalResult> {
  ModificationProposalAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'ModificationProposal',
          provider,
          category: ApiLogCategory.aiModifyTransactions,
          logManager: logManager,
        );

  @override
  Future<ModificationProposalResult> execute(
    ModificationProposalInput input, {
    void Function(String)? onChunk,
  }) async {
    try {
      final map = await executeJsonObject(
        buildModificationProposalUserPrompt(input),
        buildModificationProposalSystemPrompt(),
        onChunk: onChunk,
      );
      return parseModificationProposalJson(map);
    } catch (_) {
      return const ModificationProposalNeedsClarification(
        '規劃逐筆修改提案時發生異常，請重新描述或縮小修改範圍。',
      );
    }
  }
}
