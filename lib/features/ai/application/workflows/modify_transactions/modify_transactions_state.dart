import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/models/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/domain/models/workflow_step_result.dart';

/// 帳務修改工作流掛起狀態基底
abstract class ModifyTransactionsState extends WorkflowSuspendedState {
  const ModifyTransactionsState() : super(intent: AIIntent.modifyTransactions);
}

/// Cycle A：資訊不足或筆數不符時的澄清等待狀態
class ModificationClarificationState extends ModifyTransactionsState {
  final String originalRequest;
  final List<String> clarificationHistory;
  final String question;
  final int attemptCount;

  const ModificationClarificationState({
    required this.originalRequest,
    required this.clarificationHistory,
    required this.question,
    required this.attemptCount,
  });

  @override
  WorkflowInteractionSpec get interactionSpec => TextClarificationSpec(
        question: question,
      );
}

/// Cycle B：Before → After 差異預覽確認與修訂等待狀態
class ModificationConfirmationState extends ModifyTransactionsState {
  static const String confirmActionPayload = '__CONFIRM_MODIFY_TRANSACTIONS__';
  static const String cancelActionPayload = '__CANCEL_MODIFY_TRANSACTIONS__';

  final String originalRequest;
  final TransactionQueryCriteria criteria;
  final ModificationEditSpec editSpec;
  final String scopeLabel;
  final List<TransactionModificationProposal> lockedProposals;
  final List<AICategoryRef> categories;

  const ModificationConfirmationState({
    required this.originalRequest,
    required this.criteria,
    required this.editSpec,
    required this.scopeLabel,
    required this.lockedProposals,
    required this.categories,
  });

  @override
  WorkflowInteractionSpec get interactionSpec => ModificationConfirmationSpec(
        title: '確認修改以下帳務紀錄',
        scopeSummary: scopeLabel,
        proposals: lockedProposals,
        confirmLabel: '確認修改',
        confirmPayload: confirmActionPayload,
        cancelLabel: '取消',
        cancelPayload: cancelActionPayload,
      );
}
