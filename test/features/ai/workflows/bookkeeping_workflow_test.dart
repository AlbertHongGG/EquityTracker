import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/bookkeeping_state.dart';
import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/bookkeeping_workflow.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_update.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/correction_agent/correction_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/extraction_agent/extraction_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/store_lookup_agent/store_lookup_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/validation_agent/validation_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/map/i_map_search_service.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class _FakeAIProvider implements AIProvider {
  @override
  String get name => 'fake';

  @override
  String get model => 'fake-model';

  @override
  Future<GenerateResponse> generate(GenerateRequest request) async =>
      GenerateResponse(text: '{}');

  @override
  Stream<GenerateResponse> generateStream(GenerateRequest request) async* {
    yield GenerateResponse(text: '{}');
  }
}

class _FakeExtractionAgent extends ExtractionAgent {
  List<AITransactionDraft> nextDrafts = [];

  _FakeExtractionAgent() : super(_FakeAIProvider());

  @override
  Future<List<AITransactionDraft>> execute(
    ExtractionInput input, {
    void Function(String)? onChunk,
  }) async =>
      nextDrafts;
}

class _FakeStoreLookupAgent extends StoreLookupAgent {
  StoreLookupResult nextResult = StoreLookupResult(isCertain: true, storeName: '星巴克');
  int callCount = 0;

  _FakeStoreLookupAgent() : super(_FakeAIProvider());

  @override
  Future<StoreLookupResult> execute(
    StoreLookupInput input, {
    void Function(String)? onChunk,
  }) async {
    callCount++;
    return nextResult;
  }
}

class _FakeMapSearchService implements IMapSearchService {
  List<StoreSearchResult> nextResults = [];
  int callCount = 0;

  @override
  Future<List<StoreSearchResult>> search(String query) async {
    callCount++;
    return nextResults;
  }
}

class _FakeValidationAgent extends ValidationAgent {
  ValidationResult nextResult = ValidationResult(isValid: true);
  int callCount = 0;

  _FakeValidationAgent() : super(_FakeAIProvider());

  @override
  Future<ValidationResult> execute(
    ValidationInput input, {
    void Function(String)? onChunk,
  }) async {
    callCount++;
    return nextResult;
  }
}

class _FakeCorrectionAgent extends CorrectionAgent {
  CorrectionResult? nextResult;
  int callCount = 0;

  _FakeCorrectionAgent() : super(_FakeAIProvider());

  @override
  Future<CorrectionResult> execute(
    CorrectionInput input, {
    void Function(String)? onChunk,
  }) async {
    callCount++;
    return nextResult ?? CorrectionResult(record: input.record);
  }
}

class _FakeLedgerGateway implements ILedgerGateway {
  List<AICategoryRef> categories = const [
    AICategoryRef(id: 'cat_food', name: '餐飲', isExpense: true),
    AICategoryRef(id: 'cat_other_exp', name: '其他', isExpense: true),
    AICategoryRef(id: 'cat_salary', name: '薪資', isExpense: false),
    AICategoryRef(id: 'cat_other_inc', name: '其他', isExpense: false),
  ];
  List<AITransactionDraft> lastCreatedDrafts = [];

  @override
  Future<List<AICategoryRef>> getActiveCategories({bool? isExpense}) async {
    if (isExpense == null) return categories;
    return categories.where((c) => c.isExpense == isExpense).toList();
  }

  @override
  Future<AICategoryRef?> findCategoryByName(String name, {bool? isExpense}) async => null;

  @override
  Future<List<AITransactionSummary>> queryTransactions(TransactionQueryCriteria criteria) async => const [];

  @override
  Future<List<AITransactionSummary>> queryTransactionsForAnalysis(
    LedgerQueryPlan plan, {
    int limit = 2000,
  }) async =>
      const [];

  @override
  Future<List<AITransactionViewItem>> createTransactions(List<AITransactionDraft> drafts) async {
    lastCreatedDrafts = List<AITransactionDraft>.from(drafts);
    return drafts
        .asMap()
        .entries
        .map((e) => AITransactionViewItem(
              id: 100 + e.key,
              title: e.value.store ?? e.value.item ?? '',
              note: e.value.item,
              money: Money(
                minorUnits: (e.value.price ?? 0).toInt(),
                currencyCode: e.value.currency ?? 'TWD',
              ),
              categoryId: e.value.categoryId ?? 'other',
              date: DateTime(2026, 11, 28),
              type: e.value.isExpense
                  ? TransactionType.expense
                  : TransactionType.income,
            ))
        .toList();
  }

  @override
  Future<void> batchUpdateCategories(Map<int, String> txIdToNewCategoryId) async {}

  @override
  Future<void> batchUpdateTransactions(List<AITransactionUpdate> updates) async {}

  @override
  Future<void> batchUpdateTitles(Map<int, String> txIdToNewTitle) async {}

