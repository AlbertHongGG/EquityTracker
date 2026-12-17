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
import 'package:equity_tracker/features/notion_sync/domain/notion_sync_differ.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_write_outcome.dart';
import 'package:equity_tracker/features/notion_sync/domain/sync_progress_calculator.dart';
import 'package:equity_tracker/features/notion_sync/domain/sync_state_repository.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

/// Notion 雙向同步協調服務（Single-Flight 序列化佇列 + Fetch-Diff-Apply 差異同步）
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
  bool _pendingReconcile = false;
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

  /// 全量差異對帳（Fetch -> Diff -> Apply）：只對真正有差異的項目發送遠端或本地更新。
  Future<void> reconcileAll() {
    _pendingReconcile = true;
    return _ensureLoopRunning();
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
      while (_pendingReconcile || _pendingFullSync || _pendingPush) {
        if (_pendingReconcile) {
          _pendingReconcile = false;
          _pendingFullSync = false;
          _pendingPush = false;
          await _executeReconcileAll();
        } else if (_pendingFullSync) {
          final silent = _pendingFullSyncSilent;
          _pendingFullSync = false;
          _pendingFullSyncSilent = true;
          _pendingPush = false;
          await _executeIncrementalSync(silent: silent);
        } else if (_pendingPush) {
          _pendingPush = false;
          final pending =
              await _transactionRepository.getPendingTransactions();
          if (pending.isNotEmpty) {
            await _pushBatch(
              transactions: pending,
              showProgress: false,
            );
          }
        }
      }
    } finally {
      _activeLoop = null;
    }
  }

  Future<void> _executeReconcileAll() async {
    final config = _readConfig();
    if (!_isConfigReady(config)) return;

    const calculator = SyncProgressCalculator(mode: SyncProgressMode.reconcileAll);
    _onSyncStart?.call('Fetching Notion database...');

    try {
      final categories =
          List<CategoryModel>.from(await _categoryRepository.getCategories());
      if (categories.isEmpty) {
        _onSyncStop?.call('Sync Failed');
        return;
      }

      final remoteRecords = await _apiClient.fetchRemoteRecords(
        config.token.trim(),
        config.dbId.trim(),
        categories,
        onProgress: (count) {
          _onSyncProgress?.call(
            'Fetching Notion... ($count items)',
            calculator.forReconcileFetch(count),
          );
        },
      );

      final localTransactions =
          await _transactionRepository.getAllTransactionsIncludingDeleted();
      final lastSyncStr = await _syncStateRepository.getLastSyncTime();
      final lastSync = (lastSyncStr != null && lastSyncStr.isNotEmpty)
          ? DateTime.tryParse(lastSyncStr)
          : null;

      final plan = NotionSyncDiffer.planReconcile(
        localTransactions: localTransactions,
        remoteRecords: remoteRecords,
        lastSyncTime: lastSync,
      );

      if (plan.isEmpty) {
        await _syncStateRepository
            .setLastSyncTime(NotionDateCodec.formatUtcCursor(_now()));
        _onSyncStop?.call('Already Up to Date');
        return;
      }

      for (final tx in plan.toFinalizeDeleteLocal) {
        if (tx.id == null) continue;
        await _transactionRepository.finalizeRemoteDelete(tx.id!);
      }

      for (final tx in plan.toMarkSyncedLocal) {
        if (tx.id == null) continue;
        await _transactionRepository.markUpdatedOnRemote(
          id: tx.id!,
          expectedSyncVersion: tx.syncVersion,
        );
      }

      final remoteBatch = [
        ...plan.toCreateRemote,
        ...plan.toUpdateRemote,
        ...plan.toDeleteRemote,
      ];

      var allRemoteSucceeded = true;
      if (remoteBatch.isNotEmpty) {
        allRemoteSucceeded = await _pushBatch(
          transactions: remoteBatch,
          categories: categories,
          showProgress: true,
          progressMapper: (completed, total) =>
              calculator.forReconcileApply(completed: completed, total: total),
        );
      }

      if (plan.toUpsertLocal.isNotEmpty) {
        await _transactionRepository
            .batchUpsertTransactions(plan.toUpsertLocal);
        await _onTransactionsSynced();
      } else if ((plan.toMarkSyncedLocal.isNotEmpty ||
              plan.toFinalizeDeleteLocal.isNotEmpty) &&
          remoteBatch.isEmpty) {
        await _onTransactionsSynced();
      }

      await _syncStateRepository
          .setLastSyncTime(NotionDateCodec.formatUtcCursor(_now()));
      _onSyncStop?.call(allRemoteSucceeded ? 'Sync Complete' : 'Sync Incomplete');
    } catch (e) {
      _onSyncStop?.call('Sync Failed');
      debugPrint('Reconcile Error: $e');
    }
  }

  Future<void> _executeIncrementalSync({required bool silent}) async {
    final config = _readConfig();
    if (!_isConfigReady(config)) return;

    if (!silent) _onSyncStart?.call('Pushing local changes...');

    final initialPending =
        await _transactionRepository.getPendingTransactions();
    final calculator = SyncProgressCalculator(
      mode: SyncProgressMode.incrementalSync,
      hasPendingPush: initialPending.isNotEmpty,
    );

    if (initialPending.isNotEmpty) {
      await _pushBatch(
        transactions: initialPending,
        showProgress: !silent,
        progressMapper: (completed, total) =>
            calculator.forPush(completed: completed, total: total),
      );
    }

    try {
      if (!silent) {
        _onSyncProgress?.call(
          'Checking Notion updates...',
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
      final remoteRecords = await _apiClient.fetchRemoteRecords(
        config.token.trim(),
        config.dbId.trim(),
        categories,
        since: lastSync,
        onProgress: (fetchedCount) {
          if (!silent) {
            _onSyncProgress?.call(
              'Downloading updates... ($fetchedCount items)',
              calculator.forPullFetch(fetchedCount),
            );
          }
        },
      );

      if (remoteRecords.isEmpty) {
        if (!silent) _onSyncStop?.call('Sync Complete');
        return;
      }

      final localTransactions =
          await _transactionRepository.getAllTransactionsIncludingDeleted();
      final toApplyLocal = NotionSyncDiffer.filterIncrementalPull(
        localTransactions: localTransactions,
        remoteRecords: remoteRecords,
      );

      if (toApplyLocal.isEmpty) {
        await _syncStateRepository
            .setLastSyncTime(NotionDateCodec.formatUtcCursor(_now()));
        if (!silent) _onSyncStop?.call('Sync Complete');
        return;
      }

      if (!silent) {
        _onSyncProgress?.call(
          'Applying updates...',
          calculator.forLocalWrite(),
        );
      }

      final insertedIds =
          await _transactionRepository.batchUpsertTransactions(toApplyLocal);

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

  Future<bool> _pushBatch({
    required List<TransactionModel> transactions,
    List<CategoryModel>? categories,
    required bool showProgress,
    double Function(int completed, int total)? progressMapper,
  }) async {
    final config = _readConfig();
    if (!_isConfigReady(config)) return false;
    if (transactions.isEmpty) return true;

    try {
      final resolvedCategories =
          categories ?? await _categoryRepository.getCategories();
      if (resolvedCategories.isEmpty) return false;

      final categoryNamesById = <String, String>{
        for (final c in resolvedCategories) c.id: c.name,
      };
      final fallbackCategoryName = resolvedCategories.first.name;

      final token = config.token.trim();
      final dbId = config.dbId.trim();
      final total = transactions.length;

      var nextIndex = 0;
      var completed = 0;
      var dataChanged = false;
      var allSucceeded = true;

      Future<void> runWorker() async {
        while (true) {
          final currentIndex = nextIndex;
          if (currentIndex >= total) return;
          nextIndex = currentIndex + 1;

          final tx = transactions[currentIndex];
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
          if (showProgress && progressMapper != null) {
            _onSyncProgress?.call(
              'Syncing to Notion... ($completed/$total)',
              progressMapper(completed, total),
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
    // 若為既有頁面更新（含 Reconcile 補齊已為 synced 的遠端缺欄頁面），統一走 PATCH。
    if (tx.syncStatus == SyncStatus.pendingDelete) {
      if (tx.notionId != null && tx.notionId!.isNotEmpty) {
        final outcome =
            await _apiClient.deleteTransaction(token, tx.notionId!);
        // 刪除採冪等語意：200 成功或遠端已封存／不存在皆直接清理本地紀錄，徹底防堵毒丸重試。
        if (outcome == NotionWriteOutcome.succeeded ||
            outcome == NotionWriteOutcome.remoteGoneOrArchived) {
          await _transactionRepository.finalizeRemoteDelete(txId);
          return true;
        }
        return false;
      }
      await _transactionRepository.finalizeRemoteDelete(txId);
      return true;
    }

    if (tx.notionId == null || tx.notionId!.isEmpty) {
      return _createRemoteAndMarkSynced(
        token: token,
        dbId: dbId,
        tx: tx,
        txId: txId,
        categoryName: categoryName,
      );
    }

    final outcome = await _apiClient.updateTransaction(
      token,
      tx.notionId!,
      tx,
      categoryName,
    );
    switch (outcome) {
      case NotionWriteOutcome.succeeded:
        await _transactionRepository.markUpdatedOnRemote(
          id: txId,
          expectedSyncVersion: tx.syncVersion,
        );
        return true;
      case NotionWriteOutcome.remoteGoneOrArchived:
        // 遠端頁面已遭外部封存或刪除：自動重建新頁並重新綁定 notionId，避免永久卡死 400。
        return _createRemoteAndMarkSynced(
          token: token,
          dbId: dbId,
          tx: tx,
          txId: txId,
          categoryName: categoryName,
        );
      case NotionWriteOutcome.transientFailure:
        return false;
    }
  }

  Future<bool> _createRemoteAndMarkSynced({
    required String token,
    required String dbId,
    required TransactionModel tx,
    required int txId,
    required String? categoryName,
  }) async {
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
      if (tx.syncStatus == SyncStatus.pendingUpdate) {
        await _transactionRepository.markUpdatedOnRemote(
          id: txId,
          expectedSyncVersion: tx.syncVersion,
        );
      }
      return true;
    }
    return false;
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
