import 'package:equity_tracker/features/ai/application/workflows/modify_transactions/modify_transactions_state.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/models/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/models/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/ai/domain/services/criteria_label_formatter.dart';
import 'package:equity_tracker/features/ai/domain/services/criteria_validator.dart';
import 'package:equity_tracker/features/ai/domain/services/modification_plan_validator.dart';
import 'package:equity_tracker/features/ai/domain/services/modification_proposal_engine.dart';
import 'package:equity_tracker/features/ai/domain/services/modification_proposal_sanitizer.dart';
import 'package:equity_tracker/features/ai/domain/workflows/i_ai_workflow.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_descriptor.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_plan_agent/modification_plan_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_plan_agent/modification_plan_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_proposal_agent/modification_proposal_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_proposal_agent/modification_proposal_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_revision_agent/modification_revision_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_revision_agent/modification_revision_models.dart';

/// 帳務精準與批次修改工作流 (ModifyTransactionsWorkflow)
///
/// 採 3-Agent + 3 層純 Dart 確定論護欄 + 雙閉環 (Cycle A 澄清 / Cycle B 預覽修訂)：
/// 1. Agent 1 ([ModificationPlanAgent]) 解析篩選條件與修改規格。
/// 2. 純 Dart [ModificationPlanValidator] 驗證條件與防呆（缺資訊進 Cycle A）。
/// 3. SQLite 精準撈取（含 title/note/merchantName、分類、金額、日期、limit）。
/// 4. [ModificationProposalEngine] 決定 0ms 確定論快路徑或喚起 Agent 2 ([ModificationProposalAgent]) 智慧分類。
/// 5. [ModificationProposalSanitizer] 強制 ID/分類白名單與 Untouched Field Guard。
/// 6. 掛起進入 Cycle B 預覽確認卡片：按鈕 0 LLM 確定論寫庫；打字交由 Agent 3 ([ModificationRevisionAgent]) 微調迴圈。
class ModifyTransactionsWorkflow implements IAIWorkflow {
  static const int maxClarificationAttempts = 4;

  final ILedgerGateway _ledgerGateway;
  final ModificationPlanAgent _planAgent;
  final ModificationProposalAgent _proposalAgent;
  final ModificationRevisionAgent _revisionAgent;
  final ModificationPlanValidator _planValidator;
  final CriteriaValidator _criteriaValidator;
  final CriteriaLabelFormatter _labelFormatter;
  final ModificationProposalEngine _proposalEngine;
  final ModificationProposalSanitizer _proposalSanitizer;
  final DateTime Function() _nowProvider;

  ModifyTransactionsWorkflow({
    required ILedgerGateway ledgerGateway,
    required ModificationPlanAgent planAgent,
    required ModificationProposalAgent proposalAgent,
    required ModificationRevisionAgent revisionAgent,
    ModificationPlanValidator planValidator = const ModificationPlanValidator(),
    CriteriaValidator criteriaValidator = const CriteriaValidator(),
    CriteriaLabelFormatter labelFormatter = const CriteriaLabelFormatter(),
    ModificationProposalEngine proposalEngine =
        const ModificationProposalEngine(),
    ModificationProposalSanitizer proposalSanitizer =
        const ModificationProposalSanitizer(),
    DateTime Function()? nowProvider,
  })  : _ledgerGateway = ledgerGateway,
        _planAgent = planAgent,
        _proposalAgent = proposalAgent,
        _revisionAgent = revisionAgent,
        _planValidator = planValidator,
        _criteriaValidator = criteriaValidator,
        _labelFormatter = labelFormatter,
        _proposalEngine = proposalEngine,
        _proposalSanitizer = proposalSanitizer,
        _nowProvider = nowProvider ?? DateTime.now;

