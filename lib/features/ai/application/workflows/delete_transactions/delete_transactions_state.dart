import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/models/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/domain/models/workflow_step_result.dart';

/// 範圍刪除確認卡片之確定性快捷指令常數
abstract final class DeleteConfirmationActions {
  static const String confirm = '確認刪除';
  static const String cancel = '取消';
}

sealed class DeleteTransactionsSuspendedState extends WorkflowSuspendedState {
  const DeleteTransactionsSuspendedState()
      : super(intent: AIIntent.deleteTransactions);
}

final class DeleteRangeClarificationState
    extends DeleteTransactionsSuspendedState {
  final String question;

  const DeleteRangeClarificationState({
    required this.question,
  });

  @override
  WorkflowInteractionSpec get interactionSpec => TextClarificationSpec(
        question: question,
      );
}

final class DeleteConfirmationState extends DeleteTransactionsSuspendedState {
  final TransactionQueryCriteria criteria;
  final String rangeLabel;
  final List<AITransactionSummary> matchedTransactions;

  const DeleteConfirmationState({
    required this.criteria,
    required this.rangeLabel,
    required this.matchedTransactions,
  });

  String get totalAmountSummary =>
      formatGroupedMoneyTotals(matchedTransactions);

  List<int> get lockedTransactionIds =>
      matchedTransactions.map((tx) => tx.id).toList(growable: false);

  @override
  WorkflowInteractionSpec get interactionSpec => DestructiveConfirmationSpec(
        title: '確認刪除項目',
        scopeSummary: rangeLabel,
        affectedCount: matchedTransactions.length,
        totalAmountSummary: totalAmountSummary,
        previewItems: matchedTransactions,
        confirmLabel: DeleteConfirmationActions.confirm,
        confirmPayload: DeleteConfirmationActions.confirm,
        cancelLabel: DeleteConfirmationActions.cancel,
        cancelPayload: DeleteConfirmationActions.cancel,
      );
}
