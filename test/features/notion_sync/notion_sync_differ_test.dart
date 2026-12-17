import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_remote_record.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_sync_differ.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

void main() {
  TransactionModel makeExpense({
    int id = 1,
    String? notionId = 'page_1',
    String title = '午餐',
    int minor = 120,
    String? note = '便當',
    SyncStatus status = SyncStatus.synced,
    DateTime? date,
  }) {
    return TransactionModel.expense(
      id: id,
      notionId: notionId,
      title: title,
      money: Money(minorUnits: minor, currencyCode: 'TWD'),
      categoryId: 'cat_food',
      date: date ?? DateTime(2026, 12, 5, 12, 30, 45),
      note: note,
      syncStatus: status,
    );
  }

  group('NotionSyncDiffer', () {
    test('skips identical records without issuing remote updates', () {
      final local = makeExpense();
      final remote = NotionRemoteRecord(
        transaction: makeExpense(
          id: 99,
          // Notion timestamps truncate seconds.
          date: DateTime(2026, 12, 5, 12, 30, 0),
        ),
        lastEditedTime: DateTime.utc(2026, 12, 5, 4, 0),
        hasSchemaGaps: false,
      );

      final plan = NotionSyncDiffer.planReconcile(
        localTransactions: [local],
        remoteRecords: [remote],
        lastSyncTime: DateTime.utc(2026, 12, 5, 5, 0),
      );

      expect(plan.isEmpty, isTrue);
      expect(plan.skippedCount, 1);
    });

    test('queues remote update when remote has schema gaps even if fields match', () {
      final local = makeExpense();
      final remote = NotionRemoteRecord(
        transaction: makeExpense(),
        hasSchemaGaps: true,
      );

      final plan = NotionSyncDiffer.planReconcile(
        localTransactions: [local],
        remoteRecords: [remote],
      );

      expect(plan.toUpdateRemote, [local]);
      expect(plan.toUpsertLocal, isEmpty);
    });

    test('pulls remote update when remote edited after lastSyncTime and local is synced', () {
      final local = makeExpense(note: '舊備註');
      final remote = NotionRemoteRecord(
        transaction: makeExpense(note: '網頁端新備註'),
        lastEditedTime: DateTime.utc(2026, 12, 5, 8, 0),
      );

      final plan = NotionSyncDiffer.planReconcile(
        localTransactions: [local],
        remoteRecords: [remote],
        lastSyncTime: DateTime.utc(2026, 12, 5, 6, 0),
      );

      expect(plan.toUpsertLocal.length, 1);
      expect(plan.toUpsertLocal.first.note, '網頁端新備註');
      expect(plan.toUpdateRemote, isEmpty);
    });

    test('filterIncrementalPull drops echo updates and preserves local pendingUpdate', () {
      final syncedEchoLocal = makeExpense(id: 1, notionId: 'p1');
      final dirtyLocal = makeExpense(
        id: 2,
        notionId: 'p2',
        title: '本地剛改',
        status: SyncStatus.pendingUpdate,
      );

      final filtered = NotionSyncDiffer.filterIncrementalPull(
        localTransactions: [syncedEchoLocal, dirtyLocal],
        remoteRecords: [
          NotionRemoteRecord(transaction: makeExpense(notionId: 'p1')),
          NotionRemoteRecord(
            transaction: makeExpense(notionId: 'p2', title: '遠端舊值'),
          ),
          NotionRemoteRecord(
            transaction: makeExpense(notionId: 'p3', title: '遠端新增'),
          ),
        ],
      );

      expect(filtered.map((t) => t.notionId).toList(), ['p3']);
    });

    test('planReconcile routes missing-on-remote pendingDelete to local finalize with 0 remote calls', () {
      final stillOnRemote = makeExpense(
        id: 1,
        notionId: 'page_alive',
        status: SyncStatus.pendingDelete,
      );
      final alreadyArchivedOnRemote = makeExpense(
        id: 2,
        notionId: 'page_gone',
        status: SyncStatus.pendingDelete,
      );

      final plan = NotionSyncDiffer.planReconcile(
        localTransactions: [stillOnRemote, alreadyArchivedOnRemote],
        remoteRecords: [
          NotionRemoteRecord(transaction: makeExpense(notionId: 'page_alive')),
        ],
      );

      expect(plan.toDeleteRemote, [stillOnRemote]);
      expect(plan.toFinalizeDeleteLocal, [alreadyArchivedOnRemote]);
      expect(plan.toUpsertLocal, isEmpty);
    });
  });
}
