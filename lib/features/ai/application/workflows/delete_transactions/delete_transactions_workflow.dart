import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/features/ai/application/workflows/delete_transactions/delete_transactions_state.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/models/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/models/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/ai/domain/services/criteria_label_formatter.dart';
import 'package:equity_tracker/features/ai/domain/services/criteria_validator.dart';
import 'package:equity_tracker/features/ai/domain/workflows/i_ai_workflow.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_extraction_agent/range_extraction_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_extraction_agent/range_extraction_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_revision_agent/range_revision_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_revision_agent/range_revision_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/gateways/ledger_gateway_impl.dart';

class DeleteTransactionsWorkflow implements IAIWorkflow {
  final ILedgerGateway ledgerGateway;
  final RangeExtractionAgent rangeExtractionAgent;
  final RangeRevisionAgent rangeRevisionAgent;
  final CriteriaValidator criteriaValidator;
  final CriteriaLabelFormatter criteriaLabelFormatter;
  final DateTime Function() _now;

  DeleteTransactionsWorkflow({
    required this.ledgerGateway,
    required this.rangeExtractionAgent,
    required this.rangeRevisionAgent,
    this.criteriaValidator = const CriteriaValidator(),
    this.criteriaLabelFormatter = const CriteriaLabelFormatter(),
    DateTime Function()? nowProvider,
  }) : _now = nowProvider ?? DateTime.now;

  @override
  AIIntent get supportedIntent => AIIntent.deleteTransactions;

  @override
  Future<WorkflowStepResult> start(
    String userInput, {
    void Function(String step)? onProgress,
  }) {
    return _extractAndPreview(userInput, onProgress: onProgress);
  }

  @override
  Future<WorkflowStepResult> resume(
    String userReply,
    WorkflowSuspendedState suspendedState, {
    void Function(String step)? onProgress,
  }) async {
    if (suspendedState is! DeleteTransactionsSuspendedState) {
      return const WorkflowFailed('無效的範圍刪除工作流狀態');
    }

    switch (suspendedState) {
      case DeleteRangeClarificationState():
        return _extractAndPreview(userReply, onProgress: onProgress);

      case DeleteConfirmationState():
        final trimmed = userReply.trim();

        // 1. 確定性快捷按鈕：確認刪除（直接使用鎖定的快照 IDs，零 LLM 延遲）
        if (trimmed == DeleteConfirmationActions.confirm) {
          onProgress?.call(
            '正在刪除 ${suspendedState.matchedTransactions.length} 筆記帳項目...',
          );
          await ledgerGateway.batchDeleteTransactions(
            suspendedState.lockedTransactionIds,
          );

          return WorkflowCompleted(
            message:
                '已成功刪除「${suspendedState.rangeLabel}」共 ${suspendedState.matchedTransactions.length} 筆記帳項目（總計 \$${suspendedState.totalAmount}）。',
            payload: DeletedTransactionsAttachment(
              rangeLabel: suspendedState.rangeLabel,
              items: suspendedState.matchedTransactions,
              totalAmount: suspendedState.totalAmount,
            ),
          );
        }

        // 2. 確定性快捷按鈕：取消操作
        if (trimmed == DeleteConfirmationActions.cancel) {
          return const WorkflowCompleted(
            message: '已取消刪除操作，未變更任何記帳項目。',
          );
        }

        // 3. 使用者輸入文字 → 交由專責 RangeRevisionAgent 判定修訂／重選／取消／提示
        return _reviseAndPreview(
          userReply: trimmed,
          currentState: suspendedState,
          onProgress: onProgress,
        );
    }
  }

