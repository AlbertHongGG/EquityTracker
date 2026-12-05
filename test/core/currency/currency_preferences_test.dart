import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/currency_preferences.dart';

void main() {
  group('CurrencyPreferences', () {
    test('normalizes invalid codes, deduplicates, and keeps primary first', () {
      final prefs = CurrencyPreferences.create(
        primaryCode: ' jpy ',
        enabledCodes: ['usd', 'INVALID', 'JPY', 'usd', 'eur'],
      );

      expect(prefs.primaryCode, 'JPY');
      expect(prefs.enabledCodes, ['JPY', 'USD', 'EUR']);
      expect(prefs.isPrimary('jpy'), isTrue);
      expect(prefs.isEnabled('eur'), isTrue);
      expect(prefs.summaryLabel, 'JPY · USD, EUR');
    });

    test('selectPrimary promotes new primary to first position without duplicates', () {
      final prefs = CurrencyPreferences.create(
        primaryCode: 'TWD',
        enabledCodes: ['TWD', 'JPY', 'USD'],
      );

      final updated = prefs.selectPrimary('usd');
      expect(updated.primaryCode, 'USD');
      expect(updated.enabledCodes, ['USD', 'TWD', 'JPY']);
    });

    test('setEnabled toggles secondary currencies and refuses disabling primary', () {
      final prefs = CurrencyPreferences.defaults();

      final disabledPrimary = prefs.setEnabled('TWD', false);
      expect(disabledPrimary, equals(prefs));

      final withEur = prefs.setEnabled('EUR', true);
      expect(withEur.enabledCodes, ['TWD', 'JPY', 'USD', 'EUR']);

      final withoutJpy = withEur.setEnabled('JPY', false);
      expect(withoutJpy.enabledCodes, ['TWD', 'USD', 'EUR']);
    });

    test('summaryLabel omits separator when only primary is enabled', () {
      final prefs = CurrencyPreferences.create(
        primaryCode: 'TWD',
        enabledCodes: ['TWD'],
      );
      expect(prefs.summaryLabel, 'TWD');
    });
  });
}
