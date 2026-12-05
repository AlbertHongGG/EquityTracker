import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._internal();
  static Database? _database;

  DatabaseHelper._internal();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final path = join(await getDatabasesPath(), 'equity_tracker.db');
    final db = await openDatabase(
      path,
      version: 8,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    await _ensureDefaultCategoriesExist(db);
    return db;
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 8) {
      await _healInvalidTransactions(db);
    }
  }

  /// v8 自癒遷移：清理先前寫入的負數異常交易，並正規化純日期字串。
  Future<void> _healInvalidTransactions(Database db) async {
    await db.delete(
      'transactions',
      where: 'amountMinor < 0 AND (notionId IS NULL OR notionId = ?)',
      whereArgs: [''],
    );
    await db.update(
      'transactions',
      {'syncStatus': 'pendingDelete'},
      where: 'amountMinor < 0 AND notionId IS NOT NULL AND notionId != ?',
      whereArgs: [''],
    );
    await db.rawUpdate(
      "UPDATE transactions SET date = date || 'T00:00:00.000' WHERE LENGTH(date) = 10",
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    // 1. Categories
    await db.execute('''
      CREATE TABLE categories(
        id TEXT PRIMARY KEY,
        name TEXT,
        iconCodePoint INTEGER,
        iconFontFamily TEXT,
        iconFontPackage TEXT,
        colorValue INTEGER,
        type TEXT,
        isSystem INTEGER,
        isEnabled INTEGER,
        sortOrder INTEGER DEFAULT 0
      )
    ''');

    // 2. Transactions（多幣別原生 Schema + 換匯雙邊欄位 + accountId 預留）
    await db.execute('''
      CREATE TABLE transactions(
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

    await db.execute(
      'CREATE INDEX idx_transactions_date ON transactions(date)',
    );
    await db.execute(
      'CREATE INDEX idx_transactions_currency ON transactions(currencyCode)',
    );
    await db.execute(
      'CREATE INDEX idx_transactions_counter_currency ON transactions(counterCurrencyCode)',
    );

    // 3. Recurring Transactions（多幣別訂閱/週期收支）
    await db.execute('''
      CREATE TABLE recurring_transactions(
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

    await _seedCategories(db);
  }

  Future<void> _seedCategories(Database db) async {
    const uuid = Uuid();

    final List<Map<String, dynamic>> systemCategories = [
      {'id': uuid.v4(), 'name': '伙食', 'iconCodePoint': FontAwesomeIcons.utensils.codePoint, 'iconFontFamily': FontAwesomeIcons.utensils.fontFamily, 'iconFontPackage': FontAwesomeIcons.utensils.fontPackage, 'colorValue': Colors.orange.toARGB32(), 'type': TransactionType.expense.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '交通', 'iconCodePoint': FontAwesomeIcons.trainSubway.codePoint, 'iconFontFamily': FontAwesomeIcons.trainSubway.fontFamily, 'iconFontPackage': FontAwesomeIcons.trainSubway.fontPackage, 'colorValue': Colors.green.toARGB32(), 'type': TransactionType.expense.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '生活', 'iconCodePoint': FontAwesomeIcons.basketShopping.codePoint, 'iconFontFamily': FontAwesomeIcons.basketShopping.fontFamily, 'iconFontPackage': FontAwesomeIcons.basketShopping.fontPackage, 'colorValue': Colors.blue.toARGB32(), 'type': TransactionType.expense.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '加油', 'iconCodePoint': FontAwesomeIcons.gasPump.codePoint, 'iconFontFamily': FontAwesomeIcons.gasPump.fontFamily, 'iconFontPackage': FontAwesomeIcons.gasPump.fontPackage, 'colorValue': Colors.indigo.toARGB32(), 'type': TransactionType.expense.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '醫療', 'iconCodePoint': FontAwesomeIcons.briefcaseMedical.codePoint, 'iconFontFamily': FontAwesomeIcons.briefcaseMedical.fontFamily, 'iconFontPackage': FontAwesomeIcons.briefcaseMedical.fontPackage, 'colorValue': Colors.redAccent.toARGB32(), 'type': TransactionType.expense.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '購物', 'iconCodePoint': FontAwesomeIcons.bagShopping.codePoint, 'iconFontFamily': FontAwesomeIcons.bagShopping.fontFamily, 'iconFontPackage': FontAwesomeIcons.bagShopping.fontPackage, 'colorValue': Colors.deepPurpleAccent.toARGB32(), 'type': TransactionType.expense.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '娛樂', 'iconCodePoint': Icons.sports_esports.codePoint, 'iconFontFamily': 'MaterialIcons', 'iconFontPackage': null, 'colorValue': Colors.pinkAccent.toARGB32(), 'type': TransactionType.expense.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '社交', 'iconCodePoint': Icons.groups.codePoint, 'iconFontFamily': 'MaterialIcons', 'iconFontPackage': null, 'colorValue': Colors.lightBlueAccent.toARGB32(), 'type': TransactionType.expense.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '禮物', 'iconCodePoint': FontAwesomeIcons.gift.codePoint, 'iconFontFamily': FontAwesomeIcons.gift.fontFamily, 'iconFontPackage': FontAwesomeIcons.gift.fontPackage, 'colorValue': Colors.red.shade300.toARGB32(), 'type': TransactionType.expense.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '信用卡', 'iconCodePoint': FontAwesomeIcons.creditCard.codePoint, 'iconFontFamily': FontAwesomeIcons.creditCard.fontFamily, 'iconFontPackage': FontAwesomeIcons.creditCard.fontPackage, 'colorValue': Colors.orange.toARGB32(), 'type': TransactionType.expense.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '發票', 'iconCodePoint': Icons.receipt_long.codePoint, 'iconFontFamily': 'MaterialIcons', 'iconFontPackage': null, 'colorValue': Colors.blueGrey.toARGB32(), 'type': TransactionType.expense.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '其他', 'iconCodePoint': FontAwesomeIcons.circleQuestion.codePoint, 'iconFontFamily': FontAwesomeIcons.circleQuestion.fontFamily, 'iconFontPackage': FontAwesomeIcons.circleQuestion.fontPackage, 'colorValue': Colors.grey.toARGB32(), 'type': TransactionType.expense.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '薪水', 'iconCodePoint': FontAwesomeIcons.moneyBillWave.codePoint, 'iconFontFamily': FontAwesomeIcons.moneyBillWave.fontFamily, 'iconFontPackage': FontAwesomeIcons.moneyBillWave.fontPackage, 'colorValue': Colors.teal.toARGB32(), 'type': TransactionType.income.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '投資', 'iconCodePoint': FontAwesomeIcons.chartLine.codePoint, 'iconFontFamily': FontAwesomeIcons.chartLine.fontFamily, 'iconFontPackage': FontAwesomeIcons.chartLine.fontPackage, 'colorValue': Colors.greenAccent.shade700.toARGB32(), 'type': TransactionType.income.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '交易', 'iconCodePoint': FontAwesomeIcons.moneyBillTransfer.codePoint, 'iconFontFamily': FontAwesomeIcons.moneyBillTransfer.fontFamily, 'iconFontPackage': FontAwesomeIcons.moneyBillTransfer.fontPackage, 'colorValue': Colors.cyan.shade600.toARGB32(), 'type': TransactionType.income.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '獎金', 'iconCodePoint': FontAwesomeIcons.sackDollar.codePoint, 'iconFontFamily': FontAwesomeIcons.sackDollar.fontFamily, 'iconFontPackage': FontAwesomeIcons.sackDollar.fontPackage, 'colorValue': Colors.amber.shade700.toARGB32(), 'type': TransactionType.income.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '回饋', 'iconCodePoint': FontAwesomeIcons.percent.codePoint, 'iconFontFamily': FontAwesomeIcons.percent.fontFamily, 'iconFontPackage': FontAwesomeIcons.percent.fontPackage, 'colorValue': Colors.orangeAccent.shade400.toARGB32(), 'type': TransactionType.income.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '提款', 'iconCodePoint': FontAwesomeIcons.moneyBill1.codePoint, 'iconFontFamily': FontAwesomeIcons.moneyBill1.fontFamily, 'iconFontPackage': FontAwesomeIcons.moneyBill1.fontPackage, 'colorValue': Colors.indigo.shade400.toARGB32(), 'type': TransactionType.income.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
      {'id': uuid.v4(), 'name': '其他', 'iconCodePoint': FontAwesomeIcons.circleQuestion.codePoint, 'iconFontFamily': FontAwesomeIcons.circleQuestion.fontFamily, 'iconFontPackage': FontAwesomeIcons.circleQuestion.fontPackage, 'colorValue': Colors.grey.toARGB32(), 'type': TransactionType.income.name, 'isSystem': 1, 'isEnabled': 1, 'sortOrder': 0},
    ];

    for (final catMap in systemCategories) {
      await db.insert('categories', catMap);
    }
  }

  Future<void> _ensureDefaultCategoriesExist(Database db) async {
    const uuid = Uuid();
    final categoriesToCheck = [
      {
        'name': '信用卡',
        'iconCodePoint': FontAwesomeIcons.creditCard.codePoint,
        'iconFontFamily': FontAwesomeIcons.creditCard.fontFamily,
        'iconFontPackage': FontAwesomeIcons.creditCard.fontPackage,
        'colorValue': Colors.orange.toARGB32(),
        'type': TransactionType.expense.name,
        'isSystem': 1,
        'isEnabled': 1,
        'sortOrder': 0,
      },
      {
        'name': '發票',
        'iconCodePoint': Icons.receipt_long.codePoint,
        'iconFontFamily': 'MaterialIcons',
        'iconFontPackage': null,
        'colorValue': Colors.blueGrey.toARGB32(),
        'type': TransactionType.expense.name,
        'isSystem': 1,
        'isEnabled': 1,
        'sortOrder': 0,
      },
    ];

    for (final cat in categoriesToCheck) {
      final existing = await db.query(
        'categories',
        where: 'name = ? AND type = ?',
        whereArgs: [cat['name'], cat['type']],
      );
      if (existing.isEmpty) {
        await db.insert('categories', {
          'id': uuid.v4(),
          ...cat,
        });
      }
    }
  }
}
