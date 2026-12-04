import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_merchant_info.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/services/merchant_grouper.dart';

void main() {
  const grouper = MerchantGrouper();
  Money twd(int units) => Money(minorUnits: units, currencyCode: 'TWD');

  group('MerchantGrouper Tests', () {
    test('cleanLegalName 能移除公司法人與分公司編號冗詞', () {
      expect(
        MerchantGrouper.cleanLegalName('統一超商股份有限公司台北市第一五七分公司'),
        '統一超商台北市',
      );
      expect(
        MerchantGrouper.cleanLegalName('悠旅生活事業股份有限公司'),
        '悠旅生活事業',
      );
      expect(
        MerchantGrouper.cleanLegalName('全聯實業股份有限公司大安分公司'),
        '全聯實業大安',
      );
    });

    test('相同統編／營業人／地址的多筆交易會歸併為同一群組，並產生主與備援地圖查詢詞', () {
      final now = DateTime(2026, 11, 28);
      const merchant = AIMerchantInfo(
        name: '統一超商股份有限公司台北市第一五七分公司',
        taxId: '27254321',
        address: '台北市大同區大龍街100號',
      );

      final txs = [
        AITransactionSummary(
          id: 1,
          title: '統一超商股份有限公司台北市第一五七分公司',
          money: twd(39),
          categoryId: 'cat_invoice',
          date: now,
          merchantInfo: merchant,
        ),
        AITransactionSummary(
          id: 2,
          title: '統一超商股份有限公司台北市第一五七分公司',
          money: twd(65),
          categoryId: 'cat_invoice',
          date: now,
          merchantInfo: merchant,
        ),
        AITransactionSummary(
          id: 3,
          title: '悠旅生活事業股份有限公司',
          money: twd(145),
          categoryId: 'cat_invoice',
          date: now,
          merchantInfo: const AIMerchantInfo(
            name: '悠旅生活事業股份有限公司',
            taxId: '16097091',
            address: '台北市信義區忠孝東路五段8號',
          ),
        ),
      ];

      final groups = grouper.group(txs);

      expect(groups.length, 2);
      expect(groups[0].groupKey, 'G1');
      expect(groups[0].transactions.map((t) => t.id), [1, 2]);
      expect(groups[0].primaryMapQuery, '統一超商台北市 台北市大同區大龍街100號');
      expect(groups[0].fallbackMapQuery, '台北市大同區大龍街100號');

      expect(groups[1].groupKey, 'G2');
      expect(groups[1].transactions.map((t) => t.id), [3]);
      expect(groups[1].primaryMapQuery, '悠旅生活事業 台北市信義區忠孝東路五段8號');
      expect(groups[1].fallbackMapQuery, '台北市信義區忠孝東路五段8號');
    });

    test('無營業人詳情時會以標題指紋分組，完全無標題與營業人則略過', () {
      final now = DateTime(2026, 11, 28);
      final txs = [
        AITransactionSummary(
          id: 10,
          title: '台灣中油股份有限公司',
          money: twd(500),
          categoryId: 'cat_invoice',
          date: now,
        ),
        AITransactionSummary(
          id: 11,
          title: '   ',
          money: twd(100),
          categoryId: 'cat_invoice',
          date: now,
        ),
      ];

      final groups = grouper.group(txs);

      expect(groups.length, 1);
      expect(groups.first.transactions.first.id, 10);
      expect(groups.first.primaryMapQuery, '台灣中油');
      expect(groups.first.fallbackMapQuery, isNull);
    });
  });
}