  @override
  Future<void> batchDeleteTransactions(List<int> transactionIds) async {}
}

void main() {
  group('BookkeepingWorkflow Tests', () {
    late _FakeLedgerGateway gateway;
    late _FakeExtractionAgent extractionAgent;
    late _FakeStoreLookupAgent storeLookupAgent;
    late _FakeMapSearchService mapSearchService;
    late _FakeValidationAgent validationAgent;
    late _FakeCorrectionAgent correctionAgent;
    late BookkeepingWorkflow workflow;

    setUp(() {
      gateway = _FakeLedgerGateway();
      extractionAgent = _FakeExtractionAgent();
      storeLookupAgent = _FakeStoreLookupAgent();
      mapSearchService = _FakeMapSearchService();
      validationAgent = _FakeValidationAgent();
      correctionAgent = _FakeCorrectionAgent();

      workflow = BookkeepingWorkflow(
        ledgerGateway: gateway,
        extractionAgent: extractionAgent,
        storeLookupAgent: storeLookupAgent,
        mapSearchService: mapSearchService,
        validationAgent: validationAgent,
        correctionAgent: correctionAgent,
        isGoogleMapEnabled: true,
        nowProvider: () => DateTime(2026, 11, 28),
      );
    });

    test('支援收入記帳並正確保留 isExpense: false 與收入分類', () async {
      extractionAgent.nextDrafts = const [
        AITransactionDraft(
          item: '11月薪資',
          price: 50000,
          categoryId: 'cat_salary',
          isExpense: false,
        ),
      ];

      final result = await workflow.start('今天發薪水 50000 元');

      expect(result, isA<WorkflowCompleted>());
      expect(gateway.lastCreatedDrafts.length, 1);
      expect(gateway.lastCreatedDrafts.first.isExpense, isFalse);
      expect(gateway.lastCreatedDrafts.first.categoryId, 'cat_salary');

      final attachment =
          (result as WorkflowCompleted).payload as CreatedTransactionsAttachment;
      expect(attachment.items.first.id, 100);
      expect(attachment.items.first.isExpense, isFalse);
    });

    test('店家選擇後直接鎖定店名，絕不重複呼叫地圖與 StoreLookupAgent，且不原地污染舊快照', () async {
      extractionAgent.nextDrafts = const [
        AITransactionDraft(
          item: '美式咖啡',
          price: 110,
          store: '星巴克',
          categoryId: 'cat_food',
        ),
      ];
      storeLookupAgent.nextResult = StoreLookupResult(
        isCertain: false,
        options: ['星巴克 台南民生門市', '星巴克 成功門市'],
      );

      final firstResult = await workflow.start('在星巴克買美式咖啡 110 元');
      expect(firstResult, isA<WorkflowRequiresInput>());
      expect(storeLookupAgent.callCount, 1);
      expect(mapSearchService.callCount, 1);

      final suspended = (firstResult as WorkflowRequiresInput).suspendedState
          as StoreSelectionSuspendedState;
      final originalSnapshotStore = suspended.records.first.data.store;

      final secondResult = await workflow.resume('星巴克 台南民生門市', suspended);

      // 驗證不重複呼叫地圖與 StoreLookupAgent
      expect(storeLookupAgent.callCount, 1);
      expect(mapSearchService.callCount, 1);
      // 驗證舊快照未被原地污染
      expect(suspended.records.first.data.store, originalSnapshotStore);
      expect(secondResult, isA<WorkflowCompleted>());
      expect(gateway.lastCreatedDrafts.first.store, '星巴克 台南民生門市');
    });

    test('補問修正後若 CorrectionAgent 回傳幻覺分類 ID，自動安全降級至合法分類', () async {
      extractionAgent.nextDrafts = const [
        AITransactionDraft(
          item: '拉麵',
          price: null,
          categoryId: 'cat_food',
        ),
      ];
      validationAgent.nextResult = ValidationResult(
        isValid: false,
        question: '請問拉麵的金額是多少？',
      );

      final firstResult = await workflow.start('吃了拉麵');
      expect(firstResult, isA<WorkflowRequiresInput>());
      final suspended = (firstResult as WorkflowRequiresInput).suspendedState
          as CorrectionSuspendedState;

      correctionAgent.nextResult = CorrectionResult(
        record: const AITransactionDraft(
          item: '拉麵',
          price: 260,
          categoryId: 'hallucinated_category_id',
        ),
      );
      validationAgent.nextResult = ValidationResult(isValid: true);

      final secondResult = await workflow.resume('260 元', suspended);

      expect(secondResult, isA<WorkflowCompleted>());
      expect(gateway.lastCreatedDrafts.first.price, 260);
      expect(gateway.lastCreatedDrafts.first.categoryId, 'cat_other_exp');
    });
  });
}
