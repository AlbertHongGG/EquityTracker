import 'package:sqflite/sqflite.dart';
import 'package:equity_tracker/core/database/database_helper.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/recurring_transaction_model.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';

import 'package:equity_tracker/core/enums/sync_status.dart';

class TransactionRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<TransactionModel?> getTransactionById(int id) async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'transactions',
      where: 'id = ? AND syncStatus != ?',
      whereArgs: [id, SyncStatus.pendingDelete.name],
    );
    if (maps.isEmpty) return null;
    return TransactionModel.fromMap(maps.first);
  }

  Future<List<TransactionModel>> getAllTransactions() async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'transactions',
      where: 'syncStatus != ?',
      whereArgs: [SyncStatus.pendingDelete.name],
      orderBy: 'date DESC, id DESC',
    );
    return List.generate(maps.length, (i) => TransactionModel.fromMap(maps[i]));
  }

  Future<List<TransactionModel>> getTransactionsByDateRange(DateTime start, DateTime end) async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'transactions',
      where: 'date >= ? AND date <= ? AND syncStatus != ?',
      whereArgs: [start.toIso8601String(), end.toIso8601String(), SyncStatus.pendingDelete.name],
      orderBy: 'date DESC, id DESC',
    );
    return List.generate(maps.length, (i) => TransactionModel.fromMap(maps[i]));
  }

  Future<List<TransactionModel>> getTransactionsByMonth(DateTime month) async {
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 0, 23, 59, 59);
    return getTransactionsByDateRange(start, end);
  }

  Future<List<TransactionModel>> getTransactionsByCategoryId(String categoryId) async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'transactions',
      where: 'categoryId = ? AND syncStatus != ?',
      whereArgs: [categoryId, SyncStatus.pendingDelete.name],
      orderBy: 'date DESC, id DESC',
    );
    return List.generate(maps.length, (i) => TransactionModel.fromMap(maps[i]));
  }

  /// 依多維度條件查詢交易清單（自動排除 pendingDelete 項目）
  Future<List<TransactionModel>> queryTransactions({
    DateTime? startDate,
    DateTime? endDate,
    List<String> categoryIds = const [],
    int? minAmount,
    int? maxAmount,
    String? keyword,
    TransactionType? type,
  }) async {
    final db = await _dbHelper.database;
    final whereClauses = <String>['syncStatus != ?'];
    final whereArgs = <Object?>[SyncStatus.pendingDelete.name];

    if (startDate != null) {
      whereClauses.add('date >= ?');
      whereArgs.add(startDate.toIso8601String());
    }
    if (endDate != null) {
      whereClauses.add('date <= ?');
      whereArgs.add(endDate.toIso8601String());
    }
    if (categoryIds.isNotEmpty) {
      final placeholders = List.filled(categoryIds.length, '?').join(',');
      whereClauses.add('categoryId IN ($placeholders)');
      whereArgs.addAll(categoryIds);
    }
    if (minAmount != null) {
      whereClauses.add('amount >= ?');
      whereArgs.add(minAmount);
    }
    if (maxAmount != null) {
      whereClauses.add('amount <= ?');
      whereArgs.add(maxAmount);
    }
    if (keyword != null && keyword.trim().isNotEmpty) {
      final pattern = '%${keyword.trim()}%';
      whereClauses.add('(title LIKE ? OR note LIKE ?)');
      whereArgs.addAll([pattern, pattern]);
    }
    if (type != null) {
      whereClauses.add('type = ?');
      whereArgs.add(type.name);
    }

    final List<Map<String, dynamic>> maps = await db.query(
      'transactions',
      where: whereClauses.join(' AND '),
      whereArgs: whereArgs,
      orderBy: 'date DESC, id DESC',
    );
    return List.generate(maps.length, (i) => TransactionModel.fromMap(maps[i]));
  }

  /// 原子性批次刪除交易（支援 SQLite 參數分批與 Notion 軟刪除語意）
  Future<void> batchDeleteTransactions(
    List<int> ids, {
    required bool isNotionSyncEnabled,
  }) async {
    final uniqueIds = ids.toSet().toList();
    if (uniqueIds.isEmpty) return;

    final db = await _dbHelper.database;
    const chunkSize = 900;

    await db.transaction((txn) async {
      for (var i = 0; i < uniqueIds.length; i += chunkSize) {
        final end = (i + chunkSize > uniqueIds.length)
            ? uniqueIds.length
            : i + chunkSize;
        final chunk = uniqueIds.sublist(i, end);
        final placeholders = List.filled(chunk.length, '?').join(',');

        if (isNotionSyncEnabled) {
          // 已同步至 Notion 的交易改標記為 pendingDelete 等待遠端同步刪除
          await txn.update(
            'transactions',
            {'syncStatus': SyncStatus.pendingDelete.name},
            where: 'id IN ($placeholders) AND notionId IS NOT NULL AND notionId != ""',
            whereArgs: chunk,
          );
          // 尚未同步至 Notion 的交易直接硬刪除
          await txn.delete(
            'transactions',
            where: 'id IN ($placeholders) AND (notionId IS NULL OR notionId = "")',
            whereArgs: chunk,
          );
        } else {
          await txn.delete(
            'transactions',
            where: 'id IN ($placeholders)',
            whereArgs: chunk,
          );
        }
      }
    });
  }

  Future<void> batchUpdateTransactionsCategory(
    Map<int, String> txIdToCategoryId, {
    required bool markPendingSync,
  }) async {
    if (txIdToCategoryId.isEmpty) return;
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      for (final entry in txIdToCategoryId.entries) {
        if (markPendingSync) {
          // 保留尚未上雲的 pendingCreate 狀態，避免誤改為 pendingUpdate
          await txn.rawUpdate(
            '''
            UPDATE transactions
            SET categoryId = ?,
                syncVersion = syncVersion + 1,
                syncStatus = CASE
                  WHEN syncStatus = ? THEN ?
                  ELSE ?
                END
            WHERE id = ? AND syncStatus != ?
            ''',
            [
              entry.value,
              SyncStatus.pendingCreate.name,
              SyncStatus.pendingCreate.name,
              SyncStatus.pendingUpdate.name,
              entry.key,
              SyncStatus.pendingDelete.name,
            ],
          );
        } else {
          await txn.rawUpdate(
            'UPDATE transactions SET categoryId = ?, syncVersion = syncVersion + 1 WHERE id = ? AND syncStatus != ?',
            [entry.value, entry.key, SyncStatus.pendingDelete.name],
          );
        }
      }
    });
  }

  /// 原子性批次更新交易標題（保留 pendingCreate 狀態並遞增 syncVersion）
  Future<void> batchUpdateTransactionsTitle(
    Map<int, String> txIdToNewTitle, {
    required bool markPendingSync,
  }) async {
    if (txIdToNewTitle.isEmpty) return;
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      for (final entry in txIdToNewTitle.entries) {
        if (markPendingSync) {
          await txn.rawUpdate(
            '''
            UPDATE transactions
            SET title = ?,
                syncVersion = syncVersion + 1,
                syncStatus = CASE
                  WHEN syncStatus = ? THEN ?
                  ELSE ?
                END
            WHERE id = ? AND syncStatus != ?
            ''',
            [
              entry.value,
              SyncStatus.pendingCreate.name,
              SyncStatus.pendingCreate.name,
              SyncStatus.pendingUpdate.name,
              entry.key,
              SyncStatus.pendingDelete.name,
            ],
          );
        } else {
          await txn.rawUpdate(
            'UPDATE transactions SET title = ?, syncVersion = syncVersion + 1 WHERE id = ? AND syncStatus != ?',
            [entry.value, entry.key, SyncStatus.pendingDelete.name],
          );
        }
      }
    });
  }

  Future<int> getTotalAmountByType(TransactionType type) async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> result = await db.rawQuery(
      "SELECT SUM(amount) as total FROM transactions WHERE type = ? AND syncStatus != ?",
      [type.name, SyncStatus.pendingDelete.name]
    );
    if (result.isNotEmpty && result.first['total'] != null) {
      return (result.first['total'] as num).toInt();
    }
    return 0;
  }

  Future<int> insertTransaction(TransactionModel transaction) async {
    final db = await _dbHelper.database;
    return await db.insert('transactions', transaction.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// 單一 ACID 交易批次寫入多筆帳務，統一處理 Notion 同步狀態並回傳含真實 ID 之實體清單
  Future<List<TransactionModel>> batchInsertTransactions(
    List<TransactionModel> transactions, {
    required bool isNotionSyncEnabled,
  }) async {
    if (transactions.isEmpty) return const [];
    final db = await _dbHelper.database;
    final targetStatus =
        isNotionSyncEnabled ? SyncStatus.pendingCreate : SyncStatus.synced;

    return await db.transaction((txn) async {
      final inserted = <TransactionModel>[];
      for (final tx in transactions) {
        final toInsert = tx.copyWith(
          syncStatus: targetStatus,
          syncVersion: 0,
        );
        final id = await txn.insert(
          'transactions',
          toInsert.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        inserted.add(toInsert.copyWith(id: id));
      }
      return inserted;
    });
  }

  Future<List<TransactionModel>> getPendingTransactions() async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'transactions',
      where: 'syncStatus != ?',
      whereArgs: [SyncStatus.synced.name],
      orderBy: 'id ASC',
    );
    return List.generate(maps.length, (i) => TransactionModel.fromMap(maps[i]));
  }

  Future<TransactionModel?> getTransactionByNotionId(String notionId) async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'transactions',
      where: 'notionId = ?',
      whereArgs: [notionId],
    );
    if (maps.isEmpty) return null;
    return TransactionModel.fromMap(maps.first);
  }

  Future<List<TransactionModel>> getTransactionsWithoutNotionId() async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'transactions',
      where: 'notionId IS NULL OR notionId = ""',
    );
    return List.generate(maps.length, (i) => TransactionModel.fromMap(maps[i]));
  }

  /// 更新使用者編輯之業務欄位，原子遞增 syncVersion 並保護尚未上雲的 pendingCreate 狀態
  Future<int> updateTransaction(
    TransactionModel transaction, {
    required bool isNotionSyncEnabled,
  }) async {
    if (transaction.id == null) return 0;
    final db = await _dbHelper.database;
    final merchantMap = transaction.merchantInfo.toMap();

    if (isNotionSyncEnabled) {
      return await db.rawUpdate(
        '''
        UPDATE transactions
        SET title = ?,
            type = ?,
            amount = ?,
            categoryId = ?,
            date = ?,
            note = ?,
            merchantName = ?,
            taxId = ?,
            address = ?,
            syncVersion = syncVersion + 1,
            syncStatus = CASE
              WHEN syncStatus = ? THEN ?
              ELSE ?
            END
        WHERE id = ? AND syncStatus != ?
        ''',
        [
          transaction.title,
          transaction.type.name,
          transaction.amount,
          transaction.categoryId,
          transaction.date.toIso8601String(),
          transaction.note,
          merchantMap['merchantName'],
          merchantMap['taxId'],
          merchantMap['address'],
          SyncStatus.pendingCreate.name,
          SyncStatus.pendingCreate.name,
          SyncStatus.pendingUpdate.name,
          transaction.id,
          SyncStatus.pendingDelete.name,
        ],
      );
    }

    return await db.rawUpdate(
      '''
      UPDATE transactions
      SET title = ?,
          type = ?,
          amount = ?,
          categoryId = ?,
          date = ?,
          note = ?,
          merchantName = ?,
          taxId = ?,
          address = ?,
          syncVersion = syncVersion + 1
      WHERE id = ? AND syncStatus != ?
      ''',
      [
        transaction.title,
        transaction.type.name,
        transaction.amount,
        transaction.categoryId,
        transaction.date.toIso8601String(),
        transaction.note,
        merchantMap['merchantName'],
        merchantMap['taxId'],
        merchantMap['address'],
        transaction.id,
        SyncStatus.pendingDelete.name,
      ],
    );
  }

  /// 原子性標記遠端建立成功：寫入 notionId，僅於狀態未在途變更時轉為 synced
  Future<int> markCreatedOnRemote({
    required int id,
    required String notionId,
  }) async {
    final db = await _dbHelper.database;
    return await db.rawUpdate(
      '''
      UPDATE transactions
      SET notionId = ?,
          syncStatus = CASE
            WHEN syncStatus = ? THEN ?
            ELSE syncStatus
          END
      WHERE id = ?
      ''',
      [
        notionId,
        SyncStatus.pendingCreate.name,
        SyncStatus.synced.name,
        id,
      ],
    );
  }

  /// 原子性標記遠端更新成功（樂觀鎖）：僅於 syncVersion 相符時轉為 synced，防止 Lost Update
  Future<int> markUpdatedOnRemote({
    required int id,
    required int expectedSyncVersion,
  }) async {
    final db = await _dbHelper.database;
    return await db.rawUpdate(
      '''
      UPDATE transactions
      SET syncStatus = ?
      WHERE id = ? AND syncStatus = ? AND syncVersion = ?
      ''',
      [
        SyncStatus.synced.name,
        id,
        SyncStatus.pendingUpdate.name,
        expectedSyncVersion,
      ],
    );
  }

  /// 原子性完成遠端刪除後的本地清除
  Future<int> finalizeRemoteDelete(int id) async {
    final db = await _dbHelper.database;
    return await db.delete(
      'transactions',
      where: 'id = ? AND syncStatus = ?',
      whereArgs: [id, SyncStatus.pendingDelete.name],
    );
  }

  /// 首次連線 Notion 時，原子標記所有尚未綁定 notionId 且為 synced 的本地交易待上傳
  Future<int> markUnsyncedAsPendingCreate() async {
    final db = await _dbHelper.database;
    return await db.rawUpdate(
      '''
      UPDATE transactions
      SET syncStatus = ?
      WHERE (notionId IS NULL OR notionId = '') AND syncStatus = ?
      ''',
      [SyncStatus.pendingCreate.name, SyncStatus.synced.name],
    );
  }

  Future<int> deleteTransaction(int id) async {
    final db = await _dbHelper.database;
    return await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearAllTransactions() async {
    final db = await _dbHelper.database;
    await db.delete('transactions');
  }

  /// Bulk upsert transactions using SQLite Batch for maximum performance.
  /// Returns a list of newly inserted SQLite IDs.
  Future<List<int>> batchUpsertTransactions(List<TransactionModel> transactions) async {
    if (transactions.isEmpty) return [];

    final db = await _dbHelper.database;
    
    // First, fetch all existing notionIds locally to do an in-memory diff
    final existingMaps = await db.query(
      'transactions',
      columns: ['id', 'notionId'],
      where: 'notionId IS NOT NULL AND notionId != ""',
    );
    
    final existingNotionIds = <String, int>{};
    for (final row in existingMaps) {
      if (row['notionId'] != null) {
        existingNotionIds[row['notionId'] as String] = row['id'] as int;
      }
    }

    final batch = db.batch();
    final List<String> newlyInsertedNotionIds = [];

    for (final tx in transactions) {
      if (tx.notionId == null || tx.notionId!.isEmpty) continue;
      
      final existingLocalId = existingNotionIds[tx.notionId!];
      
      if (existingLocalId != null) {
        final updated = tx.copyWith(
          id: existingLocalId,
          syncStatus: SyncStatus.synced,
        );
        batch.update(
          'transactions',
          updated.toMap(),
          where: 'id = ?',
          whereArgs: [existingLocalId],
        );
      } else {
        final toInsert = tx.copyWith(syncStatus: SyncStatus.synced);
        batch.insert(
          'transactions', 
          toInsert.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        newlyInsertedNotionIds.add(tx.notionId!);
      }
    }

    await batch.commit(noResult: true);

    // Fetch the auto-generated IDs for the newly inserted records
    if (newlyInsertedNotionIds.isEmpty) return [];

    // SQLite has a limit on variables in IN clause (usually 999), so chunk it if necessary
    final List<int> insertedIds = [];
    final chunkSize = 900;
    for (var i = 0; i < newlyInsertedNotionIds.length; i += chunkSize) {
      final chunk = newlyInsertedNotionIds.sublist(
        i, 
        i + chunkSize > newlyInsertedNotionIds.length ? newlyInsertedNotionIds.length : i + chunkSize
      );
      final placeholders = List.filled(chunk.length, '?').join(',');
      final maps = await db.query(
        'transactions',
        columns: ['id'],
        where: 'notionId IN ($placeholders)',
        whereArgs: chunk,
      );
      insertedIds.addAll(maps.map((m) => m['id'] as int));
    }

    return insertedIds;
  }

  Future<void> reassignCategoryModel(String oldCategoryId, String newCategoryId) async {
    final db = await _dbHelper.database;
    await db.update(
      'transactions',
      {'categoryId': newCategoryId},
      where: 'categoryId = ?',
      whereArgs: [oldCategoryId],
    );
  }

  Future<List<String>> getRecentTitles({int limit = 100}) async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'transactions',
      columns: ['title'],
      orderBy: 'id DESC',
      limit: limit,
    );
    return maps.map((m) => m['title'] as String).where((t) => t.isNotEmpty).toSet().toList();
  }

  Future<List<String>> searchFrequentTitles(String query, {int limit = 10}) async {
    final db = await _dbHelper.database;
    final String safeQuery = query.trim();

    if (safeQuery.isEmpty) {
      // 如果查詢字串為空，回傳全域最常記帳的前 N 筆標題
      final List<Map<String, dynamic>> maps = await db.rawQuery(
        "SELECT title, COUNT(title) as count FROM transactions WHERE title IS NOT NULL AND title != '' GROUP BY title ORDER BY count DESC LIMIT ?",
        [limit]
      );
      return maps.map((m) => m['title'] as String).toList();
    } else {
      // 若有查詢字串，則全域搜索包含該字串的標題，並依頻率排序
      final List<Map<String, dynamic>> maps = await db.rawQuery(
        "SELECT title, COUNT(title) as count FROM transactions WHERE title IS NOT NULL AND title != '' AND title LIKE ? GROUP BY title ORDER BY count DESC LIMIT ?",
        ['%$safeQuery%', limit]
      );
      return maps.map((m) => m['title'] as String).toList();
    }
  }

  Future<List<RecurringTransactionModel>> getAllRecurringTransactions() async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query('recurring_transactions', orderBy: 'id DESC');
    return List.generate(maps.length, (i) => RecurringTransactionModel.fromMap(maps[i]));
  }

  Future<List<RecurringTransactionModel>> getEnabledRecurringTransactions() async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query('recurring_transactions', where: 'isEnabled = ?', whereArgs: [1]);
    return List.generate(maps.length, (i) => RecurringTransactionModel.fromMap(maps[i]));
  }

  Future<int> insertRecurringTransaction(RecurringTransactionModel transaction) async {
    final db = await _dbHelper.database;
    return await db.insert('recurring_transactions', transaction.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> updateRecurringTransaction(RecurringTransactionModel transaction) async {
    final db = await _dbHelper.database;
    return await db.update('recurring_transactions', transaction.toMap(), where: 'id = ?', whereArgs: [transaction.id]);
  }

  Future<int> deleteRecurringTransaction(int id) async {
    final db = await _dbHelper.database;
    return await db.delete('recurring_transactions', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearAllRecurringTransactions() async {
    final db = await _dbHelper.database;
    await db.delete('recurring_transactions');
  }
}
