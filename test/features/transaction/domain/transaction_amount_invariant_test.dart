import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

void main() {
  group('TransactionModel 金額不變量測試', () {
    test('收支交易允許 0 元（如免費贈品、全額折抵）', () {
      final expenseZero = TransactionModel.expense(
        title: '免費贈品',
        money: Money.zero('TWD'),
        categoryId: 'cat_invoice',
        date: DateTime(2026, 9, 13),
      );
      final incomeZero = TransactionModel.income(
        title: '零元入帳',
        money: Money.zero('TWD'),
        categoryId: 'cat_other',
        date: DateTime(2026, 9, 13),
      );

      expect(expenseZero.money.isZero, isTrue);
      expect(incomeZero.money.isZero, isTrue);
    });

    test('收支交易嚴格拒絕負數金額', () {
      expect(
        () => TransactionModel.expense(
          title: '負數折扣',
          money: Money(minorUnits: -98, currencyCode: 'TWD'),
          categoryId: 'cat_invoice',
          date: DateTime(2026, 9, 13),
        ),
        throwsArgumentError,
      );
    });

    test('換匯交易仍嚴格要求雙方金額皆大於 0', () {
      expect(
        () => TransactionModel.exchange(
          spent: Money.zero('TWD'),
          received: Money(minorUnits: 100, currencyCode: 'JPY'),
          date: DateTime(2026, 9, 13),
        ),
        throwsArgumentError,
      );
    });
  });
}
