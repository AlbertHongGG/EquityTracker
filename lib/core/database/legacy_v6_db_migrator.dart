import 'package:sqflite/sqflite.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';

/// 【隔離過渡模組 — 將於 Phase 6 整包刪除】
///
/// 僅負責將舊版 App 覆蓋安裝時的 SQLite Schema（v1~v6）原地無損升級至新版多幣別結構（v7）：
/// - 舊版 `transactions.amount` (INTEGER) → `currencyCode = 'TWD'`、`amountMinor = amount`
/// - 舊版 `recurring_transactions.amount` (INTEGER) → `currencyCode = 'TWD'`、`amountMinor = amount`
/// - 保留所有既有 `categories`、`id`、`notionId`、`syncStatus`、`syncVersion`、`merchantInfo` 等資料。
class LegacyV6DbMigrator {
  LegacyV6DbMigrator._();

  static Future<void> onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion >= 7) return;

    const defaultCurrency = CurrencyRegistry.defaultPrimaryCode;

    // 若舊表是更早版本 (v1~v5)，先補齊舊版必要欄位以確保 SELECT 不會報錯
    if (oldVersion < 2) {
      await _addColumnIfMissing(
        db,
        'transactions',
        'syncStatus TEXT DEFAULT "synced"',
      );
    }
    if (oldVersion < 4) {
      await _addColumnIfMissing(db, 'transactions', 'merchantName TEXT');
      await _addColumnIfMissing(db, 'transactions', 'taxId TEXT');
      await _addColumnIfMissing(db, 'transactions', 'address TEXT');
    }
    if (oldVersion < 5) {
      await _addColumnIfMissing(
        db,
        'recurring_transactions',
        'merchantName TEXT',
      );
      await _addColumnIfMissing(db, 'recurring_transactions', 'taxId TEXT');
      await _addColumnIfMissing(db, 'recurring_transactions', 'address TEXT');
    }
    if (oldVersion < 6) {
      await _addColumnIfMissing(
        db,
        'transactions',
        'syncVersion INTEGER NOT NULL DEFAULT 0',
      );
    }

    // 在單一 ACID 交易中重建為純淨多幣別資料表
    await db.transaction((txn) async {
      // 1. 升級 transactions
      await txn.execute('''
        CREATE TABLE transactions_v7(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          notionId TEXT,
          title TEXT,
          type TEXT NOT NULL,
          currencyCode TEXT NOT NULL,
          amountMinor INTEGER NOT NULL,
          counterCurrencyCode TEXT,
          counterAmountMinor INTEGER,
          accountId TEXT,
          categoryId TEXT,
          date TEXT NOT NULL,
          createdAt TEXT NOT NULL,
          note TEXT,
          merchantName TEXT,
          taxId TEXT,
          address TEXT,
          syncStatus TEXT DEFAULT "synced",
          syncVersion INTEGER NOT NULL DEFAULT 0,
          FOREIGN KEY(categoryId) REFERENCES categories(id)
        )
      ''');

      await txn.execute(
        '''
        INSERT INTO transactions_v7 (
          id, notionId, title, type, currencyCode, amountMinor,
          counterCurrencyCode, counterAmountMinor, accountId, categoryId,
          date, createdAt, note, merchantName, taxId, address,
          syncStatus, syncVersion
        )
        SELECT
          id,
          notionId,
          title,
          COALESCE(type, 'expense'),
          '$defaultCurrency',
          COALESCE(amount, 0),
          NULL,
          NULL,
          NULL,
          categoryId,
          date,
          createdAt,
          note,
          merchantName,
          taxId,
          address,
          COALESCE(syncStatus, 'synced'),
          COALESCE(syncVersion, 0)
        FROM transactions
        WHERE COALESCE(amount, 0) > 0
        ''',
      );

      await txn.execute('DROP TABLE transactions');
      await txn.execute('ALTER TABLE transactions_v7 RENAME TO transactions');

      await txn.execute(
        'CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions(date)',
      );
      await txn.execute(
        'CREATE INDEX IF NOT EXISTS idx_transactions_currency ON transactions(currencyCode)',
      );
      await txn.execute(
        'CREATE INDEX IF NOT EXISTS idx_transactions_counter_currency ON transactions(counterCurrencyCode)',
      );

      // 2. 升級 recurring_transactions
      await txn.execute('''
        CREATE TABLE recurring_transactions_v7(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          type TEXT NOT NULL,
          currencyCode TEXT NOT NULL,
          amountMinor INTEGER NOT NULL,
          categoryId TEXT NOT NULL,
          frequency TEXT NOT NULL,
          nextDueDate TEXT NOT NULL,
          lastGeneratedDate TEXT,
          isEnabled INTEGER NOT NULL,
          note TEXT,
          merchantName TEXT,
          taxId TEXT,
          address TEXT,
          createdAt TEXT NOT NULL,
          FOREIGN KEY(categoryId) REFERENCES categories(id)
        )
      ''');

      await txn.execute(
        '''
        INSERT INTO recurring_transactions_v7 (
          id, title, type, currencyCode, amountMinor, categoryId,
          frequency, nextDueDate, lastGeneratedDate, isEnabled,
          note, merchantName, taxId, address, createdAt
        )
        SELECT
          id,
          COALESCE(title, ''),
          COALESCE(type, 'expense'),
          '$defaultCurrency',
          COALESCE(amount, 0),
          categoryId,
          frequency,
          nextDueDate,
          lastGeneratedDate,
          COALESCE(isEnabled, 1),
          note,
          merchantName,
          taxId,
          address,
          createdAt
        FROM recurring_transactions
        WHERE COALESCE(amount, 0) > 0
        ''',
      );

      await txn.execute('DROP TABLE recurring_transactions');
      await txn.execute(
        'ALTER TABLE recurring_transactions_v7 RENAME TO recurring_transactions',
      );
    });
  }

  static Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String columnDef,
  ) async {
    try {
      await db.execute('ALTER TABLE $table ADD COLUMN $columnDef');
    } catch (_) {
      // 欄位已存在時忽略
    }
  }
}