  @override
  WorkflowDescriptor get descriptor => const WorkflowDescriptor(
        intent: AIIntent.modifyTransactions,
        displayName: '修改帳務紀錄',
        description:
            '依照日期、金額、分類、關鍵字（標題或備註）或最新筆數條件，精準或批次修改既有記帳的名稱、金額、備註、類別或日期；並針對信用卡/發票等帳目在指定商品或用途時自動推論最適合的分類。注意：僅用於修改使用者明確指定條件與目標的既有帳務，不適用於批次整理所有發票分類（reclassify_receipts）或透過地圖還原發票營業人店名（normalize_receipt_titles）。',
        examples: [
          '將近期 280 元信用卡類別的記帳紀錄都改成高鐵花費',
          '10/11~11/13 的蘇打餅乾只要是 29 元的都改成 33 元',
          '近兩筆信用卡消費分別是全聯舒跑 25 元以及 50 嵐四季春 45 元',
        ],
      );

  @override
  Future<WorkflowStepResult> start(
    String userInput, {
    void Function(String step)? onProgress,
  }) async {
    return _planAndBuildPreview(
      userInput: userInput,
      originalRequest: userInput,
      clarificationHistory: const [],
      attemptCount: 0,
      onProgress: onProgress,
    );
  }

  @override
  Future<WorkflowStepResult> resume(
    String userInput,
    WorkflowSuspendedState state, {
    void Function(String step)? onProgress,
  }) async {
    if (state is ModificationClarificationState) {
      return _resumeClarification(userInput, state, onProgress: onProgress);
    }
    if (state is ModificationConfirmationState) {
      return _resumeConfirmation(userInput, state, onProgress: onProgress);
    }
    return const WorkflowFailed('不支援的帳務修改掛起狀態。');
  }

  Future<WorkflowStepResult> _resumeClarification(
    String userInput,
    ModificationClarificationState state, {
    void Function(String step)? onProgress,
  }) async {
    final nextHistory = [
      ...state.clarificationHistory,
      'AI 詢問：${state.question}',
      '使用者補充：$userInput',
    ];
    final combinedInput = '${state.originalRequest}\n補充說明：$userInput';

    return _planAndBuildPreview(
      userInput: combinedInput,
      originalRequest: state.originalRequest,
      clarificationHistory: nextHistory,
      attemptCount: state.attemptCount + 1,
      onProgress: onProgress,
    );
  }

