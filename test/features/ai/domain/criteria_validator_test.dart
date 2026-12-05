import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/services/criteria_validator.dart';

void main() {
  const validator = CriteriaValidator();
  const validCategories = {'cat_food', 'cat_traffic'};

  group('CriteriaValidator Tests', () {
    test('過濾幻覺分類 ID 後若無其他條件，應判定為不合法', () {
      const raw = TransactionQueryCriteria(
        categoryIds: ['non_existent_cat'],
      );

      final result = validator.validate(raw, validCategoryIds: validCategories);
      expect(result, isA<CriteriaInvalid>());
    });

    test('僅有 isExpense 單一條件時應判定為不合法（防全表誤刪）', () {
      const raw = TransactionQueryCriteria(isExpense: true);

      final result = validator.validate(raw, validCategoryIds: validCategories);
      expect(result, isA<CriteriaInvalid>());
    });

    test('起訖日期反轉時應判定為不合法', () {
      final raw = TransactionQueryCriteria(
        startDate: DateTime(2026, 11, 28),
        endDate: DateTime(2026, 11, 20),
      );

      final result = validator.validate(raw, validCategoryIds: validCategories);
      expect(result, isA<CriteriaInvalid>());
      expect((result as CriteriaInvalid).reason, contains('起訖日期'));
    });

    test('金額上下限矛盾或負數時應判定為不合法', () {
      const reversedAmount = TransactionQueryCriteria(
        minAmount: 500,
        maxAmount: 100,
      );
      expect(
        validator.validate(reversedAmount, validCategoryIds: validCategories),
        isA<CriteriaInvalid>(),
      );

      const negativeAmount = TransactionQueryCriteria(minAmount: -10);
      expect(
        validator.validate(negativeAmount, validCategoryIds: validCategories),
        isA<CriteriaInvalid>(),
      );
    });

    test('合法條件應通過驗證並自動淨化無效分類 ID 與空白關鍵字', () {
      final raw = TransactionQueryCriteria(
        startDate: DateTime(2026, 11, 20),
        endDate: DateTime(2026, 11, 27),
        categoryIds: const ['cat_food', 'hallucinated_id', 'cat_food'],
        keyword: '  星巴克  ',
      );

      final result = validator.validate(raw, validCategoryIds: validCategories);
      expect(result, isA<CriteriaValid>());

      final sanitized = (result as CriteriaValid).criteria;
      expect(sanitized.categoryIds, ['cat_food']);
      expect(sanitized.keyword, '星巴克');
    });

    test('支援驗證並正規化 currencyCode，拒絕非法幣別代碼', () {
      const validRaw = TransactionQueryCriteria(
        categoryIds: ['cat_food'],
        currencyCode: ' twd ',
      );
      final validRes = validator.validate(
        validRaw,
        validCategoryIds: validCategories,
      );
      expect(validRes, isA<CriteriaValid>());
      expect((validRes as CriteriaValid).criteria.currencyCode, 'TWD');

      const invalidRaw = TransactionQueryCriteria(
        categoryIds: ['cat_food'],
        currencyCode: 'XYZ',
      );
      final invalidRes = validator.validate(
        invalidRaw,
        validCategoryIds: validCategories,
      );
      expect(invalidRes, isA<CriteriaInvalid>());
      expect((invalidRes as CriteriaInvalid).reason, contains('不支援的幣別代碼'));
    });
  });
}
