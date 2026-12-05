import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/category/data/category_repository.dart';
import 'package:equity_tracker/features/notion_sync/controllers/notion_config_controller.dart';
import 'package:equity_tracker/features/notion_sync/controllers/sync_progress_controller.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_api_client.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_date_codec.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_schema.dart';
import 'package:equity_tracker/features/notion_sync/domain/sync_progress_calculator.dart';
import 'package:equity_tracker/features/notion_sync/domain/sync_state_repository.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

/// Notion 雙向同步協調服務（Single-Flight 序列化佇列 + 受控併發推送池）
class NotionSyncService {
  final ISyncStateRepository _syncStateRepository;
  final NotionApiClient _apiClient;
  final TransactionRepository _transactionRepository;
  final CategoryRepository _categoryRepository;
  final NotionConfigState Function() _readConfig;
  final void Function(String status)? _onSyncStart;
  final void Function(String status, double progress)? _onSyncProgress;
  final void Function(String finalStatus)? _onSyncStop;
  final Future<void> Function() _onTransactionsSynced;
  final DateTime Function() _now;
  final int _pushConcurrency;

  Future<void>? _activeLoop;
  bool _pendingPush = false;
  bool _pendingBackfill = false;
  bool _pendingFullSync = false;
  bool _pendingFullSyncSilent = true;

  NotionSyncService({
    required ISyncStateRepository syncStateRepository,
    required NotionApiClient apiClient,
    required TransactionRepository transactionRepository,
    required CategoryRepository categoryRepository,
    required NotionConfigState Function() readConfig,
    required Future<void> Function() onTransactionsSynced,
    void Function(String status)? onSyncStart,
    void Function(String status, double progress)? onSyncProgress,
    void Function(String finalStatus)? onSyncStop,
    DateTime Function()? nowProvider,
    int pushConcurrency = 3,
  })  : _syncStateRepository = syncStateRepository,
        _apiClient = apiClient,
        _transactionRepository = transactionRepository,
        _categoryRepository = categoryRepository,
        _readConfig = readConfig,
        _onTransactionsSynced = onTransactionsSynced,
        _onSyncStart = onSyncStart,
        _onSyncProgress = onSyncProgress,
        _onSyncStop = onSyncStop,
        _now = nowProvider ?? DateTime.now,
        _pushConcurrency = pushConcurrency < 1 ? 1 : pushConcurrency;

  void schedulePush() {
    unawaited(pushPendingChanges(silent: true));
  }

  Future<void> pushPendingChanges({bool silent = false}) {
    _pendingPush = true;
    return _ensureLoopRunning();
  }

  Future<void> syncFromNotion({bool silent = false}) {
    _pendingFullSync = true;
    if (!silent) {
      _pendingFullSyncSilent = false;
    }
    return _ensureLoopRunning();
  }

  /// 手動將所有已同步至 Notion 的歷史交易重新標記並補齊最新 Schema 欄位（純推送模式，進度 0%–100%）。
  Future<void> backfillAllToNotion() async {
    await _syncStateRepository.setMarkedSchemaVersion(0);
    await _syncStateRepository.setSyncedSchemaVersion(0);
    _pendingBackfill = true;
    await _ensureLoopRunning();
  }

  Future<void> undoNotionSync() async {
    if (_activeLoop != null) {
      await _activeLoop;
    }

    final idsStr = await _syncStateRepository.getLastPullIds();
    if (idsStr == null || idsStr.isEmpty) return;

    try {
      final ids = idsStr.map((e) => int.parse(e)).toList();
      for (final id in ids) {
        await _transactionRepository.deleteTransaction(id);
      }

      final prevTime = await _syncStateRepository.getPrevSyncTime();
      if (prevTime != null) {
        await _syncStateRepository.setLastSyncTime(prevTime);
      }

      await _syncStateRepository.setLastPullIds([]);
      await _syncStateRepository.setPrevSyncTime('');

      await _onTransactionsSynced();
    } catch (e) {
      debugPrint('Undo Failed: $e');
    }
  }

  Future<void> _ensureLoopRunning() {
    final existing = _activeLoop;
    if (existing != null) {
      return existing;
    }
    final loop = _drainQueue();
    _activeLoop = loop;
    return loop;
  }

  Future<void> _drainQueue() async {
    try {
      while (_pendingBackfill || _pendingFullSync || _pendingPush) {
        if (_pendingBackfill) {
          _pendingBackfill = false;
          _pendingPush = false;
          await _executeBackfillOnly();
        } else if (_pendingFullSync) {
          final silent = _pendingFullSyncSilent;
          _pendingFullSync = false;
          _pendingFullSyncSilent = true;
          _pendingPush = false;
          await _executeFullSync(silent: silent);
        } else if (_pendingPush) {
          _pendingPush = false;
          await _executePush(
            progressCalculator: null,
            showProgress: false,
          );
        }
      }
    } finally {
      _activeLoop = null;
    }
  }

