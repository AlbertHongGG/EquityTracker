import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

void main() {
  final sampleDate = DateTime(2026, 12, 4, 18, 30);

  group('TransactionModel invariants', () {
    test('creates valid expense and round-trips through map', () {
      final tx = TransactionModel.expense(
        id: 1,
        title: '一蘭拉麵',
        money: Money(minorUnits: 1080, currencyCode: 'JPY'),
        categoryId: 'cat_food',
        date: sampleDate,
        createdAt: sampleDate,
      );

      final restored = TransactionModel.fromMap(tx.toMap());
      expect(restored.type, TransactionType.expense);
      expect(restored.money, Money(minorUnits: 1080, currencyCode: 'JPY'));
      expect(restored.categoryId, 'cat_food');
      expect(restored.exchangeDetail, isNull);
      expect(restored.signedBalanceImpactFor('JPY')?.minorUnits, -1080);
      expect(restored.signedBalanceImpactFor('TWD'), isNull);
    });

    test('creates valid exchange and computes bidirectional impact and rates', () {
      final ex = TransactionModel.exchange(
        id: 2,
        title: '台銀結匯',
        spent: Money(minorUnits: 20000, currencyCode: 'TWD'),
        received: Money(minorUnits: 95000, currencyCode: 'JPY'),
        date: sampleDate,
        createdAt: sampleDate,
      );

      expect(ex.isExchange, isTrue);
      expect(ex.involvesCurrency('TWD'), isTrue);
      expect(ex.involvesCurrency('JPY'), isTrue);
      expect(ex.involvesCurrency('USD'), isFalse);

      expect(ex.signedBalanceImpactFor('TWD')?.minorUnits, -20000);
      expect(ex.signedBalanceImpactFor('JPY')?.minorUnits, 95000);
      expect(ex.signedBalanceImpactFor('USD'), isNull);

      final detail = ex.exchangeDetail!;
      expect(detail.ratePerSpentUnit(ex.money), closeTo(4.75, 0.0001));
      expect(detail.ratePerReceivedUnit(ex.money), closeTo(0.2105, 0.0001));
      expect(detail.formatQuote(ex.money), '1 JPY = 0.2105 TWD');
      expect(
        detail.formatQuote(ex.money, inverse: true),
        '1 TWD = 4.7500 JPY',
      );

      final restored = TransactionModel.fromMap(ex.toMap());
      expect(restored.type, TransactionType.exchange);
      expect(restored.money, Money(minorUnits: 20000, currencyCode: 'TWD'));
      expect(
        restored.exchangeDetail?.received,
        Money(minorUnits: 95000, currencyCode: 'JPY'),
      );
      expect(restored.categoryId, isNull);
    });

    test('rejects invalid states (same currency exchange, negative amount, missing category)', () {
      expect(
        () => TransactionModel.exchange(
          spent: Money(minorUnits: 1000, currencyCode: 'TWD'),
          received: Money(minorUnits: 1000, currencyCode: 'TWD'),
          date: sampleDate,
        ),
        throwsArgumentError,
      );

      expect(
        () => TransactionModel.expense(
          money: Money(minorUnits: -100, currencyCode: 'TWD'),
          categoryId: 'cat_food',
          date: sampleDate,
        ),
        throwsArgumentError,
      );

      expect(
        () => TransactionModel.expense(
          money: Money(minorUnits: 100, currencyCode: 'TWD'),
          categoryId: '',
          date: sampleDate,
        ),
        throwsArgumentError,
      );
    });
  });
}
