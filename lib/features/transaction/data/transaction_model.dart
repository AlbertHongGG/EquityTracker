import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/exchange_detail.dart';
import 'package:equity_tracker/features/transaction/data/merchant_info.dart';

class TransactionModel {
  final int? id;
  final String? notionId;
  final String? title;
  final TransactionType type;

  /// 支出金額 / 收入金額 / 換匯的「換出金額」。
  final Money money;

  /// 僅 [TransactionType.exchange] 具備此明細；收支交易必為 `null`。
  final ExchangeDetail? exchangeDetail;

  /// 收支交易必填分類 ID；換匯交易固定為 `null`。
  final String? categoryId;

  /// 方案 C 預留未來多帳戶擴充點（現階段固定為 `null`）。
  final String? accountId;

  final DateTime date;
  final DateTime createdAt;
  final String? note;
  final MerchantInfo merchantInfo;
  final SyncStatus syncStatus;
  final int syncVersion;

  TransactionModel({
    this.id,
    this.notionId,
    this.title,
    required this.type,
    required this.money,
    this.exchangeDetail,
    this.categoryId,
    this.accountId,
    required this.date,
    required this.createdAt,
    this.note,
    this.merchantInfo = const MerchantInfo.empty(),
    this.syncStatus = SyncStatus.synced,
    this.syncVersion = 0,
  }) {
    if (type.isExchange) {
      if (!money.isPositive) {
        throw ArgumentError.value(
          money.minorUnits,
          'money.minorUnits',
          'Exchange amount must be positive',
        );
      }
      if (exchangeDetail == null) {
        throw ArgumentError('Exchange transaction requires exchangeDetail');
      }
      if (categoryId != null) {
        throw ArgumentError('Exchange transaction must not have categoryId');
      }
      if (exchangeDetail!.received.currencyCode == money.currencyCode) {
        throw ArgumentError(
          'Exchange currencies must differ (${money.currencyCode})',
        );
      }
    } else {
      if (money.isNegative) {
        throw ArgumentError.value(
          money.minorUnits,
          'money.minorUnits',
          'Transaction amount cannot be negative',
        );
      }
      if (exchangeDetail != null) {
        throw ArgumentError('Income/expense transaction cannot have exchangeDetail');
      }
      if (categoryId == null || categoryId!.trim().isEmpty) {
        throw ArgumentError('Income/expense transaction requires categoryId');
      }
    }
  }

  /// 建立支出交易。
  factory TransactionModel.expense({
    int? id,
    String? notionId,
    String? title,
    required Money money,
    required String categoryId,
    String? accountId,
    required DateTime date,
    DateTime? createdAt,
    String? note,
    MerchantInfo merchantInfo = const MerchantInfo.empty(),
    SyncStatus syncStatus = SyncStatus.synced,
    int syncVersion = 0,
  }) {
    return TransactionModel(
      id: id,
      notionId: notionId,
      title: title,
      type: TransactionType.expense,
      money: money,
      categoryId: categoryId,
      accountId: accountId,
      date: date,
      createdAt: createdAt ?? DateTime.now(),
      note: note,
      merchantInfo: merchantInfo,
      syncStatus: syncStatus,
      syncVersion: syncVersion,
    );
  }

  /// 建立收入交易。
  factory TransactionModel.income({
    int? id,
    String? notionId,
    String? title,
    required Money money,
    required String categoryId,
    String? accountId,
    required DateTime date,
    DateTime? createdAt,
    String? note,
    MerchantInfo merchantInfo = const MerchantInfo.empty(),
    SyncStatus syncStatus = SyncStatus.synced,
    int syncVersion = 0,
  }) {
    return TransactionModel(
      id: id,
      notionId: notionId,
      title: title,
      type: TransactionType.income,
      money: money,
      categoryId: categoryId,
      accountId: accountId,
      date: date,
      createdAt: createdAt ?? DateTime.now(),
      note: note,
      merchantInfo: merchantInfo,
      syncStatus: syncStatus,
      syncVersion: syncVersion,
    );
  }

