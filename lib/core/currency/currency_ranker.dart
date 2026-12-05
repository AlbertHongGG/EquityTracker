import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/currency_usage_stat.dart';

/// 純函式幣別過濾與常用度排序引擎。
class CurrencyRanker {
  CurrencyRanker._();

  /// 依 [allowedCodes] 過濾並納入 [includeCodes]（用於編輯已停用幣別的舊交易），
  /// 再依「使用次數 -> 最近使用時間 -> 主幣別 -> 原始順序」確定性排序。
  static List<Currency> rank({
    required Iterable<String> allowedCodes,
    required String primaryCode,
    required List<CurrencyUsageStat> stats,
    Iterable<String> includeCodes = const [],
  }) {
    final normalizedPrimary =
        CurrencyRegistry.tryOf(primaryCode)?.code ??
        CurrencyRegistry.defaultPrimaryCode;

    final candidateCodes = <String>[];
    final seen = <String>{};

    for (final raw in [...allowedCodes, ...includeCodes]) {
      final resolved = CurrencyRegistry.tryOf(raw)?.code;
      if (resolved != null && seen.add(resolved)) {
        candidateCodes.add(resolved);
      }
    }

    final statByCode = <String, CurrencyUsageStat>{};
    for (final stat in stats) {
      final resolved = CurrencyRegistry.tryOf(stat.currencyCode)?.code;
      if (resolved != null) {
        statByCode[resolved] = stat;
      }
    }

    final orderIndex = <String, int>{
      for (var i = 0; i < candidateCodes.length; i++) candidateCodes[i]: i,
    };

    candidateCodes.sort((a, b) {
      final statA = statByCode[a];
      final statB = statByCode[b];

      final countA = statA?.usageCount ?? 0;
      final countB = statB?.usageCount ?? 0;
      if (countA != countB) {
        return countB.compareTo(countA);
      }

      final timeA = statA?.lastUsedAt?.millisecondsSinceEpoch ?? -1;
      final timeB = statB?.lastUsedAt?.millisecondsSinceEpoch ?? -1;
      if (timeA != timeB) {
        return timeB.compareTo(timeA);
      }

      final isPrimaryA = a == normalizedPrimary;
      final isPrimaryB = b == normalizedPrimary;
      if (isPrimaryA != isPrimaryB) {
        return isPrimaryA ? -1 : 1;
      }

      return orderIndex[a]!.compareTo(orderIndex[b]!);
    });

    return candidateCodes.map(CurrencyRegistry.of).toList(growable: false);
  }
}
