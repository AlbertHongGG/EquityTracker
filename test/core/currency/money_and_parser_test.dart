import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/currency_exceptions.dart';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/currency/money_input_parser.dart';

void main() {
  group('CurrencyRegistry', () {
    test('normalizes lowercase codes and resolves metadata', () {
      final twd = CurrencyRegistry.of(' twd ');
      expect(twd.code, 'TWD');
      expect(twd.minorUnitDigits, 0);

      final usd = CurrencyRegistry.of('usd');
      expect(usd.code, 'USD');
      expect(usd.minorUnitDigits, 2);
      expect(usd.minorUnitsPerMajor, 100);
    });

    test('throws UnsupportedCurrencyException for unknown code', () {
      expect(
        () => CurrencyRegistry.of('XYZ'),
        throwsA(isA<UnsupportedCurrencyException>()),
      );
      expect(CurrencyRegistry.tryOf('XYZ'), isNull);
    });
  });

  group('Money', () {
    test('supports same-currency arithmetic', () {
      final a = Money(minorUnits: 1250, currencyCode: 'USD');
      final b = Money(minorUnits: 375, currencyCode: 'USD');
      expect((a + b).minorUnits, 1625);
      expect((a - b).minorUnits, 875);
      expect(a.negated().minorUnits, -1250);
    });

    test('throws CurrencyMismatchException on cross-currency operations', () {
      final twd = Money(minorUnits: 1000, currencyCode: 'TWD');
      final jpy = Money(minorUnits: 1000, currencyCode: 'JPY');
      expect(() => twd + jpy, throwsA(isA<CurrencyMismatchException>()));
      expect(() => twd - jpy, throwsA(isA<CurrencyMismatchException>()));
      expect(
        () => twd.compareTo(jpy),
        throwsA(isA<CurrencyMismatchException>()),
      );
    });
  });

  group('MoneyInputParser', () {
    test('parses 2-decimal currencies without floating point precision loss', () {
      expect(MoneyInputParser.parse('19.99', 'USD').minorUnits, 1999);
      expect(MoneyInputParser.parse('12.5', 'USD').minorUnits, 1250);
      expect(MoneyInputParser.parse('0.01', 'USD').minorUnits, 1);
      expect(MoneyInputParser.parse('1,234.50', 'EUR').minorUnits, 123450);
      expect(MoneyInputParser.fromMajorNum(19.99, 'USD').minorUnits, 1999);
    });

    test('rejects decimals for 0-digit currencies and >2 decimals for USD', () {
      expect(
        () => MoneyInputParser.parse('100.5', 'TWD'),
        throwsA(isA<InvalidMoneyFormatException>()),
      );
      expect(
        () => MoneyInputParser.parse('100.50', 'JPY'),
        throwsA(isA<InvalidMoneyFormatException>()),
      );
      expect(
        () => MoneyInputParser.parse('12.345', 'USD'),
        throwsA(isA<InvalidMoneyFormatException>()),
      );
      expect(MoneyInputParser.tryParse('', 'TWD'), isNull);
    });
  });

  group('CurrencyFormatter', () {
    test('formats minor units properly per currency', () {
      final twd = Money(minorUnits: 20000, currencyCode: 'TWD');
      final jpy = Money(minorUnits: 95000, currencyCode: 'JPY');
      final usd = Money(minorUnits: 1250, currencyCode: 'USD');

      expect(CurrencyFormatter.format(twd), 'NT\$20,000');
      expect(CurrencyFormatter.formatSigned(jpy, isPositive: true), '+¥95,000');
      expect(CurrencyFormatter.format(usd), 'US\$12.50');
      expect(CurrencyFormatter.toEditableText(usd), '12.5');
      expect(
        CurrencyFormatter.toEditableText(
          Money(minorUnits: 1200, currencyCode: 'USD'),
        ),
        '12',
      );
    });
  });
}
