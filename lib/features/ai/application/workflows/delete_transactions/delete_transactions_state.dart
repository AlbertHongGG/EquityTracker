import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/delete_selection_mode.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/services/money_summary_formatter.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';

/// 範圍刪除確認卡片之確定性快捷指令常數
abstract final class DeleteConfirmationActions {
  static const String confirmLabel = '確認刪除';
  static const String cancelLabel = '取消';
  static const String confirmPayload = '__CONFIRM_DELETE_TRANSACTIONS__';
  static const String cancelPayload = '__CANCEL_DELETE_TRANSACTIONS__';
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
  WorkflowInteractionSpec get interactionSpec => const TextClarificationSpec();
}

final class DeleteConfirmationState extends DeleteTransactionsSuspendedState {
  final TransactionQueryCriteria criteria;
  final String rangeLabel;

  /// DB 依當前 [criteria] 查出的完整基準集合（供去重／全刪無損切換，零重查）
  final List<AITransactionSummary> allMatchedTransactions;

  /// 實際鎖定即將刪除的目標子集（預覽與實際刪除 ID 唯一真實來源）
  final List<AITransactionSummary> matchedTransactions;

  final DeleteSelectionMode selectionMode;
  final bool isManuallyFiltered;

  DeleteConfirmationState({
    required this.criteria,
    required this.rangeLabel,
    required this.matchedTransactions,
    List<AITransactionSummary>? allMatchedTransactions,
    this.selectionMode = DeleteSelectionMode.allMatched,
    this.isManuallyFiltered = false,
  }) : allMatchedTransactions = allMatchedTransactions ?? matchedTransactions;

  String get totalAmountSummary =>
      formatGroupedMoneyTotals(matchedTransactions);

  List<int> get lockedTransactionIds =>
      matchedTransactions.map((tx) => tx.id).toList(growable: false);

  String get displayScopeSummary {
    final parts = <String>[
      if (rangeLabel.isNotEmpty) rangeLabel,
      if (selectionMode == DeleteSelectionMode.duplicatesOnly) '僅重複副本',
      if (isManuallyFiltered) '已調整清單',
    ];
    return parts.join(' · ');
  }

  @override
  WorkflowInteractionSpec get interactionSpec => DestructiveConfirmationSpec(
        title: '確認刪除項目',
        scopeSummary: displayScopeSummary,
        affectedCount: matchedTransactions.length,
        totalAmountSummary: totalAmountSummary,
        previewItems: matchedTransactions,
        confirmLabel: DeleteConfirmationActions.confirmLabel,
        confirmPayload: DeleteConfirmationActions.confirmPayload,
        cancelLabel: DeleteConfirmationActions.cancelLabel,
        cancelPayload: DeleteConfirmationActions.cancelPayload,
      );
}
