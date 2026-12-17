import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/logging/providers/logging_providers.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/core/providers/shared_prefs_provider.dart';
import 'package:equity_tracker/features/ai/application/orchestrator/ai_orchestrator.dart';
import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/bookkeeping_workflow.dart';
import 'package:equity_tracker/features/ai/application/workflows/delete_transactions/delete_transactions_workflow.dart';
import 'package:equity_tracker/features/ai/application/workflows/ledger_query/ledger_query_workflow.dart';
import 'package:equity_tracker/features/ai/application/workflows/modify_transactions/modify_transactions_workflow.dart';
import 'package:equity_tracker/features/ai/application/workflows/receipt_reclassify/receipt_reclassify_workflow.dart';
import 'package:equity_tracker/features/ai/application/workflows/receipt_title_normalize/receipt_title_normalize_workflow.dart';
import 'package:equity_tracker/features/ai/domain/entities/receipt_title_normalize_scope.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ai_chat_history_repository.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_prompt_bookmark_repository.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/batch_categorization_agent/batch_categorization_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/batch_merchant_name_agent/batch_merchant_name_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/correction_agent/correction_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/extraction_agent/extraction_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/intent_router_agent/intent_router_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_answer_agent/ledger_answer_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_disambiguation_agent/ledger_disambiguation_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/ledger_query_planner_agent/ledger_query_planner_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_plan_agent/modification_plan_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_proposal_agent/modification_proposal_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_revision_agent/modification_revision_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_extraction_agent/range_extraction_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/range_revision_agent/range_revision_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/store_lookup_agent/store_lookup_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/validation_agent/validation_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/gateways/ledger_gateway_impl.dart';
import 'package:equity_tracker/features/ai/infrastructure/map/google_map_search_service.dart';
import 'package:equity_tracker/features/ai/infrastructure/map/i_map_search_service.dart';
import 'package:equity_tracker/features/ai/infrastructure/persistence/file_ai_chat_history_repository.dart';
import 'package:equity_tracker/features/ai/infrastructure/persistence/prefs_prompt_bookmark_repository.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/provider_factory.dart';
import 'package:equity_tracker/features/ai/presentation/controllers/ai_config_controller.dart';
import 'package:equity_tracker/features/notion_sync/controllers/notion_config_controller.dart';
import 'package:equity_tracker/features/notion_sync/services/notion_sync_service.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

/// AI 模組單一依賴注入組裝中心 (Composition Root)
///
/// 集中管理所有 Infrastructure、Agents、Workflows 與 Orchestrator 的 Riverpod Wiring，
/// 讓 Domain、Application 與 Infrastructure 層保持 100% 純淨無 Riverpod 依賴。

// --- Core Infrastructure Providers ---

final aiProviderProvider = Provider<AIProvider>((ref) {
  final config = ref.watch(aiConfigControllerProvider);
  return ProviderFactory.createProvider(config);
});

final mapSearchServiceProvider = Provider<IMapSearchService>((ref) {
  final config = ref.watch(aiConfigControllerProvider);
  return GoogleMapSearchService(
    apiKey: config.googleMapApiKey,
    callRecorder: ref.watch(apiCallRecorderProvider),
  );
});

final ledgerGatewayProvider = Provider<ILedgerGateway>((ref) {
  return LedgerGatewayImpl(
    categoryRepo: ref.watch(categoryRepositoryProvider),
    transactionRepo: ref.watch(transactionRepositoryProvider),
    isNotionSyncEnabled: () =>
        ref.read(notionConfigControllerProvider).isEnabled,
    scheduleNotionPush: () {
      ref.read(notionSyncServiceProvider).schedulePush();
    },
    onTransactionsChanged: () {
      ref.invalidate(transactionListProvider);
    },
    defaultCurrencyCode: () => ref.read(selectedCurrencyProvider),
  );
});

final aiChatHistoryRepositoryProvider =
    Provider<IAiChatHistoryRepository>((ref) {
  return FileAiChatHistoryRepository();
});

final promptBookmarkRepositoryProvider =
    Provider<IPromptBookmarkRepository>((ref) {
  return PrefsPromptBookmarkRepository(ref.watch(sharedPreferencesProvider));
});

// --- Agent Providers ---

