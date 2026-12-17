import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/category/data/category_repository.dart';
import 'package:equity_tracker/features/notion_sync/controllers/notion_config_controller.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_api_client.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_remote_record.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_write_outcome.dart';
import 'package:equity_tracker/features/notion_sync/domain/sync_state_repository.dart';
import 'package:equity_tracker/features/notion_sync/services/notion_sync_service.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';

class _InMemorySyncStateRepository implements ISyncStateRepository {
  String token = 'test-token';
  String dbId = 'test-db';
  bool enabled = true;
  String? lastSyncTime;
  String? prevSyncTime;
  List<String>? lastPullIds;

  @override
  Future<String> getToken() async => token;
  @override
  Future<void> setToken(String value) async => token = value;
  @override
  Future<String> getDatabaseId() async => dbId;
  @override
  Future<void> setDatabaseId(String value) async => dbId = value;
  @override
  Future<bool> getIsEnabled() async => enabled;
  @override
  Future<void> setIsEnabled(bool value) async => enabled = value;
  @override
  Future<String?> getLastSyncTime() async => lastSyncTime;
  @override
  Future<void> setLastSyncTime(String isoTime) async => lastSyncTime = isoTime;
  @override
  Future<String?> getPrevSyncTime() async => prevSyncTime;
  @override
  Future<void> setPrevSyncTime(String isoTime) async => prevSyncTime = isoTime;
  @override
  Future<List<String>?> getLastPullIds() async => lastPullIds;
  @override
  Future<void> setLastPullIds(List<String> ids) async => lastPullIds = ids;
  @override
  Future<void> resetCursors() async {
    enabled = false;
    lastSyncTime = null;
    prevSyncTime = null;
    lastPullIds = null;
  }

  @override
  Future<Map<String, dynamic>> exportState() async => {};
  @override
  Future<void> importState(Map<String, dynamic> state) async {}
}

class _FakeCategoryRepository extends CategoryRepository {
  final List<CategoryModel> categories;
  _FakeCategoryRepository(this.categories);

  @override
  Future<List<CategoryModel>> getCategories() async => categories;
}

class _InMemoryTransactionRepository extends TransactionRepository {
  final Map<int, TransactionModel> store = {};
  int _nextId = 1;

  TransactionModel seed(TransactionModel tx) {
    final id = tx.id ?? _nextId++;
    final saved = tx.copyWith(id: id);
    store[id] = saved;
    return saved;
  }

  @override
  Future<List<TransactionModel>> getAllTransactionsIncludingDeleted() async {
    final list = store.values.toList()
      ..sort((a, b) => (a.id ?? 0).compareTo(b.id ?? 0));
    return list;
  }

  @override
  Future<List<TransactionModel>> getPendingTransactions() async {
    final list = store.values
        .where((t) => t.syncStatus != SyncStatus.synced)
        .toList()
      ..sort((a, b) => (a.id ?? 0).compareTo(b.id ?? 0));
    return list;
  }

  @override
  Future<int> markCreatedOnRemote({
    required int id,
    required String notionId,
  }) async {
    final current = store[id];
    if (current == null) return 0;
    final nextStatus = current.syncStatus == SyncStatus.pendingCreate
        ? SyncStatus.synced
        : current.syncStatus;
    store[id] = current.copyWith(notionId: notionId, syncStatus: nextStatus);
    return 1;
  }

  @override
  Future<int> markUpdatedOnRemote({
    required int id,
    required int expectedSyncVersion,
  }) async {
    final current = store[id];
    if (current == null) return 0;
    if (current.syncStatus == SyncStatus.pendingUpdate &&
        current.syncVersion == expectedSyncVersion) {
      store[id] = current.copyWith(syncStatus: SyncStatus.synced);
      return 1;
    }
    return 0;
  }

  @override
  Future<int> finalizeRemoteDelete(int id) async {
    final current = store[id];
    if (current == null || current.syncStatus != SyncStatus.pendingDelete) {
      return 0;
    }
    store.remove(id);
    return 1;
  }

  @override
  Future<List<int>> batchUpsertTransactions(
      List<TransactionModel> transactions) async {
    final insertedIds = <int>[];
    for (final tx in transactions) {
      final saved = seed(tx.copyWith(syncStatus: SyncStatus.synced));
      insertedIds.add(saved.id!);
    }
    return insertedIds;
  }
}

