import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/transaction/domain/exchange_triad_solver.dart';

void main() {
  final twd = CurrencyRegistry.of('TWD');
  final jpy = CurrencyRegistry.of('JPY');
  final usd = CurrencyRegistry.of('USD');

  group('ExchangeTriadSolver', () {
    test('From + To automatically computes Rate', () {
      var s = const ExchangeTriadState.empty();
      s = ExchangeTriadSolver.onFieldEdited(
        s,
        field: ExchangeInputField.spent,
        rawText: '20000',
        fromCurrency: twd,
        toCurrency: jpy,
      );
      expect(s.rateText, isEmpty);
      expect(s.derivedField, isNull);

      s = ExchangeTriadSolver.onFieldEdited(
        s,
        field: ExchangeInputField.received,
        rawText: '95000',
        fromCurrency: twd,
        toCurrency: jpy,
      );
      expect(s.rateText, '0.2105');
      expect(s.derivedField, ExchangeInputField.rate);
    });

    test('From + Rate automatically computes To rounded to minorUnitDigits', () {
      var s = const ExchangeTriadState.empty();
      s = ExchangeTriadSolver.onFieldEdited(
        s,
        field: ExchangeInputField.spent,
        rawText: '20000',
        fromCurrency: twd,
        toCurrency: jpy,
      );
      s = ExchangeTriadSolver.onFieldEdited(
        s,
        field: ExchangeInputField.rate,
        rawText: '0.21',
        fromCurrency: twd,
        toCurrency: jpy,
      );
      // 20000 / 0.21 = 95238.095... -> 95238 (JPY 0 decimals)
      expect(s.receivedText, '95238');
      expect(s.derivedField, ExchangeInputField.received);
    });

    test('To + Rate automatically computes From with 2-decimal USD precision', () {
      var s = const ExchangeTriadState.empty();
      s = ExchangeTriadSolver.onFieldEdited(
        s,
        field: ExchangeInputField.received,
        rawText: '100',
        fromCurrency: usd,
        toCurrency: jpy,
      );
      s = ExchangeTriadSolver.onFieldEdited(
        s,
        field: ExchangeInputField.rate,
        rawText: '0.0065',
        fromCurrency: usd,
        toCurrency: jpy,
      );
      // 100 * 0.0065 = 0.65 USD
      expect(s.spentText, '0.65');
      expect(s.derivedField, ExchangeInputField.spent);
    });

    test('Editing From after [From, Rate] keeps Rate anchored and updates To', () {
      var s = const ExchangeTriadState.empty();
      s = ExchangeTriadSolver.onFieldEdited(
        s,
        field: ExchangeInputField.spent,
        rawText: '20000',
        fromCurrency: twd,
        toCurrency: jpy,
      );
      s = ExchangeTriadSolver.onFieldEdited(
        s,
        field: ExchangeInputField.rate,
        rawText: '0.2',
        fromCurrency: twd,
        toCurrency: jpy,
      );
      expect(s.receivedText, '100000');

      s = ExchangeTriadSolver.onFieldEdited(
        s,
        field: ExchangeInputField.spent,
        rawText: '30000',
        fromCurrency: twd,
        toCurrency: jpy,
      );
      expect(s.rateText, '0.2');
      expect(s.receivedText, '150000');
      expect(s.derivedField, ExchangeInputField.received);
    });

    test('Clearing an anchor clears derived field without touching the other anchor', () {
      var s = ExchangeTriadSolver.fromInitialAmounts(
        spent: Money(minorUnits: 20000, currencyCode: 'TWD'),
        received: Money(minorUnits: 95000, currencyCode: 'JPY'),
      );
      expect(s.rateText, '0.2105');

      s = ExchangeTriadSolver.onFieldEdited(
        s,
        field: ExchangeInputField.received,
        rawText: '',
        fromCurrency: twd,
        toCurrency: jpy,
      );
      expect(s.spentText, '20000');
      expect(s.receivedText, '');
      expect(s.rateText, '');
      expect(s.derivedField, isNull);
    });

    test('Swapping currencies swaps spent/received and inverts rate consistently', () {
      var s = ExchangeTriadSolver.fromInitialAmounts(
        spent: Money(minorUnits: 20000, currencyCode: 'TWD'),
        received: Money(minorUnits: 100000, currencyCode: 'JPY'),
      );
      expect(s.rateText, '0.2000');

      s = ExchangeTriadSolver.onCurrenciesSwapped(
        s,
        newFromCurrency: jpy,
        newToCurrency: twd,
      );
      expect(s.spentText, '100000');
      expect(s.receivedText, '20000');
      expect(s.rateText, '5.0000');
    });
  });
}