  Future<void> _ensureSchemaBackfillMarked() async {
    final markedVersion = await _syncStateRepository.getMarkedSchemaVersion();
    if (markedVersion < NotionSchema.currentVersion) {
      await _transactionRepository.markAllSyncedForRemoteBackfill();
      await _syncStateRepository.setMarkedSchemaVersion(
        NotionSchema.currentVersion,
      );
    }
  }

  Future<void> _advanceSyncedSchemaVersionIfReady(bool pushAllSucceeded) async {
    if (!pushAllSucceeded) return;
    final syncedVersion = await _syncStateRepository.getSyncedSchemaVersion();
    if (syncedVersion < NotionSchema.currentVersion) {
      await _syncStateRepository.setSyncedSchemaVersion(
        NotionSchema.currentVersion,
      );
    }
  }

  Future<void> _executeBackfillOnly() async {
    final config = _readConfig();
    if (!_isConfigReady(config)) return;

    _onSyncStart?.call('Preparing Notion re-sync...');
    await _ensureSchemaBackfillMarked();

    const calculator = SyncProgressCalculator(
      mode: SyncProgressMode.backfillOnly,
      hasPendingPush: true,
    );

    final pushAllSucceeded = await _executePush(
      progressCalculator: calculator,
      showProgress: true,
    );
    await _advanceSyncedSchemaVersionIfReady(pushAllSucceeded);

    _onSyncStop?.call(pushAllSucceeded ? 'Sync Complete' : 'Sync Incomplete');
  }

  Future<void> _executeFullSync({required bool silent}) async {
    final config = _readConfig();
    if (!_isConfigReady(config)) return;

    if (!silent) _onSyncStart?.call('Pushing local changes...');

    await _ensureSchemaBackfillMarked();
    final initialPending = await _transactionRepository.getPendingTransactions();
    final calculator = SyncProgressCalculator(
      mode: SyncProgressMode.fullSync,
      hasPendingPush: initialPending.isNotEmpty,
    );

    final pushAllSucceeded = await _executePush(
      progressCalculator: calculator,
      showProgress: !silent,
      preloadedPending: initialPending,
    );
    await _advanceSyncedSchemaVersionIfReady(pushAllSucceeded);

    try {
      if (!silent) {
        _onSyncProgress?.call(
          'Fetching transactions from Notion...',
          calculator.forPullFetch(0),
        );
      }

      final lastSyncStr = await _syncStateRepository.getLastSyncTime();
      final DateTime? lastSync =
          (lastSyncStr != null && lastSyncStr.isNotEmpty)
              ? DateTime.parse(lastSyncStr)
              : null;

      final categories =
          List<CategoryModel>.from(await _categoryRepository.getCategories());
      final transactions = await _apiClient.fetchTransactions(
        config.token.trim(),
        config.dbId.trim(),
        categories,
        since: lastSync,
        onProgress: (fetchedCount) {
          if (!silent) {
            _onSyncProgress?.call(
              'Downloading data... ($fetchedCount items)',
              calculator.forPullFetch(fetchedCount),
            );
          }
        },
      );

      if (transactions.isEmpty) {
        if (!silent) _onSyncStop?.call('Sync Complete');
        return;
      }

      if (!silent) {
        _onSyncProgress?.call(
          'Writing data to local database...',
          calculator.forLocalWrite(),
        );
      }

      final List<int> insertedIds =
          await _transactionRepository.batchUpsertTransactions(transactions);

      if (!silent) {
        _onSyncProgress?.call(
          'Finalizing sync...',
          calculator.forFinalizing(),
        );
      }

      await _syncStateRepository
          .setLastPullIds(insertedIds.map((e) => e.toString()).toList());
      if (lastSyncStr != null && lastSyncStr.isNotEmpty) {
        await _syncStateRepository.setPrevSyncTime(lastSyncStr);
      }
      await _syncStateRepository
          .setLastSyncTime(NotionDateCodec.formatUtcCursor(_now()));

      await _onTransactionsSynced();

      if (!silent) _onSyncStop?.call('Sync Complete');
    } catch (e) {
      if (!silent) _onSyncStop?.call('Sync Failed');
      debugPrint('Sync Error: $e');
    }
  }

