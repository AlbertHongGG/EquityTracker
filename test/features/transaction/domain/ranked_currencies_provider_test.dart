import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:equity_tracker/core/currency/currency_usage_scope.dart';
import 'package:equity_tracker/core/currency/currency_usage_stat.dart';
import 'package:equity_tracker/core/providers/shared_prefs_provider.dart';
import 'package:equity_tracker/features/settings/providers/settings_notifier.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

void main() {
  group('rankedCurrenciesProvider', () {
    test('provides independent rankings per scope and filters to active currencies', () async {
      SharedPreferences.setMockInitialValues({
        'primary_currency_code': 'TWD',
        'enabled_currency_codes': ['TWD', 'JPY', 'USD'],
      });
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          currencyUsageStatsProvider(CurrencyUsageScope.bookkeeping).overrideWith(
            (ref) async => [
              CurrencyUsageStat(
                currencyCode: 'USD',
                usageCount: 8,
                lastUsedAt: DateTime(2026, 12, 5),
              ),
              CurrencyUsageStat(
                currencyCode: 'EUR',
                usageCount: 99, // disabled in settings -> must be excluded
                lastUsedAt: DateTime(2026, 12, 5),
              ),
            ],
          ),
          currencyUsageStatsProvider(CurrencyUsageScope.exchangeFrom).overrideWith(
            (ref) async => [
              CurrencyUsageStat(
                currencyCode: 'TWD',
                usageCount: 12,
                lastUsedAt: DateTime(2026, 12, 5),
              ),
            ],
          ),
          currencyUsageStatsProvider(CurrencyUsageScope.exchangeTo).overrideWith(
            (ref) async => [
              CurrencyUsageStat(
                currencyCode: 'JPY',
                usageCount: 15,
                lastUsedAt: DateTime(2026, 12, 5),
              ),
            ],
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(settingsNotifierProvider.future);

      final bookkeeping = await container.read(
        rankedCurrenciesProvider(CurrencyUsageScope.bookkeeping).future,
      );
      final exchangeFrom = await container.read(
        rankedCurrenciesProvider(CurrencyUsageScope.exchangeFrom).future,
      );
      final exchangeTo = await container.read(
        rankedCurrenciesProvider(CurrencyUsageScope.exchangeTo).future,
      );

      expect(bookkeeping.map((c) => c.code).toList(), ['USD', 'TWD', 'JPY']);
      expect(exchangeFrom.map((c) => c.code).toList(), ['TWD', 'JPY', 'USD']);
      expect(exchangeTo.map((c) => c.code).toList(), ['JPY', 'TWD', 'USD']);
    });
  });
}
