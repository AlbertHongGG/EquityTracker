import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/category/data/category_repository.dart';
import 'package:equity_tracker/features/transaction/data/merchant_info.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/infrastructure/gateways/ledger_gateway_impl.dart';

class FakeCategoryRepository extends CategoryRepository {
  List<CategoryModel> categories = [];

  @override
  Future<List<CategoryModel>> getCategories() async => categories;
}

class FakeTransactionRepository extends TransactionRepository {
  List<TransactionModel> transactions = [];
  List<TransactionModel> lastBatchInserted = [];
  bool? lastBatchInsertNotionEnabled;
  int batchInsertCallCount = 0;
  int _nextId = 1000;

  Map<int, String> lastBatchUpdates = {};
  bool? lastMarkPendingSync;
  Map<int, String> lastBatchTitleUpdates = {};
  bool? lastTitleMarkPendingSync;
  List<int>? lastBatchDeletedIds;
  bool? lastDeleteNotionEnabled;
  bool queryTransactionsCalled = false;

  @override
  Future<List<TransactionModel>> queryTransactions({
    DateTime? startDate,
    DateTime? endDate,
    List<String> categoryIds = const [],
    String? currencyCode,
    int? minAmountMinor,
    int? maxAmountMinor,
    String? keyword,
    TransactionType? type,
    bool excludeExchange = false,
    int? limit,
  }) async {
    queryTransactionsCalled = true;
    final filtered = transactions.where((t) {
      if (startDate != null && t.date.isBefore(startDate)) return false;
      if (endDate != null && t.date.isAfter(endDate)) return false;
      if (categoryIds.isNotEmpty && !categoryIds.contains(t.categoryId)) {
        return false;
      }
      if (currencyCode != null && !t.involvesCurrency(currencyCode)) {
        return false;
      }
      if (minAmountMinor != null && t.money.minorUnits < minAmountMinor) {
        return false;
      }
      if (maxAmountMinor != null && t.money.minorUnits > maxAmountMinor) {
        return false;
      }
      if (keyword != null && keyword.isNotEmpty) {
        final matchTitle = (t.title ?? '').contains(keyword);
        final matchNote = (t.note ?? '').contains(keyword);
        final matchMerchant = (t.merchantInfo.name ?? '').contains(keyword);
        if (!matchTitle && !matchNote && !matchMerchant) return false;
      }
      if (type != null && t.type != type) return false;
      if (type == null && excludeExchange && t.type == TransactionType.exchange) {
        return false;
      }
      return true;
    });
    return limit != null ? filtered.take(limit).toList() : filtered.toList();
  }

  @override
  Future<List<TransactionModel>> batchInsertTransactions(
    List<TransactionModel> toInsert, {
    required bool isNotionSyncEnabled,
  }) async {
    batchInsertCallCount++;
    lastBatchInsertNotionEnabled = isNotionSyncEnabled;
    final status =
        isNotionSyncEnabled ? SyncStatus.pendingCreate : SyncStatus.synced;
    final inserted = toInsert
        .map((tx) => tx.copyWith(id: _nextId++, syncStatus: status))
        .toList();
    lastBatchInserted = inserted;
    transactions.addAll(inserted);
    return inserted;
  }

  @override
  Future<void> batchUpdateTransactionsCategory(
    Map<int, String> txIdToNewCategoryId, {
    bool markPendingSync = false,
  }) async {
    lastBatchUpdates = txIdToNewCategoryId;
    lastMarkPendingSync = markPendingSync;
  }

  @override
  Future<void> batchUpdateTransactionsTitle(
    Map<int, String> txIdToNewTitle, {
    required bool markPendingSync,
  }) async {
    lastBatchTitleUpdates = Map<int, String>.from(txIdToNewTitle);
    lastTitleMarkPendingSync = markPendingSync;
  }

  @override
  Future<void> batchDeleteTransactions(
    List<int> ids, {
    required bool isNotionSyncEnabled,
  }) async {
    lastBatchDeletedIds = List<int>.from(ids);
    lastDeleteNotionEnabled = isNotionSyncEnabled;
  }
}

