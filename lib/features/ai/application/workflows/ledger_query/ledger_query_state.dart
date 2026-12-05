import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_match_group.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/models/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/domain/models/workflow_step_result.dart';

/// 帳本問答工作流掛起狀態基底
sealed class LedgerQuerySuspendedState extends WorkflowSuspendedState {
  const LedgerQuerySuspendedState() : super(intent: AIIntent.queryLedger);
}

/// 查前模糊／寬泛請求澄清狀態
final class LedgerQueryClarificationState extends LedgerQuerySuspendedState {
  final String question;

  const LedgerQueryClarificationState({required this.question});

  @override
  WorkflowInteractionSpec get interactionSpec =>
      TextClarificationSpec(question: question);
}

/// 查後多品項歧義選項狀態（鎖定真實帳本交易快照與群組映射）
final class LedgerQueryDisambiguationState extends LedgerQuerySuspendedState {
  final String originalUserQuery;
  final String question;
  final LedgerQueryPlan plan;
  final List<AITransactionSummary> matchedTransactions;
  final List<LedgerMatchGroup> groups;
  final List<LedgerDisambiguationOption> options;

  const LedgerQueryDisambiguationState({
    required this.originalUserQuery,
    required this.question,
    required this.plan,
    required this.matchedTransactions,
    required this.groups,
    required this.options,
  });

  @override
  WorkflowInteractionSpec get interactionSpec => OptionSelectionSpec(
        message: question,
        options: options.map((o) => o.label).toList(growable: false),
        kind: OptionSelectionKind.queryFilter,
      );
}
