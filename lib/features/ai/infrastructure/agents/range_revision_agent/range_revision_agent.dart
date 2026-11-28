import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/logging/data/api_log_manager.dart';
import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_revision_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_revision_agent/range_revision_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/provider_factory.dart';

class RangeRevisionAgent
    extends BaseAgent<RangeRevisionInput, RangeRevisionDecision> {
  RangeRevisionAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'RangeRevision',
          provider,
          category: ApiLogCategory.aiRangeDelete,
          logManager: logManager,
        );

  @override
  Future<RangeRevisionDecision> execute(
    RangeRevisionInput input, {
    void Function(String)? onChunk,
  }) async {
    final systemPrompt = buildRangeRevisionSystemPrompt();
    final userPrompt = buildRangeRevisionUserPrompt(input);

    String resultText = '';
    final stream = executeStreamPrompt(userPrompt, systemPrompt);

    await for (final chunk in stream) {
      resultText += chunk;
      if (onChunk != null) onChunk(chunk);
    }

    try {
      final map = extractJson<Map<String, dynamic>>(resultText, 'object');
      final mode = (map['mode'] as String?)?.trim().toLowerCase();

      switch (mode) {
        case 'refine':
          final rawPatch = map['patch'];
          if (rawPatch is Map<String, dynamic>) {
            final patch = TransactionQueryPatch.fromJson(rawPatch);
            if (!patch.isEmpty) {
              return RefineRangeDecision(patch);
            }
          }
          return const RevisionClarificationDecision(
            '未能辨識出您想調整的條件，請說明要更改的日期、分類、金額或關鍵字。',
          );

        case 'replace':
          final rawCriteria = map['criteria'];
          if (rawCriteria is Map<String, dynamic>) {
            return ReplaceRangeDecision(
              TransactionQueryCriteria.fromJson(rawCriteria),
            );
          }
          return const RevisionClarificationDecision(
            '未能辨識出新的刪除範圍，請重新說明具體的日期、分類或關鍵字。',
          );

        case 'cancel':
          return const CancelRevisionDecision();

        case 'confirm_hint':
          return const ConfirmHintDecision();

        default:
          final question = (map['clarification_question'] as String?)?.trim();
          return RevisionClarificationDecision(
            (question != null && question.isNotEmpty)
                ? question
                : '請點擊卡片上的「確認刪除／取消」按鈕，或直接輸入要更正的日期、分類或關鍵字。',
          );
      }
    } catch (_) {
      return const RevisionClarificationDecision(
        '無法理解您的回覆，請點擊卡片上的「確認刪除／取消」按鈕，或輸入更明確的範圍條件。',
      );
    }
  }
}

final rangeRevisionAgentProvider = Provider<RangeRevisionAgent>((ref) {
  return RangeRevisionAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});