  Future<WorkflowStepResult> _resumeConfirmation(
    String userInput,
    ModificationConfirmationState state, {
    void Function(String step)? onProgress,
  }) async {
    final trimmed = userInput.trim();

    // 1. 確定論按鈕路徑：0 LLM 延遲直接依鎖定提案執行寫庫或取消
    if (trimmed == ModificationConfirmationState.cancelActionPayload) {
      return const WorkflowCompleted(
        message: '已取消本次帳務修改，未變更任何紀錄。',
      );
    }

    if (trimmed == ModificationConfirmationState.confirmActionPayload) {
      onProgress?.call(
        '正在原子更新 ${state.lockedProposals.length} 筆帳務紀錄...',
      );
      final updates = state.lockedProposals
          .map((p) => p.update)
          .toList(growable: false);
      await _ledgerGateway.batchUpdateTransactions(updates);

      return WorkflowCompleted(
        message: '已完成 **${state.lockedProposals.length} 筆** 帳務修改。',
        payload: ModifiedTransactionsAttachment(state.lockedProposals),
      );
    }

    // 2. Cycle B 自然語言微調循環：交給 ModificationRevisionAgent 分類意圖
    onProgress?.call('正在理解您的微調指示...');
    final decision = await _revisionAgent.execute(
      ModificationRevisionInput(
        userReply: trimmed,
        currentDate: _nowProvider(),
        currentCriteria: state.criteria,
        currentProposals: state.lockedProposals,
        categories: state.categories,
      ),
    );

    switch (decision) {
      case CancelModificationDecision():
        return const WorkflowCompleted(
          message: '已取消本次帳務修改，未變更任何紀錄。',
        );

      case ConfirmModificationHintDecision():
        return WorkflowRequiresInput(
          state,
          promptMessage: '為避免誤改帳務，請點擊下方「確認修改」按鈕執行變更，或點「取消」放棄。',
        );

      case RevisionClarificationDecision(:final question):
        return WorkflowRequiresInput(
          state,
          promptMessage: question,
        );

      case ReplaceModificationRequestDecision(:final rewrittenPrompt):
        return _planAndBuildPreview(
          userInput: rewrittenPrompt,
          originalRequest: rewrittenPrompt,
          clarificationHistory: const [],
          attemptCount: 0,
          onProgress: onProgress,
        );

      case ReviseScopeDecision(:final patch):
        final mergedCriteria = state.criteria.applyPatch(patch);
        final validCatIds = state.categories.map((c) => c.id).toSet();
        final validated = _criteriaValidator.validate(
          mergedCriteria,
          validCategoryIds: validCatIds,
        );
        if (validated is CriteriaInvalid) {
          return WorkflowRequiresInput(
            state,
            promptMessage: validated.reason,
          );
        }
        return _queryAndBuildConfirmation(
          originalRequest: state.originalRequest,
          criteria: (validated as CriteriaValid).criteria,
          editSpec: state.editSpec,
          categories: state.categories,
          clarificationHistory: const [],
          attemptCount: 0,
          onProgress: onProgress,
        );

      case AdjustProposalsDecision(
          :final excludeIds,
          :final overrides,
          :final swapPair,
        ):
        final categoryIdToName = {
          for (final c in state.categories) c.id: c.name,
        };
        var nextProposals = state.lockedProposals;

        if (excludeIds.isNotEmpty) {
          nextProposals = _proposalSanitizer.excludeByIds(
            nextProposals,
            excludeIds.toSet(),
          );
        }
        if (swapPair != null) {
          nextProposals = _proposalSanitizer.swapProposals(
            current: nextProposals,
            firstTxId: swapPair.$1,
            secondTxId: swapPair.$2,
            validCategoryIdToName: categoryIdToName,
          );
        }
        if (overrides.isNotEmpty) {
          nextProposals = _proposalSanitizer.applyOverrides(
            current: nextProposals,
            overrides: overrides,
            validCategoryIdToName: categoryIdToName,
          );
        }

        if (nextProposals.isEmpty) {
          return const WorkflowCompleted(
            message: '已排除或復原所有變更項目，未執行任何修改。',
          );
        }

        return WorkflowRequiresInput(
          ModificationConfirmationState(
            originalRequest: state.originalRequest,
            criteria: state.criteria,
            editSpec: state.editSpec,
            scopeLabel: state.scopeLabel,
            lockedProposals: nextProposals,
            categories: state.categories,
          ),
          promptMessage: '已更新預覽內容（共 **${nextProposals.length} 筆**），請確認是否執行修改。',
        );
    }
  }

  Future<WorkflowStepResult> _planAndBuildPreview({
    required String userInput,
    required String originalRequest,
    required List<String> clarificationHistory,
    required int attemptCount,
    void Function(String step)? onProgress,
  }) async {
    onProgress?.call('正在解析您的修改條件與目標...');
    final categories = await _ledgerGateway.getActiveCategories();
    final validCategoryIds = categories.map((c) => c.id).toSet();

    final rawPlan = await _planAgent.execute(
      ModificationPlanInput(
        userInput: userInput,
        currentDate: _nowProvider(),
        categories: categories,
        clarificationHistory: clarificationHistory,
      ),
    );

    final validation = _planValidator.validate(
      rawPlan,
      validCategoryIds: validCategoryIds,
    );
    if (validation is ModificationPlanInvalid) {
      return _enterClarificationOrAbort(
        originalRequest: originalRequest,
        clarificationHistory: clarificationHistory,
        question: validation.reason,
        attemptCount: attemptCount,
      );
    }

    final validPlan = validation as ModificationPlanValid;
    return _queryAndBuildConfirmation(
      originalRequest: originalRequest,
      criteria: validPlan.criteria,
      editSpec: validPlan.editSpec,
      categories: categories,
      clarificationHistory: clarificationHistory,
      attemptCount: attemptCount,
      onProgress: onProgress,
    );
  }

