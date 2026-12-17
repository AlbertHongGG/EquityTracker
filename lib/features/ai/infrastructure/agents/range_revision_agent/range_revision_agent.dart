import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/entities/delete_selection_mode.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/utils/ai_json_parsers.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_revision_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_revision_agent/range_revision_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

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
    final map = await executeJsonObject(
      buildRangeRevisionUserPrompt(input),
      buildRangeRevisionSystemPrompt(),
      onChunk: onChunk,
    );
    final mode = (map['mode'] as String?)?.trim().toLowerCase();
    final parsedSelectionMode =
        DeleteSelectionMode.tryFromString(map['selection_mode'] as String?);

    switch (mode) {
      case 'filter_candidates':
        final excludeIds = _parseIntList(map['exclude_ids']);
        final keepOnlyIds = _parseIntList(map['keep_only_ids']);
        final decision = FilterCandidatesDecision(
          selectionMode: parsedSelectionMode,
          excludeIds: excludeIds,
          keepOnlyIds: keepOnlyIds,
        );
        if (decision.hasAnyAction) {
          return decision;
        }
        return const RevisionClarificationDecision(
          '請說明要只刪重複項目、排除哪幾筆，或僅保留哪幾筆待刪除項目。',
        );

      case 'refine':
        final rawPatch = map['patch'];
        if (rawPatch is Map<String, dynamic>) {
          final patch = TransactionQueryPatch.fromJson(rawPatch);
          if (!patch.isEmpty) {
            return RefineRangeDecision(
              patch,
              selectionMode: parsedSelectionMode,
            );
          }
        }
        // 若 LLM 誤把純切換去重模式標成 refine，平滑容錯轉為候選清單切換
        if (parsedSelectionMode != null) {
          return FilterCandidatesDecision(selectionMode: parsedSelectionMode);
        }
        return const RevisionClarificationDecision(
          '未能辨識出您想調整的條件，請說明要更改的日期、分類、金額或關鍵字。',
        );

      case 'replace':
        final rawCriteria = map['criteria'];
        if (rawCriteria is Map<String, dynamic>) {
          return ReplaceRangeDecision(
            TransactionQueryCriteria.fromJson(rawCriteria),
            selectionMode: parsedSelectionMode ?? DeleteSelectionMode.allMatched,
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
              : '請點擊卡片上的「確認刪除／取消」按鈕，或直接輸入要更正的條件、僅刪重複或排除特定項目。',
        );
    }
  }

  List<int> _parseIntList(dynamic raw) {
    if (raw is! List) return const [];
    final ids = <int>[];
    for (final item in raw) {
      final parsed = AiJsonParsers.parseInt(item);
      if (parsed != null) ids.add(parsed);
    }
    return List<int>.unmodifiable(ids);
  }
}
