import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/merchant_info.dart';
import 'package:equity_tracker/features/transaction/data/transaction_details_draft.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

void main() {
  group('MerchantInfo', () {
    test('normalizes whitespace-only values to null and counts filled fields', () {
      const info = MerchantInfo(
        name: '  京站實業股份有限公司  ',
        taxId: '   ',
        address: '台北市大同區承德路一段1號',
      );

      final normalized = info.normalized;
      expect(normalized.name, '京站實業股份有限公司');
      expect(normalized.taxId, isNull);
      expect(normalized.address, '台北市大同區承德路一段1號');
      expect(normalized.isEmpty, isFalse);
      expect(normalized.isNotEmpty, isTrue);
      expect(normalized.filledCount, 2);
    });

    test('empty instance reports isEmpty true and filledCount 0', () {
      const info = MerchantInfo.empty();
      expect(info.isEmpty, isTrue);
      expect(info.isNotEmpty, isFalse);
      expect(info.filledCount, 0);
    });

    test('serializes to and from map cleanly', () {
      const info = MerchantInfo(
        name: '台灣電力公司',
        taxId: '03795904',
        address: '台北市羅斯福路三段242號',
      );
      final map = info.toMap();
      expect(map, {
        'merchantName': '台灣電力公司',
        'taxId': '03795904',
        'address': '台北市羅斯福路三段242號',
      });

      final restored = MerchantInfo.fromMap(map);
      expect(restored, info);
    });
  });

  group('TransactionModel with MerchantInfo', () {
    test('round-trips through toMap and fromMap including clearing merchantInfo', () {
      final now = DateTime(2026, 10, 4, 15, 0);
      final tx = TransactionModel(
        id: 1,
        title: '停車費',
        type: TransactionType.expense,
        money: Money(minorUnits: 15, currencyCode: 'TWD'),
        categoryId: 'cat-1',
        date: now,
        createdAt: now,
        note: '停車費 x1',
        merchantInfo: const MerchantInfo(
          name: '京站實業股份有限公司',
          taxId: '28479522',
          address: '台北市大同區承德路一段1號',
        ),
      );

      final map = tx.toMap();
      expect(map['merchantName'], '京站實業股份有限公司');
      expect(map['taxId'], '28479522');
      expect(map['address'], '台北市大同區承德路一段1號');

      final restored = TransactionModel.fromMap(map);
      expect(restored.merchantInfo, tx.merchantInfo);
      expect(restored.note, '停車費 x1');

      final cleared = restored.copyWith(merchantInfo: const MerchantInfo.empty());
      expect(cleared.merchantInfo.isEmpty, isTrue);
      expect(cleared.toMap()['merchantName'], isNull);
    });
  });

  group('TransactionDetailsDraft', () {
    test('tracks filledCount and hasAnyValue across note and merchantInfo', () {
      const emptyDraft = TransactionDetailsDraft();
      expect(emptyDraft.hasAnyValue, isFalse);
      expect(emptyDraft.filledCount, 0);

      const draft = TransactionDetailsDraft(
        note: '  停車費 x1  ',
        merchantInfo: MerchantInfo(
          name: '京站實業',
          taxId: '28479522',
        ),
      );
      final norm = draft.normalized;
      expect(norm.note, '停車費 x1');
      expect(norm.hasAnyValue, isTrue);
      expect(norm.filledCount, 3);
    });
  });
}