  Future<bool> _executePush({
    required SyncProgressCalculator? progressCalculator,
    required bool showProgress,
    List<TransactionModel>? preloadedPending,
  }) async {
    final config = _readConfig();
    if (!_isConfigReady(config)) return false;

    final pending =
        preloadedPending ?? await _transactionRepository.getPendingTransactions();
    if (pending.isEmpty) return true;

    try {
      final categories = await _categoryRepository.getCategories();
      if (categories.isEmpty) return false;

      final categoryNamesById = <String, String>{
        for (final c in categories) c.id: c.name,
      };
      final fallbackCategoryName = categories.first.name;

      final token = config.token.trim();
      final dbId = config.dbId.trim();
      final total = pending.length;

      var nextIndex = 0;
      var completed = 0;
      var dataChanged = false;
      var allSucceeded = true;

      Future<void> runWorker() async {
        while (true) {
          final currentIndex = nextIndex;
          if (currentIndex >= total) return;
          nextIndex = currentIndex + 1;

          final tx = pending[currentIndex];
          final txId = tx.id;
          if (txId != null) {
            final categoryName = tx.isExchange
                ? null
                : (categoryNamesById[tx.categoryId] ?? fallbackCategoryName);

            final succeeded = await _pushSingleTransaction(
              token: token,
              dbId: dbId,
              tx: tx,
              txId: txId,
              categoryName: categoryName,
            );
            if (succeeded) {
              dataChanged = true;
            } else {
              allSucceeded = false;
            }
          }

          completed++;
          if (showProgress && progressCalculator != null) {
            _onSyncProgress?.call(
              'Syncing to Notion... ($completed/$total)',
              progressCalculator.forPush(completed: completed, total: total),
            );
          }
        }
      }

      final workerCount = math.min(_pushConcurrency, total);
      await Future.wait(List.generate(workerCount, (_) => runWorker()));

      if (dataChanged) {
        await _onTransactionsSynced();
      }
      return allSucceeded;
    } catch (e) {
      debugPrint('Push Error: $e');
      return false;
    }
  }

  Future<bool> _pushSingleTransaction({
    required String token,
    required String dbId,
    required TransactionModel tx,
    required int txId,
    required String? categoryName,
  }) async {
    switch (tx.syncStatus) {
      case SyncStatus.pendingCreate:
        final newId = await _apiClient.createTransaction(
          token,
          dbId,
          tx,
          categoryName,
        );
        if (newId != null) {
          await _transactionRepository.markCreatedOnRemote(
            id: txId,
            notionId: newId,
          );
          return true;
        }
        return false;

      case SyncStatus.pendingUpdate:
        if (tx.notionId == null || tx.notionId!.isEmpty) {
          final newId = await _apiClient.createTransaction(
            token,
            dbId,
            tx,
            categoryName,
          );
          if (newId != null) {
            await _transactionRepository.markCreatedOnRemote(
              id: txId,
              notionId: newId,
            );
            await _transactionRepository.markUpdatedOnRemote(
              id: txId,
              expectedSyncVersion: tx.syncVersion,
            );
            return true;
          }
          return false;
        }
        final success = await _apiClient.updateTransaction(
          token,
          tx.notionId!,
          tx,
          categoryName,
        );
        if (success) {
          await _transactionRepository.markUpdatedOnRemote(
            id: txId,
            expectedSyncVersion: tx.syncVersion,
          );
          return true;
        }
        return false;

      case SyncStatus.pendingDelete:
        if (tx.notionId != null && tx.notionId!.isNotEmpty) {
          final success =
              await _apiClient.deleteTransaction(token, tx.notionId!);
          if (success) {
            await _transactionRepository.finalizeRemoteDelete(txId);
            return true;
          }
          return false;
        }
        await _transactionRepository.finalizeRemoteDelete(txId);
        return true;

      case SyncStatus.synced:
        return true;
    }
  }

  bool _isConfigReady(NotionConfigState config) {
    return config.isEnabled &&
        config.token.trim().isNotEmpty &&
        config.dbId.trim().isNotEmpty;
  }
}

final notionSyncServiceProvider = Provider<NotionSyncService>((ref) {
  return NotionSyncService(
    syncStateRepository: ref.watch(syncStateRepositoryProvider),
    apiClient: ref.watch(notionApiClientProvider),
    transactionRepository: ref.watch(transactionRepositoryProvider),
    categoryRepository: ref.watch(categoryRepositoryProvider),
    readConfig: () => ref.read(notionConfigControllerProvider),
    onSyncStart: (status) =>
        ref.read(syncProgressProvider.notifier).startSync(status),
    onSyncProgress: (status, progress) =>
        ref.read(syncProgressProvider.notifier).updateProgress(status, progress),
    onSyncStop: (finalStatus) =>
        ref.read(syncProgressProvider.notifier).stopSync(finalStatus: finalStatus),
    onTransactionsSynced: () =>
        ref.read(transactionNotifierProvider.notifier).refresh(),
  );
});
