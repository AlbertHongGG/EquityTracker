import 'package:equity_tracker/features/ai/application/workflows/delete_transactions/delete_transactions_state.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/entities/delete_selection_mode.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/ai/domain/services/criteria_label_formatter.dart';
import 'package:equity_tracker/features/ai/domain/services/criteria_validator.dart';
import 'package:equity_tracker/features/ai/domain/services/duplicate_transaction_detector.dart';
import 'package:equity_tracker/features/ai/domain/workflows/i_ai_workflow.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_descriptor.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_extraction_agent/range_extraction_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_extraction_agent/range_extraction_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_revision_agent/range_revision_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_revision_agent/range_revision_models.dart';

class DeleteTransactionsWorkflow implements IAIWorkflow {
  final ILedgerGateway ledgerGateway;
  final RangeExtractionAgent rangeExtractionAgent;
  final RangeRevisionAgent rangeRevisionAgent;
  final CriteriaValidator criteriaValidator;
  final CriteriaLabelFormatter criteriaLabelFormatter;
  final DuplicateTransactionDetector duplicateDetector;
  final DateTime Function() _now;

  DeleteTransactionsWorkflow({
    required this.ledgerGateway,
    required this.rangeExtractionAgent,
    required this.rangeRevisionAgent,
    this.criteriaValidator = const CriteriaValidator(),
    this.criteriaLabelFormatter = const CriteriaLabelFormatter(),
    this.duplicateDetector = const DuplicateTransactionDetector(),
    DateTime Function()? nowProvider,
  }) : _now = nowProvider ?? DateTime.now;

  @override
  WorkflowDescriptor get descriptor => const WorkflowDescriptor(
        intent: AIIntent.deleteTransactions,
        displayName: '範圍批次刪除記帳',
        description:
            '使用者想要刪除、清除、移除某個時間區間、分類、店家或條件範圍內的記帳紀錄，或刪除重複記帳項目。',
        examples: [
          '幫我刪除昨天的餐飲消費',
          '把 12/15 全聯重複的記帳刪掉',
          '清除 11/1 到 11/15 的記帳',
        ],
      );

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
        if (trimmed == DeleteConfirmationActions.confirmPayload) {
          onProgress?.call(
            '正在刪除 ${suspendedState.matchedTransactions.length} 筆記帳項目...',
          );
          await ledgerGateway.batchDeleteTransactions(
            suspendedState.lockedTransactionIds,
          );

          return WorkflowCompleted(
            message:
                '已刪除 **${suspendedState.matchedTransactions.length} 筆**記帳項目。',
            payload: DeletedTransactionsAttachment(
              items: suspendedState.matchedTransactions,
              totalAmountSummary: suspendedState.totalAmountSummary,
            ),
          );
        }

        // 2. 確定性快捷按鈕：取消操作
        if (trimmed == DeleteConfirmationActions.cancelPayload) {
          return const WorkflowCompleted(
            message: '已取消刪除操作，未變更任何記帳項目。',
          );
        }

