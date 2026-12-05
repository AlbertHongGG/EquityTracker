import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/services/criteria_label_formatter.dart';

void main() {
  const formatter = CriteriaLabelFormatter();
  const categories = [
    AICategoryRef(id: 'cat_food', name: '餐飲'),
    AICategoryRef(id: 'cat_traffic', name: '交通'),
  ];

  group('CriteriaLabelFormatter Tests', () {
    test('單一日區間格式化為 YYYY/MM/DD', () {
      final criteria = TransactionQueryCriteria(
        startDate: DateTime(2026, 11, 27, 0, 0, 0),
        endDate: DateTime(2026, 11, 27, 23, 59, 59),
      );

      expect(formatter.format(criteria, categories: categories), '2026/11/27');
    });

    test('跨日區間搭配分類與收支類型決定論組裝', () {
      final criteria = TransactionQueryCriteria(
        startDate: DateTime(2026, 11, 20),
        endDate: DateTime(2026, 11, 27, 23, 59, 59),
        categoryIds: const ['cat_food', 'cat_traffic'],
        isExpense: true,
      );

      expect(
        formatter.format(criteria, categories: categories),
        '2026/11/20 ~ 2026/11/27 的「餐飲、交通」分類、支出',
      );
    });

    test('關鍵字與金額上下限格式化', () {
      const criteria = TransactionQueryCriteria(
        keyword: '星巴克',
        minAmount: 100,
        maxAmount: 500,
      );

      expect(
        formatter.format(criteria, categories: categories),
        '包含「星巴克」、金額 \$100 ~ \$500',
      );
    });

    test('單邊日期與單邊金額格式化', () {
      final criteria = TransactionQueryCriteria(
        startDate: DateTime(2026, 11, 1),
        minAmount: 300,
      );

      expect(
        formatter.format(criteria, categories: categories),
        '2026/11/01 起 的金額 \$300 以上',
      );
    });

    test('含幣別條件時於標籤正確呈現幣別名稱與代碼', () {
      const criteria = TransactionQueryCriteria(
        categoryIds: ['cat_food'],
        currencyCode: 'twd',
        isExpense: true,
      );

      expect(
        formatter.format(criteria, categories: categories),
        '「餐飲」分類、新台幣 (TWD)、支出',
      );
    });
  });
}
