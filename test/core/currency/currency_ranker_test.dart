import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/currency_ranker.dart';
import 'package:equity_tracker/core/currency/currency_usage_stat.dart';

void main() {
  group('CurrencyRanker', () {
    test('ranks by usageCount descending, then lastUsedAt, then primaryCode', () {
      final ranked = CurrencyRanker.rank(
        allowedCodes: const ['TWD', 'JPY', 'USD', 'EUR'],
        primaryCode: 'TWD',
        stats: [
          CurrencyUsageStat(
            currencyCode: 'USD',
            usageCount: 3,
            lastUsedAt: DateTime(2026, 12, 5, 10),
          ),
          CurrencyUsageStat(
            currencyCode: 'JPY',
            usageCount: 3,
            lastUsedAt: DateTime(2026, 12, 5, 12),
          ),
          CurrencyUsageStat(
            currencyCode: 'EUR',
            usageCount: 10,
            lastUsedAt: DateTime(2026, 12, 1),
          ),
        ],
      );

      expect(ranked.map((c) => c.code).toList(), ['EUR', 'JPY', 'USD', 'TWD']);
    });

    test('places primary first when all usage counts are zero', () {
      final ranked = CurrencyRanker.rank(
        allowedCodes: const ['JPY', 'USD', 'TWD'],
        primaryCode: 'TWD',
        stats: const [],
      );

      expect(ranked.map((c) => c.code).toList(), ['TWD', 'JPY', 'USD']);
    });

    test('strictly filters out disabled currencies unless in includeCodes', () {
      final ranked = CurrencyRanker.rank(
        allowedCodes: const ['TWD', 'JPY'],
        primaryCode: 'TWD',
        includeCodes: const ['EUR'],
        stats: [
          CurrencyUsageStat(
            currencyCode: 'USD',
            usageCount: 99,
            lastUsedAt: DateTime(2026, 12, 5),
          ),
          CurrencyUsageStat(
            currencyCode: 'EUR',
            usageCount: 2,
            lastUsedAt: DateTime(2026, 12, 4),
          ),
        ],
      );

      expect(ranked.map((c) => c.code).toList(), ['EUR', 'TWD', 'JPY']);
    });
  });
}
