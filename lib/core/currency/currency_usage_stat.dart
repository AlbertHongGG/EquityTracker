import 'package:flutter/foundation.dart';

/// 單一幣別在特定場景下的使用統計（來自 SQLite 交易紀錄聚合）。
@immutable
class CurrencyUsageStat {
  final String currencyCode;
  final int usageCount;
  final DateTime? lastUsedAt;

  const CurrencyUsageStat({
    required this.currencyCode,
    required this.usageCount,
    this.lastUsedAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CurrencyUsageStat &&
          runtimeType == other.runtimeType &&
          currencyCode == other.currencyCode &&
          usageCount == other.usageCount &&
          lastUsedAt == other.lastUsedAt;

  @override
  int get hashCode => Object.hash(currencyCode, usageCount, lastUsedAt);
}
