import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/frequency.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/merchant_info.dart';
import 'package:equity_tracker/features/transaction/data/recurring_transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

/// 【隔離過渡模組 — 將於 Phase 6 整包移除】
/// 僅負責將舊版 v2 備份 JSON 中的單幣別紀錄（預設 TWD）無損轉譯為新版多幣別模型。
class LegacyV2BackupMigrator {
  LegacyV2BackupMigrator._();

  static const String legacyDefaultCurrency = 'TWD';

  static bool isLegacyV2(Map<String, dynamic> root) {
    final version = (root['version'] as num?)?.toInt();
    return version == null || version <= 2;
  }

  static TransactionModel migrateTransaction(Map<String, dynamic> map) {
    final rawType = map['type'] as String? ?? TransactionType.expense.name;
    final type = TransactionType.values.byName(rawType);
    final amount = (map['amount'] as num).toInt();
    final money = Money(minorUnits: amount, currencyCode: legacyDefaultCurrency);

    return TransactionModel(
      id: (map['id'] as num?)?.toInt(),
      notionId: map['notionId'] as String?,
      title: map['title'] as String?,
      type: type,
      money: money,
      categoryId: map['categoryId'] as String?,
      date: DateTime.parse(map['date'] as String),
      createdAt: DateTime.parse(map['createdAt'] as String),
      note: map['note'] as String?,
      merchantInfo: MerchantInfo.fromMap(map),
      syncStatus: map['syncStatus'] != null
          ? SyncStatus.values.byName(map['syncStatus'] as String)
          : SyncStatus.synced,
      syncVersion: (map['syncVersion'] as num?)?.toInt() ?? 0,
    );
  }

  static RecurringTransactionModel migrateRecurring(Map<String, dynamic> map) {
    final type = TransactionType.values.byName(map['type'] as String);
    final amount = (map['amount'] as num).toInt();
    return RecurringTransactionModel(
      id: (map['id'] as num?)?.toInt(),
      title: map['title'] as String,
      type: type,
      money: Money(minorUnits: amount, currencyCode: legacyDefaultCurrency),
      categoryId: map['categoryId'] as String,
      frequency: Frequency.values.byName(map['frequency'] as String),
      nextDueDate: DateTime.parse(map['nextDueDate'] as String),
      lastGeneratedDate: map['lastGeneratedDate'] != null
          ? DateTime.parse(map['lastGeneratedDate'] as String)
          : null,
      isEnabled: map['isEnabled'] == 1 || map['isEnabled'] == true,
      createdAt: DateTime.parse(map['createdAt'] as String),
      note: (map['note'] as String?) ?? '',
      merchantInfo: MerchantInfo.fromMap(map),
    );
  }
}