  Future<WorkflowStepResult> _extractAndPreview(
    String userInput, {
    void Function(String step)? onProgress,
  }) async {
    onProgress?.call('正在解析刪除範圍...');
    final categories = await ledgerGateway.getActiveCategories();

    final extractionResult = await rangeExtractionAgent.execute(
      RangeExtractionInput(
        userInput: userInput,
        currentDate: _now(),
        categories: categories,
      ),
    );

    switch (extractionResult) {
      case RangeExtractionNeedsClarification(:final question):
        return WorkflowRequiresInput(
          DeleteRangeClarificationState(question: question),
        );

      case RangeExtracted(:final criteria):
        return _validateAndPreview(
          rawCriteria: criteria,
          categories: categories,
          onProgress: onProgress,
        );
    }
  }

  Future<WorkflowStepResult> _reviseAndPreview({
    required String userReply,
    required DeleteConfirmationState currentState,
    void Function(String step)? onProgress,
  }) async {
    onProgress?.call('正在依據您的回覆重新規劃刪除範圍...');
    final categories = await ledgerGateway.getActiveCategories();

    final decision = await rangeRevisionAgent.execute(
      RangeRevisionInput(
        userReply: userReply,
        currentDate: _now(),
        categories: categories,
        previousCriteria: currentState.criteria,
        previousRangeLabel: currentState.rangeLabel,
      ),
    );

    switch (decision) {
      case RefineRangeDecision(:final patch):
        final mergedCriteria = currentState.criteria.applyPatch(patch);
        return _validateAndPreview(
          rawCriteria: mergedCriteria,
          categories: categories,
          fallbackConfirmationState: currentState,
          onProgress: onProgress,
        );

      case ReplaceRangeDecision(:final newCriteria):
        return _validateAndPreview(
          rawCriteria: newCriteria,
          categories: categories,
          fallbackConfirmationState: currentState,
          onProgress: onProgress,
        );

      case CancelRevisionDecision():
        return const WorkflowCompleted(
          message: '已取消刪除操作，未變更任何記帳項目。',
        );

      case ConfirmHintDecision():
        return WorkflowRequiresInput(
          currentState,
          promptMessage: '為確保資料安全，請直接點擊下方「確認刪除」按鈕執行，或點擊「取消」中止。',
        );

      case RevisionClarificationDecision(:final question):
        return WorkflowRequiresInput(
          currentState,
          promptMessage: question,
        );
    }
  }

  Future<WorkflowStepResult> _validateAndPreview({
    required TransactionQueryCriteria rawCriteria,
    required List<AICategoryRef> categories,
    DeleteConfirmationState? fallbackConfirmationState,
    void Function(String step)? onProgress,
  }) async {
    final validCategoryIds = categories.map((c) => c.id).toSet();
    final validation = criteriaValidator.validate(
      rawCriteria,
      validCategoryIds: validCategoryIds,
    );

    switch (validation) {
      case CriteriaInvalid(:final reason):
        if (fallbackConfirmationState != null) {
          return WorkflowRequiresInput(
            fallbackConfirmationState,
            promptMessage: reason,
          );
        }
        return WorkflowRequiresInput(
          DeleteRangeClarificationState(question: reason),
        );

      case CriteriaValid(:final criteria):
        final rangeLabel = criteriaLabelFormatter.format(
          criteria,
          categories: categories,
        );

        onProgress?.call('正在查詢「$rangeLabel」的記帳項目...');
        final matched = await ledgerGateway.queryTransactions(criteria);

        if (matched.isEmpty) {
          return WorkflowCompleted(
            message: '在「$rangeLabel」中沒有找到任何符合條件的記帳項目。',
          );
        }

        return WorkflowRequiresInput(
          DeleteConfirmationState(
            criteria: criteria,
            rangeLabel: rangeLabel,
            matchedTransactions: matched,
          ),
        );
    }
  }
}

final deleteTransactionsWorkflowProvider =
    Provider<DeleteTransactionsWorkflow>((ref) {
  return DeleteTransactionsWorkflow(
    ledgerGateway: ref.watch(ledgerGatewayProvider),
    rangeExtractionAgent: ref.watch(rangeExtractionAgentProvider),
    rangeRevisionAgent: ref.watch(rangeRevisionAgentProvider),
  );
});
