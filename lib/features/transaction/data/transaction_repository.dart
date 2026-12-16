import 'package:sqflite/sqflite.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/currency_usage_scope.dart';
import 'package:equity_tracker/core/currency/currency_usage_stat.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/database/database_helper.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/frequent_suggestion_query_builder.dart';
import 'package:equity_tracker/features/transaction/data/recurring_transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_patch.dart';
import 'package:equity_tracker/features/transaction/domain/calculate_currency_overview_usecase.dart';
import 'package:equity_tracker/features/transaction/domain/frequent_suggestion.dart';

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
    final maps = await db.query(
      'transactions',
      where: 'syncStatus != ?',
      whereArgs: [SyncStatus.pendingDelete.name],
      orderBy: 'date DESC, id DESC',
    );
    return maps.map(TransactionModel.fromMap).toList();
  }

  Future<List<TransactionModel>> getTransactionsByDateRange(
    DateTime start,
    DateTime end, {
    String? currencyCode,
  }) async {
    final db = await _dbHelper.database;
    final whereClauses = <String>[
      'date >= ?',
      'date <= ?',
      'syncStatus != ?',
    ];
    final whereArgs = <Object?>[
      start.toIso8601String(),
      end.toIso8601String(),
      SyncStatus.pendingDelete.name,
    ];

    if (currencyCode != null) {
      final code = CurrencyRegistry.of(currencyCode).code;
      whereClauses.add('(currencyCode = ? OR counterCurrencyCode = ?)');
      whereArgs.addAll([code, code]);
    }

    final maps = await db.query(
      'transactions',
      where: whereClauses.join(' AND '),
      whereArgs: whereArgs,
      orderBy: 'date DESC, id DESC',
    );
    return maps.map(TransactionModel.fromMap).toList();
  }

  Future<List<TransactionModel>> getTransactionsByMonth(
    DateTime month, {
    String? currencyCode,
  }) async {
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 0, 23, 59, 59, 999);
    return getTransactionsByDateRange(start, end, currencyCode: currencyCode);
  }

  /// 跨月份查詢最近的真實換匯紀錄（自動排除 pendingDelete）。
  Future<List<TransactionModel>> getRecentExchanges({int limit = 10}) async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'transactions',
      where: 'type = ? AND syncStatus != ?',
      whereArgs: [
        TransactionType.exchange.name,
        SyncStatus.pendingDelete.name,
      ],
      orderBy: 'date DESC, id DESC',
      limit: limit,
    );
    return maps.map(TransactionModel.fromMap).toList();
  }

  /// 依多維度條件查詢交易清單（自動排除 pendingDelete 項目）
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
    if (currencyCode != null) {
      final code = CurrencyRegistry.of(currencyCode).code;
      whereClauses.add('(currencyCode = ? OR counterCurrencyCode = ?)');
      whereArgs.addAll([code, code]);
    }
    if (minAmountMinor != null) {
      whereClauses.add('amountMinor >= ?');
      whereArgs.add(minAmountMinor);
    }
    if (maxAmountMinor != null) {
      whereClauses.add('amountMinor <= ?');
      whereArgs.add(maxAmountMinor);
    }
    if (keyword != null && keyword.trim().isNotEmpty) {
      final pattern = '%${keyword.trim()}%';
      whereClauses.add('(title LIKE ? OR note LIKE ? OR merchantName LIKE ?)');
      whereArgs.addAll([pattern, pattern, pattern]);
    }
    if (type != null) {
      whereClauses.add('type = ?');
      whereArgs.add(type.name);
    } else if (excludeExchange) {
      whereClauses.add('type != ?');
      whereArgs.add(TransactionType.exchange.name);
    }

    final maps = await db.query(
      'transactions',
      where: whereClauses.join(' AND '),
      whereArgs: whereArgs,
      orderBy: 'date DESC, id DESC',
      limit: limit,
    );
    return maps.map(TransactionModel.fromMap).toList();
  }

  /// 單次 SQL 計算指定幣別的全期持有餘額（含換匯進出）與收支總額（不含換匯）。
  Future<CurrencyTotalSummary> getCurrencyTotalSummary(
    String currencyCode,
  ) async {
    final code = CurrencyRegistry.of(currencyCode).code;
    final db = await _dbHelper.database;
    final result = await db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN type = ? AND currencyCode = ? THEN amountMinor ELSE 0 END), 0) AS totalIncome,
        COALESCE(SUM(CASE WHEN type = ? AND currencyCode = ? THEN amountMinor ELSE 0 END), 0) AS totalExpense,
        COALESCE(SUM(CASE WHEN type = ? AND currencyCode = ? THEN amountMinor ELSE 0 END), 0) AS totalExchangeOut,
        COALESCE(SUM(CASE WHEN type = ? AND counterCurrencyCode = ? THEN counterAmountMinor ELSE 0 END), 0) AS totalExchangeIn
      FROM transactions
      WHERE syncStatus != ?
      ''',
      [
        TransactionType.income.name,
        code,
        TransactionType.expense.name,
        code,
        TransactionType.exchange.name,
        code,
        TransactionType.exchange.name,
        code,
        SyncStatus.pendingDelete.name,
      ],
    );

    if (result.isEmpty) {
      return CurrencyTotalSummary.zero(code);
    }

    final row = result.first;
    final totalIncome = (row['totalIncome'] as num?)?.toInt() ?? 0;
    final totalExpense = (row['totalExpense'] as num?)?.toInt() ?? 0;
    final totalExchangeOut = (row['totalExchangeOut'] as num?)?.toInt() ?? 0;
    final totalExchangeIn = (row['totalExchangeIn'] as num?)?.toInt() ?? 0;
    final totalBalance =
        totalIncome - totalExpense - totalExchangeOut + totalExchangeIn;

    return CurrencyTotalSummary(
      totalBalance: Money(minorUnits: totalBalance, currencyCode: code),
      totalIncome: Money(minorUnits: totalIncome, currencyCode: code),
      totalExpense: Money(minorUnits: totalExpense, currencyCode: code),
    );
  }

  /// 查詢資料庫中所有出現過的幣別代碼（包含換匯兩端），排除 pendingDelete。
  Future<Set<String>> getActiveCurrencyCodes() async {
    final db = await _dbHelper.database;
    final rows = await db.rawQuery(
      '''
      SELECT DISTINCT currencyCode AS code FROM transactions WHERE syncStatus != ?
      UNION
      SELECT DISTINCT counterCurrencyCode AS code FROM transactions
      WHERE counterCurrencyCode IS NOT NULL AND syncStatus != ?
      ''',
      [SyncStatus.pendingDelete.name, SyncStatus.pendingDelete.name],
    );

    final codes = <String>{};
    for (final row in rows) {
      final raw = row['code'] as String?;
      final currency = CurrencyRegistry.tryOf(raw);
      if (currency != null) {
        codes.add(currency.code);
      }
    }
    return codes;
  }

  /// 依場景統計各幣別在帳本中的使用次數與最近使用時間（排除 pendingDelete）。
  Future<List<CurrencyUsageStat>> getCurrencyUsageStats(
    CurrencyUsageScope scope,
  ) async {
    final db = await _dbHelper.database;
    final deletedStatus = SyncStatus.pendingDelete.name;

    final String sql;
    final List<Object?> args;

    switch (scope) {
      case CurrencyUsageScope.bookkeeping:
        sql = '''
          SELECT currencyCode AS code, COUNT(*) AS usageCount, MAX(date) AS lastUsedAt
          FROM transactions
          WHERE type IN (?, ?) AND syncStatus != ?
          GROUP BY currencyCode
        ''';
        args = [
          TransactionType.expense.name,
          TransactionType.income.name,
          deletedStatus,
        ];
      case CurrencyUsageScope.exchangeFrom:
        sql = '''
          SELECT currencyCode AS code, COUNT(*) AS usageCount, MAX(date) AS lastUsedAt
          FROM transactions
          WHERE type = ? AND syncStatus != ?
          GROUP BY currencyCode
        ''';
        args = [TransactionType.exchange.name, deletedStatus];
      case CurrencyUsageScope.exchangeTo:
        sql = '''
          SELECT counterCurrencyCode AS code, COUNT(*) AS usageCount, MAX(date) AS lastUsedAt
          FROM transactions
          WHERE type = ? AND counterCurrencyCode IS NOT NULL AND syncStatus != ?
          GROUP BY counterCurrencyCode
        ''';
        args = [TransactionType.exchange.name, deletedStatus];
    }

    final rows = await db.rawQuery(sql, args);
    final stats = <CurrencyUsageStat>[];
    for (final row in rows) {
      final currency = CurrencyRegistry.tryOf(row['code'] as String?);
      if (currency == null) continue;
      final count = (row['usageCount'] as num?)?.toInt() ?? 0;
      final rawDate = row['lastUsedAt'] as String?;
      stats.add(
        CurrencyUsageStat(
          currencyCode: currency.code,
          usageCount: count,
          lastUsedAt: rawDate != null ? DateTime.tryParse(rawDate) : null,
        ),
      );
    }
    return stats;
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
          await txn.update(
            'transactions',
            {'syncStatus': SyncStatus.pendingDelete.name},
            where:
                'id IN ($placeholders) AND notionId IS NOT NULL AND notionId != ""',
            whereArgs: chunk,
          );
          await txn.delete(
            'transactions',
            where:
                'id IN ($placeholders) AND (notionId IS NULL OR notionId = "")',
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
          await txn.rawUpdate(
            '''
            UPDATE transactions
            SET categoryId = ?,
                syncVersion = syncVersion + 1,
                syncStatus = CASE
                  WHEN syncStatus = ? THEN ?
                  ELSE ?
                END
            WHERE id = ? AND type != ? AND syncStatus != ?
            ''',
            [
              entry.value,
              SyncStatus.pendingCreate.name,
              SyncStatus.pendingCreate.name,
              SyncStatus.pendingUpdate.name,
              entry.key,
              TransactionType.exchange.name,
              SyncStatus.pendingDelete.name,
            ],
          );
        } else {
          await txn.rawUpdate(
            'UPDATE transactions SET categoryId = ?, syncVersion = syncVersion + 1 WHERE id = ? AND type != ? AND syncStatus != ?',
            [
              entry.value,
              entry.key,
              TransactionType.exchange.name,
              SyncStatus.pendingDelete.name,
            ],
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

  /// 單一 ACID 交易批次執行多欄位局部更新，僅異動有指定之欄位，
  /// 原子遞增 syncVersion 並保護尚未上雲的 pendingCreate 狀態。
  Future<void> batchUpdateTransactions(
    List<TransactionPatch> patches, {
    required bool markPendingSync,
  }) async {
    final validPatches = patches.where((p) => p.hasChanges).toList();
    if (validPatches.isEmpty) return;

    for (final patch in validPatches) {
      if (patch.money != null && patch.money!.minorUnits < 0) {
        throw ArgumentError.value(
          patch.money!.minorUnits,
          'money',
          'Transaction amount cannot be negative (id=${patch.transactionId})',
        );
      }
    }

    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      for (final patch in validPatches) {
        final setClauses = <String>[];
        final args = <Object?>[];

        if (patch.title != null) {
          setClauses.add('title = ?');
          args.add(patch.title);
        }
        if (patch.clearNote) {
          setClauses.add('note = ?');
          args.add(null);
        } else if (patch.note != null) {
          setClauses.add('note = ?');
          args.add(patch.note);
        }
        if (patch.money != null) {
          setClauses.add('currencyCode = ?');
          args.add(patch.money!.currencyCode);
          setClauses.add('amountMinor = ?');
          args.add(patch.money!.minorUnits);
        }
        if (patch.categoryId != null) {
          setClauses.add('categoryId = ?');
          args.add(patch.categoryId);
        }
        if (patch.date != null) {
          setClauses.add('date = ?');
          args.add(patch.date!.toIso8601String());
        }

        if (setClauses.isEmpty) continue;

        setClauses.add('syncVersion = syncVersion + 1');
        if (markPendingSync) {
          setClauses.add(
            'syncStatus = CASE WHEN syncStatus = ? THEN ? ELSE ? END',
          );
          args.addAll([
            SyncStatus.pendingCreate.name,
            SyncStatus.pendingCreate.name,
            SyncStatus.pendingUpdate.name,
          ]);
        }

        args.addAll([patch.transactionId, SyncStatus.pendingDelete.name]);

        await txn.rawUpdate(
          'UPDATE transactions SET ${setClauses.join(', ')} WHERE id = ? AND syncStatus != ?',
          args,
        );
      }
    });
  }

  Future<int> insertTransaction(TransactionModel transaction) async {
    final db = await _dbHelper.database;
    return await db.insert(
      'transactions',
      transaction.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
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
    final maps = await db.query(
      'transactions',
      where: 'syncStatus != ?',
      whereArgs: [SyncStatus.synced.name],
      orderBy: 'id ASC',
    );
    return maps.map(TransactionModel.fromMap).toList();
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
    final maps = await db.query(
      'transactions',
      where: 'notionId IS NULL OR notionId = ""',
    );
    return maps.map(TransactionModel.fromMap).toList();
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
            currencyCode = ?,
            amountMinor = ?,
            counterCurrencyCode = ?,
            counterAmountMinor = ?,
            accountId = ?,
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
          transaction.money.currencyCode,
          transaction.money.minorUnits,
          transaction.exchangeDetail?.received.currencyCode,
          transaction.exchangeDetail?.received.minorUnits,
          transaction.accountId,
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
          currencyCode = ?,
          amountMinor = ?,
          counterCurrencyCode = ?,
          counterAmountMinor = ?,
          accountId = ?,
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
        transaction.money.currencyCode,
        transaction.money.minorUnits,
        transaction.exchangeDetail?.received.currencyCode,
        transaction.exchangeDetail?.received.minorUnits,
        transaction.accountId,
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

  Future<int> finalizeRemoteDelete(int id) async {
    final db = await _dbHelper.database;
    return await db.delete(
      'transactions',
      where: 'id = ? AND syncStatus = ?',
      whereArgs: [id, SyncStatus.pendingDelete.name],
    );
  }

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

  /// 查詢資料庫全部交易紀錄（包含待同步與待刪除），供 Notion 全量差異比對使用。
  Future<List<TransactionModel>> getAllTransactionsIncludingDeleted() async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'transactions',
      orderBy: 'date DESC, id DESC',
    );
    return maps.map(TransactionModel.fromMap).toList();
  }

  Future<int> deleteTransaction(int id) async {
    final db = await _dbHelper.database;
    return await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearAllTransactions() async {
    final db = await _dbHelper.database;
    await db.delete('transactions');
  }

  Future<List<int>> batchUpsertTransactions(
    List<TransactionModel> transactions,
  ) async {
    if (transactions.isEmpty) return [];

    final db = await _dbHelper.database;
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
    final newlyInsertedNotionIds = <String>[];

    for (final tx in transactions) {
      if (tx.notionId == null || tx.notionId!.isEmpty) continue;

      final existingLocalId = existingNotionIds[tx.notionId!];
      if (existingLocalId != null) {
        // 僅局部更新遠端同步欄位，嚴格保留本地專屬欄位（merchantName/TaxId/Address、createdAt、syncVersion）
        // 且僅於 syncStatus == synced 時更新，防止覆蓋尚未推送的本地異動。
        final remoteMergedFields = <String, Object?>{
          'title': tx.title,
          'type': tx.type.name,
          'currencyCode': tx.money.currencyCode,
          'amountMinor': tx.money.minorUnits,
          'counterCurrencyCode': tx.exchangeDetail?.received.currencyCode,
          'counterAmountMinor': tx.exchangeDetail?.received.minorUnits,
          'categoryId': tx.categoryId,
          'date': tx.date.toIso8601String(),
          'note': tx.note,
          'syncStatus': SyncStatus.synced.name,
        };
        batch.update(
          'transactions',
          remoteMergedFields,
          where: 'id = ? AND syncStatus = ?',
          whereArgs: [existingLocalId, SyncStatus.synced.name],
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
    if (newlyInsertedNotionIds.isEmpty) return [];

    final insertedIds = <int>[];
    const chunkSize = 900;
    for (var i = 0; i < newlyInsertedNotionIds.length; i += chunkSize) {
      final chunk = newlyInsertedNotionIds.sublist(
        i,
        i + chunkSize > newlyInsertedNotionIds.length
            ? newlyInsertedNotionIds.length
            : i + chunkSize,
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

  Future<void> reassignCategoryModel(
    String oldCategoryId,
    String newCategoryId,
  ) async {
    final db = await _dbHelper.database;
    await db.update(
      'transactions',
      {'categoryId': newCategoryId},
      where: 'categoryId = ?',
      whereArgs: [oldCategoryId],
    );
  }

  Future<List<FrequentSuggestion>> searchFrequentSuggestions(
    SuggestionQuery query,
  ) async {
    final db = await _dbHelper.database;
    const builder = FrequentSuggestionQueryBuilder();
    final spec = builder.build(query);
    final maps = await db.rawQuery(spec.sql, spec.args);
    return maps.map(FrequentSuggestion.fromRow).toList();
  }

  Future<List<RecurringTransactionModel>> getAllRecurringTransactions() async {
    final db = await _dbHelper.database;
    final maps = await db.query('recurring_transactions', orderBy: 'id DESC');
    return maps.map(RecurringTransactionModel.fromMap).toList();
  }

  Future<List<RecurringTransactionModel>>
      getEnabledRecurringTransactions() async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'recurring_transactions',
      where: 'isEnabled = ?',
      whereArgs: [1],
    );
    return maps.map(RecurringTransactionModel.fromMap).toList();
  }

  Future<int> insertRecurringTransaction(
    RecurringTransactionModel transaction,
  ) async {
    final db = await _dbHelper.database;
    return await db.insert(
      'recurring_transactions',
      transaction.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> updateRecurringTransaction(
    RecurringTransactionModel transaction,
  ) async {
    final db = await _dbHelper.database;
    return await db.update(
      'recurring_transactions',
      transaction.toMap(),
      where: 'id = ?',
      whereArgs: [transaction.id],
    );
  }

  Future<int> deleteRecurringTransaction(int id) async {
    final db = await _dbHelper.database;
    return await db.delete(
      'recurring_transactions',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> clearAllRecurringTransactions() async {
    final db = await _dbHelper.database;
    await db.delete('recurring_transactions');
  }
}