void main() {
  late FakeCategoryRepository fakeCategoryRepo;
  late FakeTransactionRepository fakeTxRepo;
  late bool notionSyncEnabled;
  late int notionPushCount;
  late int transactionsChangedCount;
  late LedgerGatewayImpl gateway;

  setUp(() {
    fakeCategoryRepo = FakeCategoryRepository();
    fakeTxRepo = FakeTransactionRepository();
    notionSyncEnabled = false;
    notionPushCount = 0;
    transactionsChangedCount = 0;

    gateway = LedgerGatewayImpl(
      categoryRepo: fakeCategoryRepo,
      transactionRepo: fakeTxRepo,
      isNotionSyncEnabled: () => notionSyncEnabled,
      scheduleNotionPush: () {
        notionPushCount++;
      },
      onTransactionsChanged: () {
        transactionsChangedCount++;
      },
    );
  });

  group('LedgerGatewayImpl 領域適配器測試', () {
    test('getActiveCategories 能正確過濾啟用中分類並支援收支篩選', () async {
      fakeCategoryRepo.categories = [
        CategoryModel(id: 'c1', name: '餐飲', iconCodePoint: 1, colorValue: 1, type: TransactionType.expense, isEnabled: true),
        CategoryModel(id: 'c2', name: '交通', iconCodePoint: 2, colorValue: 2, type: TransactionType.expense, isEnabled: false),
        CategoryModel(id: 'c3', name: '薪資', iconCodePoint: 3, colorValue: 3, type: TransactionType.income, isEnabled: true),
      ];

      final allActive = await gateway.getActiveCategories();
      expect(allActive.length, 2);
      expect(allActive.map((c) => c.name), containsAll(['餐飲', '薪資']));

      final expenseOnly = await gateway.getActiveCategories(isExpense: true);
      expect(expenseOnly.length, 1);
      expect(expenseOnly.first.name, '餐飲');

      final incomeOnly = await gateway.getActiveCategories(isExpense: false);
      expect(incomeOnly.length, 1);
      expect(incomeOnly.first.name, '薪資');
    });

    test('findCategoryByName 能不分大小寫比對分類名稱', () async {
      fakeCategoryRepo.categories = [
        CategoryModel(id: 'c1', name: 'Food', iconCodePoint: 1, colorValue: 1, type: TransactionType.expense, isEnabled: true),
      ];

      final found = await gateway.findCategoryByName('food');
      expect(found, isNotNull);
      expect(found!.id, 'c1');

      final notFound = await gateway.findCategoryByName('Unknown');
      expect(notFound, isNull);
    });

    test('queryTransactions 能透傳分類與 currencyCode 篩選並精準隔離台幣與外幣', () async {
      final now = DateTime.now();
      fakeTxRepo.transactions = [
        TransactionModel.expense(id: 101, title: '7-11', money: Money(minorUnits: 85, currencyCode: 'TWD'), categoryId: 'cat_receipt', date: now, createdAt: now),
        TransactionModel.expense(id: 102, title: '全家', money: Money(minorUnits: 45, currencyCode: 'TWD'), categoryId: 'cat_receipt', date: now, createdAt: now),
        TransactionModel.expense(id: 103, title: 'Lawson', money: Money(minorUnits: 500, currencyCode: 'JPY'), categoryId: 'cat_receipt', date: now, createdAt: now),
        TransactionModel.expense(id: 104, title: '其他', money: Money(minorUnits: 100, currencyCode: 'TWD'), categoryId: 'other', date: now, createdAt: now),
      ];

      final summaries = await gateway.queryTransactions(
        const TransactionQueryCriteria(
          categoryIds: ['cat_receipt'],
          currencyCode: 'TWD',
          isExpense: true,
        ),
      );
      expect(summaries.length, 2);
      expect(summaries.map((s) => s.id), [101, 102]);
    });

    test('createTransactions 多筆批次寫入僅觸發單次原子寫入、單次 Notion 排程與單次 UI 刷新', () async {
      notionSyncEnabled = true;
      final drafts = [
        const AITransactionDraft(item: '拿鐵咖啡', price: 65, store: '星巴克', categoryId: 'cat_food', isExpense: true),
        const AITransactionDraft(item: '薪資', price: 50000, categoryId: 'cat_salary', isExpense: false),
        const AITransactionDraft(item: '停車費', price: 40, categoryId: 'cat_traffic', isExpense: true),
      ];

      final viewItems = await gateway.createTransactions(drafts);
      expect(viewItems.length, 3);
      expect(viewItems[0].id, 1000);
      expect(viewItems[0].title, '星巴克');
      expect(viewItems[0].note, '拿鐵咖啡');
      expect(viewItems[0].money, Money(minorUnits: 65, currencyCode: 'TWD'));
      expect(viewItems[0].categoryId, 'cat_food');
      expect(viewItems[0].isExpense, isTrue);

      expect(viewItems[1].id, 1001);
      expect(viewItems[1].title, '薪資');
      expect(viewItems[1].isExpense, isFalse);

      expect(fakeTxRepo.batchInsertCallCount, 1);
      expect(fakeTxRepo.lastBatchInsertNotionEnabled, isTrue);
      expect(fakeTxRepo.lastBatchInserted.length, 3);
      expect(notionPushCount, 1);
      expect(transactionsChangedCount, 1);
    });

    test('batchUpdateCategories 在開啟 Notion 同步時正確通知背景推送並發出變更事件', () async {
      notionSyncEnabled = true;

      await gateway.batchUpdateCategories({101: 'food', 102: 'traffic'});

      expect(fakeTxRepo.lastBatchUpdates, {101: 'food', 102: 'traffic'});
      expect(fakeTxRepo.lastMarkPendingSync, isTrue);
      expect(notionPushCount, 1);
      expect(transactionsChangedCount, 1);
    });

    test('batchUpdateCategories 在未開啟 Notion 時不呼叫 Notion 推送', () async {
      notionSyncEnabled = false;

      await gateway.batchUpdateCategories({201: 'drinks'});

      expect(fakeTxRepo.lastBatchUpdates, {201: 'drinks'});
      expect(fakeTxRepo.lastMarkPendingSync, isFalse);
      expect(notionPushCount, 0);
      expect(transactionsChangedCount, 1);
    });

    test('queryTransactions 空條件或僅有 isExpense 時防呆回傳空清單且不呼叫 Repository', () async {
      final emptyResult = await gateway.queryTransactions(
        const TransactionQueryCriteria(),
      );
      expect(emptyResult, isEmpty);
      expect(fakeTxRepo.queryTransactionsCalled, isFalse);

      final expenseOnlyResult = await gateway.queryTransactions(
        const TransactionQueryCriteria(isExpense: true),
      );
      expect(expenseOnlyResult, isEmpty);
      expect(fakeTxRepo.queryTransactionsCalled, isFalse);
    });

    test('queryTransactions 能依條件篩選並轉換為 AITransactionSummary', () async {
      final day1 = DateTime(2026, 11, 25, 12, 0);
      final day2 = DateTime(2026, 11, 27, 12, 0);
      fakeTxRepo.transactions = [
        TransactionModel.expense(id: 1, title: '星巴克', money: Money(minorUnits: 150, currencyCode: 'TWD'), categoryId: 'food', date: day1, createdAt: day1),
        TransactionModel.expense(id: 2, title: '捷運', money: Money(minorUnits: 30, currencyCode: 'TWD'), categoryId: 'traffic', date: day2, createdAt: day2),
      ];

      final result = await gateway.queryTransactions(
        TransactionQueryCriteria(
          startDate: DateTime(2026, 11, 24),
          endDate: DateTime(2026, 11, 26),
          categoryIds: const ['food'],
        ),
      );

      expect(fakeTxRepo.queryTransactionsCalled, isTrue);
      expect(result.length, 1);
      expect(result.first.id, 1);
      expect(result.first.title, '星巴克');
    });

    test('batchDeleteTransactions 在開啟 Notion 同步時傳遞旗標並觸發背景推送與刷新', () async {
      notionSyncEnabled = true;

      await gateway.batchDeleteTransactions([10, 11]);

      expect(fakeTxRepo.lastBatchDeletedIds, [10, 11]);
      expect(fakeTxRepo.lastDeleteNotionEnabled, isTrue);
      expect(notionPushCount, 1);
      expect(transactionsChangedCount, 1);
    });

    test('batchDeleteTransactions 在未開啟 Notion 時不呼叫推送但觸發刷新', () async {
      notionSyncEnabled = false;

      await gateway.batchDeleteTransactions([20]);

      expect(fakeTxRepo.lastBatchDeletedIds, [20]);
      expect(fakeTxRepo.lastDeleteNotionEnabled, isFalse);
      expect(notionPushCount, 0);
      expect(transactionsChangedCount, 1);
    });

    test('getTransactionsByCategoryId 能正確映射營業人資訊至 AIMerchantInfo', () async {
      final now = DateTime.now();
      fakeTxRepo.transactions = [
        TransactionModel.expense(
          id: 301,
          title: '統一超商股份有限公司台北市第一五七分公司',
          money: Money(minorUnits: 39, currencyCode: 'TWD'),
          categoryId: 'cat_invoice',
          date: now,
          createdAt: now,
          merchantInfo: const MerchantInfo(
            name: '統一超商股份有限公司台北市第一五七分公司',
            taxId: '27254321',
            address: '台北市大同區大龍街100號',
          ),
        ),
      ];

      final summaries = await gateway.queryTransactions(
        const TransactionQueryCriteria(categoryIds: ['cat_invoice']),
      );
      expect(summaries.length, 1);
      expect(summaries.first.merchantInfo.name, '統一超商股份有限公司台北市第一五七分公司');
      expect(summaries.first.merchantInfo.taxId, '27254321');
      expect(summaries.first.merchantInfo.address, '台北市大同區大龍街100號');
    });

    test('batchUpdateTitles 在開啟／關閉 Notion 時正確標記同步與觸發刷新', () async {
      notionSyncEnabled = true;
      await gateway.batchUpdateTitles({301: '7-ELEVEN 大龍門市'});

      expect(fakeTxRepo.lastBatchTitleUpdates, {301: '7-ELEVEN 大龍門市'});
      expect(fakeTxRepo.lastTitleMarkPendingSync, isTrue);
      expect(notionPushCount, 1);
      expect(transactionsChangedCount, 1);

      notionSyncEnabled = false;
      await gateway.batchUpdateTitles({302: '星巴克 時代門市'});
      expect(fakeTxRepo.lastBatchTitleUpdates, {302: '星巴克 時代門市'});
      expect(fakeTxRepo.lastTitleMarkPendingSync, isFalse);
      expect(notionPushCount, 1);
      expect(transactionsChangedCount, 2);
    });

    test('queryTransactionsForAnalysis 支援 merchantName 匹配並自動排除換匯', () async {
      final now = DateTime(2026, 12, 5);
      fakeTxRepo.transactions = [
        TransactionModel.expense(
          id: 1,
          title: '統一超商',
          money: Money(minorUnits: 55, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: now,
          createdAt: now,
          merchantInfo: const MerchantInfo(name: '50嵐 台北店'),
        ),
        TransactionModel.exchange(
          id: 2,
          title: '50嵐 換匯測試',
          spent: Money(minorUnits: 100, currencyCode: 'TWD'),
          received: Money(minorUnits: 3, currencyCode: 'USD'),
          date: now,
          createdAt: now,
        ),
      ];

      final result = await gateway.queryTransactionsForAnalysis(
        const LedgerQueryPlan(
          questionType: LedgerQuestionType.frequency,
          subjectLabel: '50嵐',
          keyword: '50嵐',
        ),
      );

      expect(result.length, 1);
      expect(result.single.id, 1);
    });
  });
}