  Future<WorkflowStepResult> _queryAndBuildConfirmation({
    required String originalRequest,
    required TransactionQueryCriteria criteria,
    required ModificationEditSpec editSpec,
    required List<AICategoryRef> categories,
    required List<String> clarificationHistory,
    required int attemptCount,
    void Function(String step)? onProgress,
  }) async {
    final scopeLabel = _labelFormatter.format(
      criteria,
      categories: categories,
    );

    onProgress?.call('正在查詢符合「$scopeLabel」的帳務紀錄...');
    final matched = await _ledgerGateway.queryTransactions(criteria);

    if (matched.isEmpty) {
      return WorkflowCompleted(
        message: '在「$scopeLabel」條件下找不到符合的帳務紀錄，建議放寬時間、金額或關鍵字條件後再試。',
      );
    }

    // 查後筆數校驗：逐筆對應模式必須與命中筆數一致，絕不盲猜錯位寫入
    if (editSpec is OrderedModificationSpec &&
        matched.length != editSpec.items.length) {
      return _enterClarificationOrAbort(
        originalRequest: originalRequest,
        clarificationHistory: clarificationHistory,
        question:
            '在「$scopeLabel」條件下找到 ${matched.length} 筆紀錄，但您提供了 ${editSpec.items.length} 筆逐筆修改內容，請確認要調整篩選條件或說明對應方式。',
        attemptCount: attemptCount,
      );
    }

    final categoryIdToName = {for (final c in categories) c.id: c.name};
    final allowedFieldsByTxId = _proposalEngine.buildAllowedFieldsMap(
      matched: matched,
      editSpec: editSpec,
      categoryIdToName: categoryIdToName,
    );

    final List<RawProposalPatch> rawPatches;
    if (_proposalEngine.shouldUseProposalAgent(
      matched: matched,
      editSpec: editSpec,
      categoryIdToName: categoryIdToName,
    )) {
      onProgress?.call('正在規劃逐筆修改內容與最適合的分類...');
      final proposalResult = await _proposalAgent.execute(
        ModificationProposalInput(
          originalRequest: originalRequest,
          editSpec: editSpec,
          matchedTransactions: matched,
          categories: categories,
          allowedFieldsByTxId: allowedFieldsByTxId,
        ),
      );

      switch (proposalResult) {
        case ModificationProposalNeedsClarification(:final question):
          return _enterClarificationOrAbort(
            originalRequest: originalRequest,
            clarificationHistory: clarificationHistory,
            question: question,
            attemptCount: attemptCount,
          );
        case ModificationProposalReady(:final patches):
          rawPatches = patches;
      }
    } else {
      // 0ms 確定論快路徑：無需額外 LLM 往返
      rawPatches = _proposalEngine.buildDeterministicRawPatches(
        matched: matched,
        editSpec: editSpec,
      );
    }

    final matchedById = <int, AITransactionSummary>{
      for (final tx in matched) tx.id: tx,
    };
    final proposals = _proposalSanitizer.sanitize(
      rawPatches: rawPatches,
      matchedById: matchedById,
      allowedFieldsByTxId: allowedFieldsByTxId,
      validCategoryIdToName: categoryIdToName,
    );

    if (proposals.isEmpty) {
      return WorkflowCompleted(
        message: '符合「$scopeLabel」的 ${matched.length} 筆紀錄皆已符合目標內容，無需修改。',
      );
    }

    return WorkflowRequiresInput(
      ModificationConfirmationState(
        originalRequest: originalRequest,
        criteria: criteria,
        editSpec: editSpec,
        scopeLabel: scopeLabel,
        lockedProposals: proposals,
        categories: categories,
      ),
      promptMessage: '已為您整理 **${proposals.length} 筆** 修改預覽，確認無誤後請點擊下方按鈕執行。',
    );
  }

  WorkflowStepResult _enterClarificationOrAbort({
    required String originalRequest,
    required List<String> clarificationHistory,
    required String question,
    required int attemptCount,
  }) {
    if (attemptCount >= maxClarificationAttempts) {
      return const WorkflowCompleted(
        message: '多次澄清後仍無法確認完整的修改條件，已結束本次流程，請重新描述明確需求後再試。',
      );
    }

    return WorkflowRequiresInput(
      ModificationClarificationState(
        originalRequest: originalRequest,
        clarificationHistory: clarificationHistory,
        question: question,
        attemptCount: attemptCount,
      ),
      promptMessage: question,
    );
  }
}
