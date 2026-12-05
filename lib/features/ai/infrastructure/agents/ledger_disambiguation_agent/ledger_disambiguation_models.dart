import 'package:equity_tracker/features/ai/domain/entities/ledger_match_group.dart';

class LedgerDisambiguationInput {
  final String originalUserQuery;
  final String subjectLabel;
  final List<LedgerMatchGroup> candidateGroups;

  const LedgerDisambiguationInput({
    required this.originalUserQuery,
    required this.subjectLabel,
    required this.candidateGroups,
  });
}

class LedgerDisambiguationReplyInput {
  final String originalUserQuery;
  final String userReply;
  final List<LedgerMatchGroup> candidateGroups;

  const LedgerDisambiguationReplyInput({
    required this.originalUserQuery,
    required this.userReply,
    required this.candidateGroups,
  });
}

sealed class LedgerDisambiguationResult {
  const LedgerDisambiguationResult();
}

/// 審查通過，直接進入統計分析（可能選取全部或語意過濾後的群組）
final class DisambiguationProceed extends LedgerDisambiguationResult {
  final List<String> selectedGroupIds;

  const DisambiguationProceed(this.selectedGroupIds);
}

/// 存在異質歧義，需要由使用者從真實帳本選項中點選聚焦
final class DisambiguationNeedsSelection extends LedgerDisambiguationResult {
  final String question;
  final List<LedgerDisambiguationOption> options;

  const DisambiguationNeedsSelection({
    required this.question,
    required this.options,
  });
}

/// 使用者回覆要求改查其他項目，交回規劃師重規劃
final class DisambiguationReplan extends LedgerDisambiguationResult {
  final String revisedQuery;

  const DisambiguationReplan(this.revisedQuery);
}
