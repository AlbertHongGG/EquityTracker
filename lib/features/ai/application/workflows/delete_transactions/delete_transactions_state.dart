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

/// 範圍不足／模糊時，掛起並引導使用者補充刪除條件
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

/// 已查詢並鎖定目標快照，掛起等待使用者按下確認／取消或輸入文字更正範圍
final class DeleteConfirmationState extends DeleteTransactionsSuspendedState {
  final TransactionQueryCriteria criteria;
  final String rangeLabel;
  final List<AITransactionSummary> matchedTransactions;

  const DeleteConfirmationState({
    required this.criteria,
    required this.rangeLabel,
    required this.matchedTransactions,
  });

  String get confirmationMessage => '確認刪除($rangeLabel)的項目嗎?';

  int get totalAmount =>
      matchedTransactions.fold<int>(0, (sum, tx) => sum + tx.amount);

  List<int> get lockedTransactionIds =>
      matchedTransactions.map((tx) => tx.id).toList(growable: false);

  @override
  WorkflowInteractionSpec get interactionSpec => DestructiveConfirmationSpec(
        confirmationMessage: confirmationMessage,
        affectedCount: matchedTransactions.length,
        totalAmount: totalAmount,
        previewItems: matchedTransactions,
        revisionHint: '點擊上方按鈕即可執行，或直接輸入文字更正／重新選取範圍',
        confirmLabel: DeleteConfirmationActions.confirm,
        confirmPayload: DeleteConfirmationActions.confirm,
        cancelLabel: DeleteConfirmationActions.cancel,
        cancelPayload: DeleteConfirmationActions.cancel,
      );
}