class _FakeNotionApiClient extends NotionApiClient {
  final List<TransactionModel> createdPayloads = [];
  final List<(String pageId, TransactionModel tx, String categoryName)>
      updatedPayloads = [];
  final List<String> deletedPageIds = [];
  List<NotionRemoteRecord> fetchResults = [];

  Future<String?> Function(TransactionModel tx, String categoryName)? onCreate;
  Future<NotionWriteOutcome> Function(
    String pageId,
    TransactionModel tx,
    String categoryName,
  )? onUpdate;
  Future<NotionWriteOutcome> Function(String pageId)? onDelete;

  int _pageSeq = 1;

  @override
  Future<String?> createTransaction(
    String token,
    String dbId,
    TransactionModel transaction,
    String? categoryName,
  ) async {
    createdPayloads.add(transaction);
    if (onCreate != null) {
      return await onCreate!(transaction, categoryName ?? '');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return 'notion_page_${_pageSeq++}';
  }

  @override
  Future<NotionWriteOutcome> updateTransaction(
    String token,
    String pageId,
    TransactionModel transaction,
    String? categoryName,
  ) async {
    updatedPayloads.add((pageId, transaction, categoryName ?? ''));
    if (onUpdate != null) {
      return await onUpdate!(pageId, transaction, categoryName ?? '');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
    return NotionWriteOutcome.succeeded;
  }

  @override
  Future<NotionWriteOutcome> deleteTransaction(
    String token,
    String pageId,
  ) async {
    deletedPageIds.add(pageId);
    if (onDelete != null) {
      return await onDelete!(pageId);
    }
    return NotionWriteOutcome.succeeded;
  }

  @override
  Future<List<NotionRemoteRecord>> fetchRemoteRecords(
    String token,
    String dbId,
    List<CategoryModel> categories, {
    DateTime? since,
    void Function(int fetchedCount)? onProgress,
  }) async {
    return fetchResults;
  }
}

void main() {
  late _InMemorySyncStateRepository syncStateRepo;
  late _InMemoryTransactionRepository txRepo;
  late _FakeCategoryRepository catRepo;
  late _FakeNotionApiClient apiClient;
  late NotionSyncService service;
  late int syncedCallbackCount;

  final now = DateTime(2026, 11, 28, 22, 10, 0);

  setUp(() {
    syncStateRepo = _InMemorySyncStateRepository();
    txRepo = _InMemoryTransactionRepository();
    catRepo = _FakeCategoryRepository([
      CategoryModel(
        id: 'cat_invoice',
        name: '發票',
        iconCodePoint: 1,
        colorValue: 1,
        type: TransactionType.expense,
      ),
      CategoryModel(
        id: 'cat_food',
        name: '伙食',
        iconCodePoint: 2,
        colorValue: 2,
        type: TransactionType.expense,
      ),
    ]);
    apiClient = _FakeNotionApiClient();
    syncedCallbackCount = 0;

    service = NotionSyncService(
      syncStateRepository: syncStateRepo,
      apiClient: apiClient,
      transactionRepository: txRepo,
      categoryRepository: catRepo,
      readConfig: () => NotionConfigState(
        token: 'secret_token',
        dbId: 'db_123',
        isEnabled: true,
        connectionSuccess: true,
      ),
      onTransactionsSynced: () async {
        syncedCallbackCount++;
      },
      nowProvider: () => now,
    );
  });

  group('NotionSyncService Single-Flight 併發與狀態機測試', () {
    test('同時觸發 5 次 pushPendingChanges / schedulePush 時，每筆交易僅在 Notion 建立 1 次',
        () async {
      txRepo.seed(TransactionModel(
        title: '統一超商',
        type: TransactionType.expense,
        money: Money(minorUnits: 6, currencyCode: 'TWD'),
        categoryId: 'cat_invoice',
        date: now,
        createdAt: now,
        syncStatus: SyncStatus.pendingCreate,
      ));
      txRepo.seed(TransactionModel(
        title: '全聯實業',
        type: TransactionType.expense,
        money: Money(minorUnits: 23, currencyCode: 'TWD'),
        categoryId: 'cat_invoice',
        date: now,
        createdAt: now,
        syncStatus: SyncStatus.pendingCreate,
      ));
      txRepo.seed(TransactionModel(
        title: '義美吉盛',
        type: TransactionType.expense,
        money: Money(minorUnits: 128, currencyCode: 'TWD'),
        categoryId: 'cat_invoice',
        date: now,
        createdAt: now,
        syncStatus: SyncStatus.pendingCreate,
      ));

      final futures = [
        service.pushPendingChanges(silent: true),
        service.pushPendingChanges(silent: true),
        service.pushPendingChanges(silent: true),
      ];
      service.schedulePush();
      service.schedulePush();

      await Future.wait(futures);

      expect(apiClient.createdPayloads.length, 3);
      expect(
        txRepo.store.values.every(
          (t) => t.syncStatus == SyncStatus.synced && t.notionId != null,
        ),
        isTrue,
      );
      expect(syncedCallbackCount, 1);
    });

    test('推播進行中新增交易並 schedulePush 時，會自動合併並在當輪結束後補推新交易', () async {
      final firstGate = Completer<void>();
      apiClient.onCreate = (tx, _) async {
        if (tx.title == '第1筆') {
          await firstGate.future;
          return 'page_1';
        }
        return 'page_2';
      };

      txRepo.seed(TransactionModel(
        title: '第1筆',
        type: TransactionType.expense,
        money: Money(minorUnits: 50, currencyCode: 'TWD'),
        categoryId: 'cat_invoice',
        date: now,
        createdAt: now,
        syncStatus: SyncStatus.pendingCreate,
      ));

      final runningFuture = service.pushPendingChanges(silent: true);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // 在第 1 筆推播途中寫入第 2 筆並多次呼叫 schedulePush
      txRepo.seed(TransactionModel(
        title: '第2筆',
        type: TransactionType.expense,
        money: Money(minorUnits: 99, currencyCode: 'TWD'),
        categoryId: 'cat_invoice',
        date: now,
        createdAt: now,
        syncStatus: SyncStatus.pendingCreate,
      ));
      service.schedulePush();
      service.schedulePush();

      firstGate.complete();
      await runningFuture;

      expect(apiClient.createdPayloads.map((e) => e.title), ['第1筆', '第2筆']);
      expect(
        txRepo.store.values.every((t) => t.syncStatus == SyncStatus.synced),
        isTrue,
      );
    });

    test('pendingCreate 推播途中被修改分類時，不發生 Lost Update 且下輪自動 PATCH 新分類',
        () async {
      final createGate = Completer<void>();
      apiClient.onCreate = (tx, _) async {
        await createGate.future;
        return 'page_reclassified';
      };

      final seeded = txRepo.seed(TransactionModel(
        title: '全聯實業',
        type: TransactionType.expense,
        money: Money(minorUnits: 23, currencyCode: 'TWD'),
        categoryId: 'cat_invoice',
        date: now,
        createdAt: now,
        syncStatus: SyncStatus.pendingCreate,
      ));

      final running = service.pushPendingChanges(silent: true);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // 模擬推播期間使用者／AI 將分類由「發票」改為「伙食」
      txRepo.store[seeded.id!] = txRepo.store[seeded.id!]!.copyWith(
        categoryId: 'cat_food',
        syncStatus: SyncStatus.pendingUpdate,
        syncVersion: 1,
      );
      service.schedulePush();

      createGate.complete();
      await running;

      // 只建立 1 次，且下輪拿新綁定的 page_reclassified PATCH 新分類「伙食」
      expect(apiClient.createdPayloads.length, 1);
      expect(apiClient.updatedPayloads.length, 1);
      expect(apiClient.updatedPayloads.first.$1, 'page_reclassified');
      expect(apiClient.updatedPayloads.first.$3, '伙食');

      final finalTx = txRepo.store[seeded.id!]!;
      expect(finalTx.notionId, 'page_reclassified');
      expect(finalTx.categoryId, 'cat_food');
      expect(finalTx.syncStatus, SyncStatus.synced);
    });

    test('pendingUpdate 推播途中 syncVersion 遞增時，樂觀鎖保留 pendingUpdate 並補推最新版本',
        () async {
      final updateGate = Completer<void>();
      var updateAttempt = 0;

      apiClient.onUpdate = (pageId, tx, _) async {
        updateAttempt++;
        if (updateAttempt == 1) {
          await updateGate.future;
        }
        return NotionWriteOutcome.succeeded;
      };

      final seeded = txRepo.seed(TransactionModel(
        notionId: 'page_existing',
        title: '午餐 v1',
        type: TransactionType.expense,
        money: Money(minorUnits: 100, currencyCode: 'TWD'),
        categoryId: 'cat_food',
        date: now,
        createdAt: now,
        syncStatus: SyncStatus.pendingUpdate,
        syncVersion: 1,
      ));

      final running = service.pushPendingChanges(silent: true);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // v1 推播尚未結束，使用者又改為 v2
      txRepo.store[seeded.id!] = txRepo.store[seeded.id!]!.copyWith(
        title: '午餐 v2',
        money: Money(minorUnits: 120, currencyCode: 'TWD'),
        syncStatus: SyncStatus.pendingUpdate,
        syncVersion: 2,
      );
      service.schedulePush();

      updateGate.complete();
      await running;

      expect(apiClient.updatedPayloads.length, 2);
      expect(apiClient.updatedPayloads[0].$2.title, '午餐 v1');
      expect(apiClient.updatedPayloads[1].$2.title, '午餐 v2');
      expect(txRepo.store[seeded.id!]!.syncStatus, SyncStatus.synced);
    });

    test('syncFromNotion 寫入的 lastSyncTime 游標為標準 UTC ISO-8601（結尾含 Z）',
        () async {
      apiClient.fetchResults = [
        NotionRemoteRecord(
          transaction: TransactionModel(
            notionId: 'remote_page_1',
            title: '遠端帳目',
            type: TransactionType.expense,
            money: Money(minorUnits: 88, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: now,
            createdAt: now,
          ),
        ),
      ];

      await service.syncFromNotion(silent: true);

      expect(syncStateRepo.lastSyncTime, isNotNull);
      expect(syncStateRepo.lastSyncTime!.endsWith('Z'), isTrue);
    });

    test('reconcileAll 只推送有差異或遠端缺欄的紀錄，完全一致項目 0 次 PATCH 跳過',
        () async {
      for (var i = 1; i <= 5; i++) {
        final tx = txRepo.seed(
          TransactionModel(
            notionId: 'page_same_$i',
            title: '相同交易 $i',
            type: TransactionType.expense,
            money: Money(minorUnits: 100 * i, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: now,
            createdAt: now,
            syncStatus: SyncStatus.synced,
          ),
        );
        apiClient.fetchResults.add(
          NotionRemoteRecord(transaction: tx, hasSchemaGaps: false),
        );
      }

      final gapTx = txRepo.seed(
        TransactionModel(
          notionId: 'page_gap',
          title: '缺欄舊交易',
          type: TransactionType.expense,
          money: Money(minorUnits: 675, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: now,
          createdAt: now,
          note: '補回備註',
          syncStatus: SyncStatus.synced,
        ),
      );
      apiClient.fetchResults.add(
        NotionRemoteRecord(
          transaction: gapTx.copyWith(note: null),
          hasSchemaGaps: true,
        ),
      );

      await service.reconcileAll();

      expect(apiClient.updatedPayloads.length, 1);
      expect(apiClient.updatedPayloads.first.$1, 'page_gap');
    });

    test('reconcileAll 使用受控併發池並以 15% ~ 100% 回報進度', () async {
      final progressEvents = <double>[];
      var inFlight = 0;
      var maxInFlight = 0;

      final trackedService = NotionSyncService(
        syncStateRepository: syncStateRepo,
        apiClient: apiClient,
        transactionRepository: txRepo,
        categoryRepository: catRepo,
        readConfig: () => NotionConfigState(
          token: 'test-token',
          dbId: 'test-db',
          isEnabled: true,
          connectionSuccess: true,
        ),
        onSyncProgress: (_, p) => progressEvents.add(p),
        onTransactionsSynced: () async {},
        pushConcurrency: 3,
      );

      for (var i = 1; i <= 6; i++) {
        final tx = txRepo.seed(
          TransactionModel(
            notionId: 'page_$i',
            title: 'Tx $i',
            type: TransactionType.expense,
            money: Money(minorUnits: 100 * i, currencyCode: 'TWD'),
            categoryId: 'cat_food',
            date: now,
            createdAt: now,
            syncStatus: SyncStatus.synced,
          ),
        );
        apiClient.fetchResults.add(
          NotionRemoteRecord(
            transaction: tx.copyWith(note: '舊內容'),
            hasSchemaGaps: true,
          ),
        );
      }

      apiClient.onUpdate = (_, _, _) async {
        inFlight++;
        if (inFlight > maxInFlight) maxInFlight = inFlight;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        inFlight--;
        return NotionWriteOutcome.succeeded;
      };

      await trackedService.reconcileAll();

      expect(maxInFlight, inInclusiveRange(2, 3));
      expect(progressEvents.last, 1.0);
    });

    test('classifyNotionWriteResponse 精準區分 200 / 400 archived / 404 / 暫態失敗',
        () {
      expect(
        classifyNotionWriteResponse(200, '{}'),
        NotionWriteOutcome.succeeded,
      );
      expect(
        classifyNotionWriteResponse(
          400,
          '{"object":"error","status":400,"code":"validation_error","message":"Can\'t edit block that is archived. You must unarchive the block before editing."}',
        ),
        NotionWriteOutcome.remoteGoneOrArchived,
      );
      expect(
        classifyNotionWriteResponse(404, '{"code":"object_not_found"}'),
        NotionWriteOutcome.remoteGoneOrArchived,
      );
      expect(
        classifyNotionWriteResponse(
          400,
          '{"code":"validation_error","message":"Invalid property value"}',
        ),
        NotionWriteOutcome.transientFailure,
      );
      expect(
        classifyNotionWriteResponse(429, '{"code":"rate_limited"}'),
        NotionWriteOutcome.transientFailure,
      );
      expect(
        classifyNotionWriteResponse(500, 'Internal Server Error'),
        NotionWriteOutcome.transientFailure,
      );
    });

    test('pendingDelete 遭遇 400 archived / 404 時採冪等成功立即清理本地毒丸，暫態錯誤則保留重試',
        () async {
      final archivedTx = txRepo.seed(
        TransactionModel(
          notionId: 'page_archived',
          title: '已封存毒丸',
          type: TransactionType.expense,
          money: Money(minorUnits: 50, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: now,
          createdAt: now,
          syncStatus: SyncStatus.pendingDelete,
        ),
      );
      final transientTx = txRepo.seed(
        TransactionModel(
          notionId: 'page_timeout',
          title: '網路逾時待刪',
          type: TransactionType.expense,
          money: Money(minorUnits: 80, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: now,
          createdAt: now,
          syncStatus: SyncStatus.pendingDelete,
        ),
      );

      apiClient.onDelete = (pageId) async {
        if (pageId == 'page_archived') {
          return NotionWriteOutcome.remoteGoneOrArchived;
        }
        return NotionWriteOutcome.transientFailure;
      };

      await service.pushPendingChanges(silent: true);

      expect(txRepo.store.containsKey(archivedTx.id), isFalse);
      expect(txRepo.store.containsKey(transientTx.id), isTrue);
      expect(
        txRepo.store[transientTx.id]?.syncStatus,
        SyncStatus.pendingDelete,
      );
    });

    test('pendingUpdate 遭遇 400 archived 時自動重建遠端頁面並更新新 notionId', () async {
      final tx = txRepo.seed(
        TransactionModel(
          notionId: 'page_old_archived',
          title: '修改後的項目',
          type: TransactionType.expense,
          money: Money(minorUnits: 280, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: now,
          createdAt: now,
          syncStatus: SyncStatus.pendingUpdate,
          syncVersion: 2,
        ),
      );

      apiClient.onUpdate = (_, _, _) async =>
          NotionWriteOutcome.remoteGoneOrArchived;

      await service.pushPendingChanges(silent: true);

      expect(apiClient.createdPayloads, hasLength(1));
      final updated = txRepo.store[tx.id]!;
      expect(updated.notionId, 'notion_page_1');
      expect(updated.syncStatus, SyncStatus.synced);
    });
  });
}
