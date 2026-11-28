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
    final batch = db.batch();
    for (final entry in txIdToCategoryId.entries) {
      final updateData = <String, dynamic>{
        'categoryId': entry.value,
      };
      if (markPendingSync) {
        updateData['syncStatus'] = SyncStatus.pendingUpdate.name;
      }
      batch.update(
        'transactions',
        updateData,
        where: 'id = ?',
        whereArgs: [entry.key],
      );
    }
    await batch.commit(noResult: true);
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

  Future<List<TransactionModel>> getPendingTransactions() async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'transactions',
      where: 'syncStatus != ?',
      whereArgs: [SyncStatus.synced.name],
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

  Future<int> updateTransaction(TransactionModel transaction) async {
    final db = await _dbHelper.database;
    return await db.update('transactions', transaction.toMap(), where: 'id = ?', whereArgs: [transaction.id]);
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
