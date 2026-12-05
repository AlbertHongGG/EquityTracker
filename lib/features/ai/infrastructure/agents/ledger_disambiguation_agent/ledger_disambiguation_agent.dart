import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_match_group.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_disambiguation_agent/ledger_disambiguation_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_disambiguation_agent/prompts.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class LedgerDisambiguationAgent
    extends BaseAgent<LedgerDisambiguationInput, LedgerDisambiguationResult> {
  LedgerDisambiguationAgent(AIProvider provider, [IApiLogger? logManager])
      : super(
          'LedgerDisambiguation',
          provider,
          category: ApiLogCategory.aiLedgerQuery,
          logManager: logManager,
        );

  @override
  Future<LedgerDisambiguationResult> execute(
    LedgerDisambiguationInput input, {
    void Function(String)? onChunk,
  }) async {
    final validIds = input.candidateGroups.map((g) => g.groupId).toSet();
    final map = await executeJsonObject(
      buildLedgerDisambiguationInspectUserPrompt(
        originalUserQuery: input.originalUserQuery,
        subjectLabel: input.subjectLabel,
        candidateGroups: input.candidateGroups,
      ),
      buildLedgerDisambiguationInspectSystemPrompt(),
      onChunk: onChunk,
    );

    final action = (map['action'] as String?)?.trim().toLowerCase();
    if (action == 'needs_selection') {
      final rawOptions = map['options'];
      final options = <LedgerDisambiguationOption>[];
      if (rawOptions is List) {
        final seenLabels = <String>{};
        for (final item in rawOptions) {
          if (item is! Map) continue;
          final label = (item['label'] as String?)?.trim() ?? '';
          final rawIds = item['group_ids'];
          if (label.isEmpty || !seenLabels.add(label) || rawIds is! List) {
            continue;
          }
          final ids = rawIds
              .whereType<String>()
              .map((id) => id.trim())
              .where(validIds.contains)
              .toSet()
              .toList(growable: false);
          if (ids.isNotEmpty) {
            options.add(LedgerDisambiguationOption(label: label, groupIds: ids));
          }
        }
      }

      if (options.length >= 2) {
        final question = (map['question'] as String?)?.trim();
        return DisambiguationNeedsSelection(
          question: (question != null && question.isNotEmpty)
              ? question
              : '找到多種與「${input.subjectLabel}」相關的紀錄，請問您想統計哪一項？',
          options: options.take(5).toList(growable: false),
        );
      }
    }

    final selectedIds = _parseValidIds(
      map['selected_group_ids'],
      validIds: validIds,
      fallbackAll: input.candidateGroups.map((g) => g.groupId).toList(),
    );
    return DisambiguationProceed(selectedIds);
  }

  /// 解析使用者在選項階段改用文字回覆時的篩選意圖
  Future<LedgerDisambiguationResult> resolveReply(
    LedgerDisambiguationReplyInput input, {
    void Function(String)? onChunk,
  }) async {
    final validIds = input.candidateGroups.map((g) => g.groupId).toSet();
    final map = await executeJsonObject(
      buildLedgerDisambiguationReplyUserPrompt(
        originalUserQuery: input.originalUserQuery,
        userReply: input.userReply,
        candidateGroups: input.candidateGroups,
      ),
      buildLedgerDisambiguationReplySystemPrompt(),
      onChunk: onChunk,
    );

    final action = (map['action'] as String?)?.trim().toLowerCase();
    if (action == 'replan') {
      final revised = (map['revised_query'] as String?)?.trim();
      return DisambiguationReplan(
        (revised != null && revised.isNotEmpty) ? revised : input.userReply,
      );
    }

    final selectedIds = _parseValidIds(
      map['selected_group_ids'],
      validIds: validIds,
      fallbackAll: const [],
    );
    if (selectedIds.isEmpty) {
      return DisambiguationReplan(input.userReply);
    }
    return DisambiguationProceed(selectedIds);
  }

  List<String> _parseValidIds(
    dynamic raw, {
    required Set<String> validIds,
    required List<String> fallbackAll,
  }) {
    if (raw is! List) return fallbackAll;
    final parsed = raw
        .whereType<String>()
        .map((id) => id.trim())
        .where(validIds.contains)
        .toSet()
        .toList(growable: false);
    return parsed.isEmpty ? fallbackAll : parsed;
  }
}
