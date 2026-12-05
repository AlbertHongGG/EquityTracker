import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';

void main() {
  group('TransactionQueryCriteria & Patch Tests', () {
    test('全空條件與僅有 isExpense 時 hasSubstantiveFilter 為 false', () {
      const empty = TransactionQueryCriteria();
      expect(empty.hasSubstantiveFilter, isFalse);
      expect(empty.hasAnyFilter, isFalse);

      const blankKeyword = TransactionQueryCriteria(keyword: '   ');
      expect(blankKeyword.hasSubstantiveFilter, isFalse);

      const expenseOnly = TransactionQueryCriteria(isExpense: true);
      expect(expenseOnly.hasSubstantiveFilter, isFalse);
      expect(expenseOnly.hasAnyFilter, isTrue);

      const currencyOnly = TransactionQueryCriteria(currencyCode: 'TWD');
      expect(currencyOnly.hasSubstantiveFilter, isFalse);
      expect(currencyOnly.hasAnyFilter, isTrue);
    });

    test('任一實質條件存在時 hasSubstantiveFilter 為 true', () {
      expect(
        TransactionQueryCriteria(startDate: DateTime(2026, 11, 1))
            .hasSubstantiveFilter,
        isTrue,
      );
      expect(
        const TransactionQueryCriteria(categoryIds: ['food'])
            .hasSubstantiveFilter,
        isTrue,
      );
      expect(
        const TransactionQueryCriteria(minAmount: 100).hasSubstantiveFilter,
        isTrue,
      );
      expect(
        const TransactionQueryCriteria(keyword: '星巴克').hasSubstantiveFilter,
        isTrue,
      );
    });

    test('fromJson 解析僅含日期的字串時自動補齊起訖時間邊界', () {
      final criteria = TransactionQueryCriteria.fromJson({
        'start_date': '2026-11-01',
        'end_date': '2026-11-15',
        'category_ids': ['food', 'drink'],
        'min_amount': 50,
        'max_amount': '500',
        'keyword': '  咖啡  ',
        'is_expense': true,
        'currency_code': ' twd ',
      });

      expect(criteria.startDate, DateTime(2026, 11, 1, 0, 0, 0));
      expect(criteria.endDate, DateTime(2026, 11, 15, 23, 59, 59, 999));
      expect(criteria.categoryIds, ['food', 'drink']);
      expect(criteria.minAmount, 50);
      expect(criteria.maxAmount, 500);
      expect(criteria.keyword, '咖啡');
      expect(criteria.isExpense, isTrue);
      expect(criteria.currencyCode, 'TWD');
    });

    test('applyPatch 疊加新條件時 100% 保留未變動的舊欄位', () {
      final original = TransactionQueryCriteria(
        startDate: DateTime(2026, 11, 20),
        endDate: DateTime(2026, 11, 27, 23, 59, 59),
        isExpense: true,
      );

      final patched = original.applyPatch(
        const TransactionQueryPatch(
          categoryIds: ['cat_food'],
          minAmount: 100,
        ),
      );

      expect(patched.startDate, original.startDate);
      expect(patched.endDate, original.endDate);
      expect(patched.isExpense, isTrue);
      expect(patched.categoryIds, ['cat_food']);
      expect(patched.minAmount, 100);
    });

    test('applyPatch 支援顯式清除指定欄位而不影響其他欄位', () {
      final original = TransactionQueryCriteria(
        startDate: DateTime(2026, 11, 20),
        endDate: DateTime(2026, 11, 27, 23, 59, 59),
        categoryIds: const ['cat_food'],
        keyword: '星巴克',
        minAmount: 100,
        currencyCode: 'TWD',
      );

      final patched = original.applyPatch(
        const TransactionQueryPatch(
          clearCategories: true,
          clearKeyword: true,
          clearCurrencyCode: true,
        ),
      );

      expect(patched.startDate, original.startDate);
      expect(patched.endDate, original.endDate);
      expect(patched.minAmount, 100);
      expect(patched.categoryIds, isEmpty);
      expect(patched.keyword, isNull);
      expect(patched.currencyCode, isNull);
    });

    test('TransactionQueryPatch.fromJson 正確解析與判斷 isEmpty', () {
      expect(TransactionQueryPatch.fromJson(const {}).isEmpty, isTrue);

      final patch = TransactionQueryPatch.fromJson({
        'start_date': '2026-11-27',
        'end_date': '2026-11-27',
        'clear_categories': true,
        'currency_code': 'jpy',
      });
      expect(patch.isEmpty, isFalse);
      expect(patch.startDate, DateTime(2026, 11, 27, 0, 0, 0));
      expect(patch.endDate, DateTime(2026, 11, 27, 23, 59, 59, 999));
      expect(patch.clearCategories, isTrue);
      expect(patch.currencyCode, 'JPY');
    });
  });
}
