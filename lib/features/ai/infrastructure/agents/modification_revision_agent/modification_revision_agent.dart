import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_revision_agent/modification_revision_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_revision_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class ModificationRevisionAgent extends BaseAgent<ModificationRevisionInput,
    ModificationRevisionDecision> {
  ModificationRevisionAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'ModificationRevision',
          provider,
          category: ApiLogCategory.aiModifyTransactions,
          logManager: logManager,
        );

  @override
  Future<ModificationRevisionDecision> execute(
    ModificationRevisionInput input, {
    void Function(String)? onChunk,
  }) async {
    try {
      final map = await executeJsonObject(
        buildModificationRevisionUserPrompt(input),
        buildModificationRevisionSystemPrompt(),
        onChunk: onChunk,
      );
      return parseModificationRevisionJson(map);
    } catch (_) {
      return const RevisionClarificationDecision(
        '無法判斷您的微調指示，請說明要調整的項目，或直接點擊下方「確認修改」／「取消」按鈕。',
      );
    }
  }
}
