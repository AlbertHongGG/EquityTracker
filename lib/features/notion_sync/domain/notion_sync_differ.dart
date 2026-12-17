import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_remote_record.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

/// 差異比對後產出的精確同步執行計畫。
class NotionSyncPlan {
  final List<TransactionModel> toCreateRemote;
  final List<TransactionModel> toUpdateRemote;
  final List<TransactionModel> toDeleteRemote;
  final List<TransactionModel> toFinalizeDeleteLocal;
  final List<TransactionModel> toMarkSyncedLocal;
  final List<TransactionModel> toUpsertLocal;
  final int skippedCount;

  const NotionSyncPlan({
    this.toCreateRemote = const [],
    this.toUpdateRemote = const [],
    this.toDeleteRemote = const [],
    this.toFinalizeDeleteLocal = const [],
    this.toMarkSyncedLocal = const [],
    this.toUpsertLocal = const [],
    this.skippedCount = 0,
  });

  int get totalRemoteOperations =>
      toCreateRemote.length + toUpdateRemote.length + toDeleteRemote.length;

  bool get isEmpty =>
      totalRemoteOperations == 0 &&
      toFinalizeDeleteLocal.isEmpty &&
      toMarkSyncedLocal.isEmpty &&
      toUpsertLocal.isEmpty;
}

/// 純函式雙向同步差異比對引擎（零 I/O）。
class NotionSyncDiffer {
  NotionSyncDiffer._();

  /// 全量對帳計畫（用於 `Re-sync All`）：比對本地全庫與遠端全庫，跳過完全一致項目。
  static NotionSyncPlan planReconcile({
    required List<TransactionModel> localTransactions,
    required List<NotionRemoteRecord> remoteRecords,
    DateTime? lastSyncTime,
  }) {
    final toCreateRemote = <TransactionModel>[];
    final toUpdateRemote = <TransactionModel>[];
    final toDeleteRemote = <TransactionModel>[];
    final toFinalizeDeleteLocal = <TransactionModel>[];
    final toMarkSyncedLocal = <TransactionModel>[];
    final toUpsertLocal = <TransactionModel>[];
    var skippedCount = 0;

    final remoteById = <String, NotionRemoteRecord>{
      for (final r in remoteRecords)
        if (r.transaction.notionId != null && r.transaction.notionId!.isNotEmpty)
          r.transaction.notionId!: r,
    };
    final matchedRemoteIds = <String>{};

    for (final local in localTransactions) {
      if (local.syncStatus == SyncStatus.pendingDelete) {
        final notionId = local.notionId;
        if (notionId != null &&
            notionId.isNotEmpty &&
            remoteById.containsKey(notionId)) {
          toDeleteRemote.add(local);
          matchedRemoteIds.add(notionId);
        } else {
          // 遠端已不存在／已封存，直接本地清理，零無意義 API 請求。
          toFinalizeDeleteLocal.add(local);
        }
        continue;
      }

      final notionId = local.notionId;
      if (notionId == null || notionId.isEmpty) {
        toCreateRemote.add(local);
        continue;
      }

      final remote = remoteById[notionId];
      if (remote == null) {
        // 遠端已找不到對應頁面（可能被外部刪除或未建立），重新建頁補齊。
        toCreateRemote.add(local);
        continue;
      }

      matchedRemoteIds.add(notionId);
      final isEquivalent = !remote.hasSchemaGaps &&
          areContentsEquivalent(local, remote.transaction);

      if (isEquivalent) {
        if (local.syncStatus != SyncStatus.synced) {
          toMarkSyncedLocal.add(local);
        } else {
          skippedCount++;
        }
        continue;
      }

      if (local.syncStatus == SyncStatus.pendingUpdate) {
        toUpdateRemote.add(local);
      } else if (remote.hasSchemaGaps) {
        // 遠端缺欄位（如舊交易缺 交易類型/幣別/備註 或換匯缺 類別），以本地補齊遠端。
        toUpdateRemote.add(local);
      } else if (_isRemoteNewer(remote.lastEditedTime, lastSyncTime)) {
        toUpsertLocal.add(remote.transaction);
      } else {
        toUpdateRemote.add(local);
      }
    }

    for (final remote in remoteRecords) {
      final id = remote.transaction.notionId;
      if (id == null || id.isEmpty || matchedRemoteIds.contains(id)) continue;
      toUpsertLocal.add(remote.transaction);
    }

    return NotionSyncPlan(
      toCreateRemote: toCreateRemote,
      toUpdateRemote: toUpdateRemote,
      toDeleteRemote: toDeleteRemote,
      toFinalizeDeleteLocal: toFinalizeDeleteLocal,
      toMarkSyncedLocal: toMarkSyncedLocal,
      toUpsertLocal: toUpsertLocal,
      skippedCount: skippedCount,
    );
  }

  /// 增量拉取過濾（用於一般 `syncFromNotion`）：排除與本地內容完全一致的遠端迴音，
  /// 以及本地仍有未推送修改的項目。
  static List<TransactionModel> filterIncrementalPull({
    required List<TransactionModel> localTransactions,
    required List<NotionRemoteRecord> remoteRecords,
  }) {
    final localByNotionId = <String, TransactionModel>{
      for (final t in localTransactions)
        if (t.notionId != null && t.notionId!.isNotEmpty) t.notionId!: t,
    };

    final updates = <TransactionModel>[];
    for (final remote in remoteRecords) {
      final notionId = remote.transaction.notionId;
      if (notionId == null || notionId.isEmpty) continue;

      final local = localByNotionId[notionId];
      if (local == null) {
        updates.add(remote.transaction);
        continue;
      }

      if (local.syncStatus != SyncStatus.synced) {
        continue;
      }

      if (!areContentsEquivalent(local, remote.transaction)) {
        updates.add(remote.transaction);
      }
    }
    return updates;
  }

  /// 比對本地與遠端的 9 個同步欄位內容是否語意一致（Notion 時間精確度至分鐘）。
  static bool areContentsEquivalent(TransactionModel a, TransactionModel b) {
    final titleA = (a.title?.trim().isNotEmpty ?? false)
        ? a.title!.trim()
        : 'Transaction';
    final titleB = (b.title?.trim().isNotEmpty ?? false)
        ? b.title!.trim()
        : 'Transaction';
    if (titleA != titleB) return false;
    if (a.type != b.type) return false;
    if (a.money != b.money) return false;
    if (a.exchangeDetail?.received != b.exchangeDetail?.received) return false;
    if (!a.isExchange && a.categoryId != b.categoryId) return false;

    final noteA = a.note?.trim() ?? '';
    final noteB = b.note?.trim() ?? '';
    if (noteA != noteB) return false;

    final utcA = a.date.toUtc();
    final utcB = b.date.toUtc();
    return utcA.year == utcB.year &&
        utcA.month == utcB.month &&
        utcA.day == utcB.day &&
        utcA.hour == utcB.hour &&
        utcA.minute == utcB.minute;
  }

  static bool _isRemoteNewer(
    DateTime? remoteEdited,
    DateTime? lastSyncTime,
  ) {
    if (remoteEdited == null || lastSyncTime == null) return false;
    return remoteEdited.toUtc().isAfter(lastSyncTime.toUtc());
  }
}