        // 3. 使用者輸入自然語言 → 交由專責 RangeRevisionAgent 判定去重／微調／修訂／取消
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
          promptMessage: question,
        );

      case RangeExtracted(:final criteria, :final selectionMode):
        return _validateAndPreview(
          rawCriteria: criteria,
          selectionMode: selectionMode,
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
    onProgress?.call('正在依據您的回覆重新規劃刪除項目...');
    final categories = await ledgerGateway.getActiveCategories();

    final decision = await rangeRevisionAgent.execute(
      RangeRevisionInput(
        userReply: userReply,
        currentDate: _now(),
        categories: categories,
        previousCriteria: currentState.criteria,
        previousRangeLabel: currentState.rangeLabel,
        currentSelectionMode: currentState.selectionMode,
        currentCandidates: currentState.matchedTransactions,
      ),
    );

    switch (decision) {
      case FilterCandidatesDecision():
        return _applyCandidateFilter(
          currentState: currentState,
          decision: decision,
        );

      case RefineRangeDecision(:final patch, :final selectionMode):
        final mergedCriteria = currentState.criteria.applyPatch(patch);
        return _validateAndPreview(
          rawCriteria: mergedCriteria,
          selectionMode: selectionMode ?? currentState.selectionMode,
          categories: categories,
          fallbackConfirmationState: currentState,
          onProgress: onProgress,
        );

      case ReplaceRangeDecision(:final newCriteria, :final selectionMode):
        return _validateAndPreview(
          rawCriteria: newCriteria,
          selectionMode: selectionMode,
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

  WorkflowStepResult _applyCandidateFilter({
    required DeleteConfirmationState currentState,
    required FilterCandidatesDecision decision,
  }) {
    var nextMode = currentState.selectionMode;
    var working = List<AITransactionSummary>.from(
      currentState.matchedTransactions,
    );
    var manuallyFiltered = currentState.isManuallyFiltered;
    String? promptMessage;

    if (decision.selectionMode != null) {
      nextMode = decision.selectionMode!;
      manuallyFiltered = false;
      if (nextMode == DeleteSelectionMode.duplicatesOnly) {
        final detection =
            duplicateDetector.detect(currentState.allMatchedTransactions);
        if (!detection.hasDuplicates) {
          return WorkflowRequiresInput(
            currentState,
            promptMessage:
                '在目前範圍共 ${currentState.allMatchedTransactions.length} 筆紀錄中未發現重複項目，已維持原確認清單；若無需刪除請點擊「取消」。',
          );
        }
        working = List<AITransactionSummary>.from(detection.duplicatesToDelete);
        promptMessage =
            '已從共 ${currentState.allMatchedTransactions.length} 筆紀錄中篩選出 **${detection.duplicateGroupCount} 組重複**，每組保留最早 1 筆正本，以下列出 **${working.length} 筆** 多餘副本供您確認。';
      } else {
        working = List<AITransactionSummary>.from(
          currentState.allMatchedTransactions,
        );
        promptMessage = '已還原目前範圍全部 **${working.length} 筆** 紀錄供您確認。';
      }
    }

    if (decision.keepOnlyIds.isNotEmpty) {
      final keepSet = decision.keepOnlyIds.toSet();
      final filtered =
          working.where((tx) => keepSet.contains(tx.id)).toList(growable: false);
      if (filtered.isEmpty) {
        return WorkflowRequiresInput(
          currentState,
          promptMessage: '在目前待刪除清單中找不到您指定的項目，請重新確認。',
        );
      }
      working = filtered;
      manuallyFiltered = true;
    }

    if (decision.excludeIds.isNotEmpty) {
      final excludeSet = decision.excludeIds.toSet();
      final filtered = working
          .where((tx) => !excludeSet.contains(tx.id))
          .toList(growable: false);
      if (filtered.isEmpty) {
        return const WorkflowCompleted(
          message: '已將所有待刪除項目排除，未變更任何記帳紀錄。',
        );
      }
      working = filtered;
      manuallyFiltered = true;
    }

    return WorkflowRequiresInput(
      DeleteConfirmationState(
        criteria: currentState.criteria,
        rangeLabel: currentState.rangeLabel,
        allMatchedTransactions: currentState.allMatchedTransactions,
        matchedTransactions: List<AITransactionSummary>.unmodifiable(working),
        selectionMode: nextMode,
        isManuallyFiltered: manuallyFiltered,
      ),
      promptMessage: promptMessage,
    );
  }

  Future<WorkflowStepResult> _validateAndPreview({
    required TransactionQueryCriteria rawCriteria,
    required DeleteSelectionMode selectionMode,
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
          promptMessage: reason,
        );

      case CriteriaValid(:final criteria):
        final rangeLabel = criteriaLabelFormatter.format(
          criteria,
          categories: categories,
        );

        onProgress?.call('正在查詢「$rangeLabel」的記帳項目...');
        final allMatched = await ledgerGateway.queryTransactions(criteria);

        if (allMatched.isEmpty) {
          return WorkflowCompleted(
            message: '在「$rangeLabel」中沒有找到任何符合條件的記帳項目。',
          );
        }

        if (selectionMode == DeleteSelectionMode.duplicatesOnly) {
          final detection = duplicateDetector.detect(allMatched);
          if (!detection.hasDuplicates) {
            return WorkflowCompleted(
              message:
                  '在「$rangeLabel」中檢視了 ${allMatched.length} 筆紀錄，未發現重複項目，未變更任何帳務。',
            );
          }

          return WorkflowRequiresInput(
            DeleteConfirmationState(
              criteria: criteria,
              rangeLabel: rangeLabel,
              allMatchedTransactions: allMatched,
              matchedTransactions: detection.duplicatesToDelete,
              selectionMode: DeleteSelectionMode.duplicatesOnly,
            ),
            promptMessage:
                '在「$rangeLabel」共 ${allMatched.length} 筆紀錄中偵測到 **${detection.duplicateGroupCount} 組重複**，每組保留最早 1 筆正本，以下列出 **${detection.duplicatesToDelete.length} 筆** 多餘副本供您確認。',
          );
        }

        return WorkflowRequiresInput(
          DeleteConfirmationState(
            criteria: criteria,
            rangeLabel: rangeLabel,
            allMatchedTransactions: allMatched,
            matchedTransactions: allMatched,
            selectionMode: DeleteSelectionMode.allMatched,
          ),
        );
    }
  }
}
