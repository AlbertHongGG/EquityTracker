import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/features/transaction/data/merchant_info.dart';

class TransactionModel {
  final int? id;
  final String? notionId;
  final String? title;
  final TransactionType type;
  final int amount;
  final String categoryId;
  final DateTime date;
  final DateTime createdAt;
  final String? note;
  final MerchantInfo merchantInfo;
  final SyncStatus syncStatus;
  final int syncVersion;

  const TransactionModel({
    this.id,
    this.notionId,
    this.title,
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.date,
    required this.createdAt,
    this.note,
    this.merchantInfo = const MerchantInfo.empty(),
    this.syncStatus = SyncStatus.synced,
    this.syncVersion = 0,
  });

  TransactionModel copyWith({
    int? id,
    String? notionId,
    String? title,
    TransactionType? type,
    int? amount,
    String? categoryId,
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
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      date: date ?? this.date,
      createdAt: createdAt ?? this.createdAt,
      note: note ?? this.note,
      merchantInfo: merchantInfo ?? this.merchantInfo,
      syncStatus: syncStatus ?? this.syncStatus,
      syncVersion: syncVersion ?? this.syncVersion,
    );
  }

  factory TransactionModel.fromMap(Map<String, dynamic> map) {
    return TransactionModel(
      id: map['id'],
      notionId: map['notionId'],
      title: map['title'],
      type: TransactionType.values.byName(map['type']),
      amount: map['amount'],
      categoryId: map['categoryId'],
      date: DateTime.parse(map['date']),
      createdAt: DateTime.parse(map['createdAt']),
      note: map['note'],
      merchantInfo: MerchantInfo.fromMap(map),
      syncStatus: map['syncStatus'] != null
          ? SyncStatus.values.byName(map['syncStatus'])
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
      'amount': amount,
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