  /// 建立換匯交易（換出與換入金額皆為必填且不可同幣別）。
  factory TransactionModel.exchange({
    int? id,
    String? notionId,
    String? title,
    required Money spent,
    required Money received,
    String? accountId,
    required DateTime date,
    DateTime? createdAt,
    String? note,
    SyncStatus syncStatus = SyncStatus.synced,
    int syncVersion = 0,
  }) {
    return TransactionModel(
      id: id,
      notionId: notionId,
      title: title,
      type: TransactionType.exchange,
      money: spent,
      exchangeDetail: ExchangeDetail(received: received),
      categoryId: null,
      accountId: accountId,
      date: date,
      createdAt: createdAt ?? DateTime.now(),
      note: note,
      syncStatus: syncStatus,
      syncVersion: syncVersion,
    );
  }

  bool get isExchange => type.isExchange;

  /// 此交易是否涉及指定幣別（含換匯的換出與換入端）。
  bool involvesCurrency(String currencyCode) {
    if (money.currencyCode == currencyCode) return true;
    return exchangeDetail?.received.currencyCode == currencyCode;
  }

  /// 計算此交易對指定幣別「持有餘額」的精確增減（含換匯進出）；無關則回傳 `null`。
  Money? signedBalanceImpactFor(String currencyCode) {
    switch (type) {
      case TransactionType.income:
        return money.currencyCode == currencyCode ? money : null;
      case TransactionType.expense:
        return money.currencyCode == currencyCode ? money.negated() : null;
      case TransactionType.exchange:
        if (money.currencyCode == currencyCode) {
          return money.negated();
        }
        final received = exchangeDetail!.received;
        if (received.currencyCode == currencyCode) {
          return received;
        }
        return null;
    }
  }

  TransactionModel copyWith({
    int? id,
    String? notionId,
    String? title,
    TransactionType? type,
    Money? money,
    ExchangeDetail? exchangeDetail,
    bool clearExchangeDetail = false,
    String? categoryId,
    bool clearCategoryId = false,
    String? accountId,
    DateTime? date,
    DateTime? createdAt,
    String? note,
    MerchantInfo? merchantInfo,
    SyncStatus? syncStatus,
    int? syncVersion,
  }) {
    return TransactionModel(
      id: id ?? this.id,
      notionId: notionId ?? this.notionId,
      title: title ?? this.title,
      type: type ?? this.type,
      money: money ?? this.money,
      exchangeDetail:
          clearExchangeDetail ? null : (exchangeDetail ?? this.exchangeDetail),
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      accountId: accountId ?? this.accountId,
      date: date ?? this.date,
      createdAt: createdAt ?? this.createdAt,
      note: note ?? this.note,
      merchantInfo: merchantInfo ?? this.merchantInfo,
      syncStatus: syncStatus ?? this.syncStatus,
      syncVersion: syncVersion ?? this.syncVersion,
    );
  }

  factory TransactionModel.fromMap(Map<String, dynamic> map) {
    final type = TransactionType.values.byName(map['type'] as String);
    final money = Money(
      minorUnits: (map['amountMinor'] as num).toInt(),
      currencyCode: map['currencyCode'] as String,
    );

    ExchangeDetail? exchangeDetail;
    if (type.isExchange) {
      exchangeDetail = ExchangeDetail(
        received: Money(
          minorUnits: (map['counterAmountMinor'] as num).toInt(),
          currencyCode: map['counterCurrencyCode'] as String,
        ),
      );
    }

    return TransactionModel(
      id: (map['id'] as num?)?.toInt(),
      notionId: map['notionId'] as String?,
      title: map['title'] as String?,
      type: type,
      money: money,
      exchangeDetail: exchangeDetail,
      categoryId: map['categoryId'] as String?,
      accountId: map['accountId'] as String?,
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

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'notionId': notionId,
      'title': title,
      'type': type.name,
      'currencyCode': money.currencyCode,
      'amountMinor': money.minorUnits,
      'counterCurrencyCode': exchangeDetail?.received.currencyCode,
      'counterAmountMinor': exchangeDetail?.received.minorUnits,
      'accountId': accountId,
      'categoryId': categoryId,
      'date': date.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
      'note': note,
      ...merchantInfo.toMap(),
      'syncStatus': syncStatus.name,
      'syncVersion': syncVersion,
    };
  }
}