final intentRouterAgentProvider = Provider<IntentRouterAgent>((ref) {
  return IntentRouterAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final extractionAgentProvider = Provider<ExtractionAgent>((ref) {
  return ExtractionAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final storeLookupAgentProvider = Provider<StoreLookupAgent>((ref) {
  return StoreLookupAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final validationAgentProvider = Provider<ValidationAgent>((ref) {
  return ValidationAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final correctionAgentProvider = Provider<CorrectionAgent>((ref) {
  return CorrectionAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final batchCategorizationAgentProvider =
    Provider<BatchCategorizationAgent>((ref) {
  return BatchCategorizationAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final batchMerchantNameAgentProvider =
    Provider<BatchMerchantNameAgent>((ref) {
  return BatchMerchantNameAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final rangeExtractionAgentProvider = Provider<RangeExtractionAgent>((ref) {
  return RangeExtractionAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final rangeRevisionAgentProvider = Provider<RangeRevisionAgent>((ref) {
  return RangeRevisionAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final ledgerQueryPlannerAgentProvider =
    Provider<LedgerQueryPlannerAgent>((ref) {
  return LedgerQueryPlannerAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final ledgerDisambiguationAgentProvider =
    Provider<LedgerDisambiguationAgent>((ref) {
  return LedgerDisambiguationAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final ledgerAnswerAgentProvider = Provider<LedgerAnswerAgent>((ref) {
  return LedgerAnswerAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final modificationPlanAgentProvider = Provider<ModificationPlanAgent>((ref) {
  return ModificationPlanAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final modificationProposalAgentProvider =
    Provider<ModificationProposalAgent>((ref) {
  return ModificationProposalAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

final modificationRevisionAgentProvider =
    Provider<ModificationRevisionAgent>((ref) {
  return ModificationRevisionAgent(
    ref.watch(aiProviderProvider),
    ref.watch(apiLogManagerProvider.notifier),
  );
});

// --- Workflow Providers ---

final bookkeepingWorkflowProvider = Provider<BookkeepingWorkflow>((ref) {
  return BookkeepingWorkflow(
    ledgerGateway: ref.watch(ledgerGatewayProvider),
    extractionAgent: ref.watch(extractionAgentProvider),
    storeLookupAgent: ref.watch(storeLookupAgentProvider),
    mapSearchService: ref.watch(mapSearchServiceProvider),
    validationAgent: ref.watch(validationAgentProvider),
    correctionAgent: ref.watch(correctionAgentProvider),
    isGoogleMapEnabled:
        ref.watch(aiConfigControllerProvider).isGoogleMapEnabled,
  );
});

final receiptReclassifyWorkflowProvider =
    Provider<ReceiptReclassifyWorkflow>((ref) {
  return ReceiptReclassifyWorkflow(
    ledgerGateway: ref.watch(ledgerGatewayProvider),
    categorizationAgent: ref.watch(batchCategorizationAgentProvider),
  );
});

final receiptTitleNormalizeWorkflowProvider =
    Provider<ReceiptTitleNormalizeWorkflow>((ref) {
  return ReceiptTitleNormalizeWorkflow(
    ledgerGateway: ref.watch(ledgerGatewayProvider),
    merchantNameAgent: ref.watch(batchMerchantNameAgentProvider),
    mapSearchService: ref.watch(mapSearchServiceProvider),
    isGoogleMapEnabled:
        ref.watch(aiConfigControllerProvider).isGoogleMapEnabled,
    scope: ReceiptTitleNormalizeScope.taiwanInvoice,
  );
});

final deleteTransactionsWorkflowProvider =
    Provider<DeleteTransactionsWorkflow>((ref) {
  return DeleteTransactionsWorkflow(
    ledgerGateway: ref.watch(ledgerGatewayProvider),
    rangeExtractionAgent: ref.watch(rangeExtractionAgentProvider),
    rangeRevisionAgent: ref.watch(rangeRevisionAgentProvider),
  );
});

final ledgerQueryWorkflowProvider = Provider<LedgerQueryWorkflow>((ref) {
  return LedgerQueryWorkflow(
    ledgerGateway: ref.watch(ledgerGatewayProvider),
    plannerAgent: ref.watch(ledgerQueryPlannerAgentProvider),
    disambiguationAgent: ref.watch(ledgerDisambiguationAgentProvider),
    answerAgent: ref.watch(ledgerAnswerAgentProvider),
  );
});

final modifyTransactionsWorkflowProvider =
    Provider<ModifyTransactionsWorkflow>((ref) {
  return ModifyTransactionsWorkflow(
    ledgerGateway: ref.watch(ledgerGatewayProvider),
    planAgent: ref.watch(modificationPlanAgentProvider),
    proposalAgent: ref.watch(modificationProposalAgentProvider),
    revisionAgent: ref.watch(modificationRevisionAgentProvider),
  );
});

// --- Orchestrator Provider ---

final aiOrchestratorProvider = Provider<AIOrchestrator>((ref) {
  return AIOrchestrator(
    intentRouter: ref.watch(intentRouterAgentProvider),
    workflows: [
      ref.watch(bookkeepingWorkflowProvider),
      ref.watch(receiptReclassifyWorkflowProvider),
      ref.watch(receiptTitleNormalizeWorkflowProvider),
      ref.watch(deleteTransactionsWorkflowProvider),
      ref.watch(ledgerQueryWorkflowProvider),
      ref.watch(modifyTransactionsWorkflowProvider),
    ],
  );
});
