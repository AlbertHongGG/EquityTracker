import 'dart:async';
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
import 'package:equity_tracker/features/notion_sync/domain/sync_state_repository.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

/// Notion 雙向同步協調服務（Single-Flight 序列化佇列 + Dirty Coalescing）
///
/// 設計原則：
/// 1. 不持有 Riverpod Ref，所有依賴皆透過建構子明確注入，確保 100% 可獨立單元測試。
/// 2. 任意時刻僅允許單一同步迴圈執行；期間湧入的所有推播或同步請求會自動合併，
///    於當輪結束後接續執行，徹底杜絕併發重入造成的重複建帳。
/// 3. 回寫本地狀態時一律採用原子性局部欄位更新（搭配 syncVersion 樂觀鎖），
///    杜絕過期快照覆寫（Lost Update）。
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

  Future<void>? _activeLoop;
  bool _pendingPush = false;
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
  })  : _syncStateRepository = syncStateRepository,
        _apiClient = apiClient,
        _transactionRepository = transactionRepository,
        _categoryRepository = categoryRepository,
        _readConfig = readConfig,
        _onTransactionsSynced = onTransactionsSynced,
        _onSyncStart = onSyncStart,
        _onSyncProgress = onSyncProgress,
        _onSyncStop = onSyncStop,
        _now = nowProvider ?? DateTime.now;

  /// 非同步排程一次靜默推播（Fire-and-Forget）。
  /// 若目前已有同步在執行，會自動合併為下一輪單次收尾推播，不會併發重入。
  void schedulePush() {
    unawaited(pushPendingChanges(silent: true));
  }

  /// 將所有待同步的本地變更推播至 Notion（受 Single-Flight 序列化保護）。
  Future<void> pushPendingChanges({bool silent = false}) {
    _pendingPush = true;
    return _ensureLoopRunning();
  }

  /// 執行完整雙向同步：先推播本地待同步變更，再依 UTC 游標增量拉取遠端資料。
  Future<void> syncFromNotion({bool silent = false}) {
    _pendingFullSync = true;
    if (!silent) {
      _pendingFullSyncSilent = false;
    }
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
      while (_pendingFullSync || _pendingPush) {
        if (_pendingFullSync) {
          final silent = _pendingFullSyncSilent;
          _pendingFullSync = false;
          _pendingFullSyncSilent = true;
          // 完整同步開頭即包含推播階段，合併消耗本次 _pendingPush
          _pendingPush = false;
          await _executeFullSync(silent: silent);
        } else if (_pendingPush) {
          _pendingPush = false;
          await _executePush();
        }
      }
    } finally {
      _activeLoop = null;
    }
  }

  Future<void> _executeFullSync({required bool silent}) async {
    final config = _readConfig();
    if (!_isConfigReady(config)) return;

    if (!silent) _onSyncStart?.call('Pushing local changes...');

    await _executePush();

    try {
      if (!silent) {
        _onSyncProgress?.call('Fetching transactions from Notion...', 0.2);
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
            final double networkProgress =
                0.2 + (0.3 * (fetchedCount / 2000).clamp(0.0, 1.0));
            _onSyncProgress?.call(
              'Downloading data... ($fetchedCount items)',
              networkProgress,
            );
          }
        },
      );

      if (transactions.isEmpty) {
        if (!silent) _onSyncStop?.call('Sync Complete');
        return;
      }

      if (!silent) {
        _onSyncProgress?.call('Writing data to local database...', 0.6);
      }

      final List<int> insertedIds =
          await _transactionRepository.batchUpsertTransactions(transactions);

      if (!silent) _onSyncProgress?.call('Finalizing sync...', 0.9);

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

  Future<void> _executePush() async {
    final config = _readConfig();
    if (!_isConfigReady(config)) return;

    final pending = await _transactionRepository.getPendingTransactions();
    if (pending.isEmpty) return;

    try {
      final categories = await _categoryRepository.getCategories();
      if (categories.isEmpty) return;

      bool dataChanged = false;
      final token = config.token.trim();
      final dbId = config.dbId.trim();

      for (final tx in pending) {
        final txId = tx.id;
        if (txId == null) continue;

        final String? categoryName = tx.isExchange
            ? null
            : categories
                .firstWhere(
                  (c) => c.id == tx.categoryId,
                  orElse: () => categories.first,
                )
                .name;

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
              dataChanged = true;
            }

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
                dataChanged = true;
              }
            } else {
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
                dataChanged = true;
              }
            }

          case SyncStatus.pendingDelete:
            if (tx.notionId != null && tx.notionId!.isNotEmpty) {
              final success =
                  await _apiClient.deleteTransaction(token, tx.notionId!);
              if (success) {
                await _transactionRepository.finalizeRemoteDelete(txId);
                dataChanged = true;
              }
            } else {
              await _transactionRepository.finalizeRemoteDelete(txId);
              dataChanged = true;
            }

          case SyncStatus.synced:
            break;
        }
      }

      if (dataChanged) {
        await _onTransactionsSynced();
      }
    } catch (e) {
      debugPrint('Push Error: $e');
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
