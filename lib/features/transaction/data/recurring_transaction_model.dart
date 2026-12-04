import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/frequency.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/merchant_info.dart';

class RecurringTransactionModel {
  final int? id;
  final String title;
  final TransactionType type;
  final Money money;
  final String categoryId;
  final Frequency frequency;
  final DateTime nextDueDate;
  final DateTime? lastGeneratedDate;
  final bool isEnabled;
  final DateTime createdAt;
  final String note;
  final MerchantInfo merchantInfo;

  RecurringTransactionModel({
    this.id,
    required this.title,
    required this.type,
    required this.money,
    required this.categoryId,
    required this.frequency,
    required this.nextDueDate,
    this.lastGeneratedDate,
    this.isEnabled = true,
    required this.createdAt,
    this.note = '',
    this.merchantInfo = const MerchantInfo.empty(),
  }) {
    if (type.isExchange) {
      throw ArgumentError('Recurring transactions do not support exchange type');
    }
    if (!money.isPositive) {
      throw ArgumentError.value(
        money.minorUnits,
        'money.minorUnits',
        'Recurring transaction amount must be positive',
      );
    }
  }

  RecurringTransactionModel copyWith({
    int? id,
    String? title,
    TransactionType? type,
    Money? money,
    String? categoryId,
    Frequency? frequency,
    DateTime? nextDueDate,
    DateTime? lastGeneratedDate,
    bool? isEnabled,
    DateTime? createdAt,
    String? note,
    MerchantInfo? merchantInfo,
  }) {
    return RecurringTransactionModel(
      id: id ?? this.id,
      title: title ?? this.title,
      type: type ?? this.type,
      money: money ?? this.money,
      categoryId: categoryId ?? this.categoryId,
      frequency: frequency ?? this.frequency,
      nextDueDate: nextDueDate ?? this.nextDueDate,
      lastGeneratedDate: lastGeneratedDate ?? this.lastGeneratedDate,
      isEnabled: isEnabled ?? this.isEnabled,
      createdAt: createdAt ?? this.createdAt,
      note: note ?? this.note,
      merchantInfo: merchantInfo ?? this.merchantInfo,
    );
  }

  factory RecurringTransactionModel.fromMap(Map<String, dynamic> map) {
    return RecurringTransactionModel(
      id: (map['id'] as num?)?.toInt(),
      title: map['title'] as String,
      type: TransactionType.values.byName(map['type'] as String),
      money: Money(
        minorUnits: (map['amountMinor'] as num).toInt(),
        currencyCode: map['currencyCode'] as String,
      ),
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

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'type': type.name,
      'currencyCode': money.currencyCode,
      'amountMinor': money.minorUnits,
      'categoryId': categoryId,
      'frequency': frequency.name,
      'nextDueDate': nextDueDate.toIso8601String(),
      'lastGeneratedDate': lastGeneratedDate?.toIso8601String(),
      'isEnabled': isEnabled ? 1 : 0,
      'createdAt': createdAt.toIso8601String(),
      'note': note,
      ...merchantInfo.toMap(),
    };
  }
}
