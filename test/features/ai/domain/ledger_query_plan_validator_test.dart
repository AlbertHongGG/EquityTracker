import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/services/ledger_query_plan_validator.dart';

void main() {
  const validator = LedgerQueryPlanValidator();
  final categories = [
    const AICategoryRef(id: 'food', name: '餐飲', isExpense: true),
    const AICategoryRef(id: 'drink', name: '飲料', isExpense: true),
  ];

  group('LedgerQueryPlanValidator', () {
    test('保留有效分類 ID 並剔除幻覺分類 ID', () {
      const plan = LedgerQueryPlan(
        questionType: LedgerQuestionType.frequency,
        subjectLabel: '飲料',
        categoryIds: ['drink', 'fake_cat', 'drink'],
        isExpense: true,
      );

      final result = validator.validate(plan, validCategories: categories);
      expect(result, isA<LedgerQueryPlanValid>());
      final valid = result as LedgerQueryPlanValid;
      expect(valid.plan.categoryIds, ['drink']);
    });

    test('自動交換反轉的起訖日期並正規化空白關鍵字', () {
      final plan = LedgerQueryPlan(
        questionType: LedgerQuestionType.spendingSummary,
        subjectLabel: '   ',
        keyword: '  星巴克  ',
        startDate: DateTime(2026, 12, 5),
        endDate: DateTime(2026, 11, 1),
      );

      final result = validator.validate(plan, validCategories: categories);
      expect(result, isA<LedgerQueryPlanValid>());
      final valid = (result as LedgerQueryPlanValid).plan;
      expect(valid.keyword, '星巴克');
      expect(valid.subjectLabel, '星巴克');
      expect(valid.startDate, DateTime(2026, 11, 1));
      expect(valid.endDate, DateTime(2026, 12, 5));
    });

    test('無實質篩選條件（僅有 isExpense）時拒絕執行', () {
      const plan = LedgerQueryPlan(
        questionType: LedgerQuestionType.generalLookup,
        subjectLabel: '全部',
        categoryIds: ['unknown_id'],
        isExpense: true,
      );

      final result = validator.validate(plan, validCategories: categories);
      expect(result, isA<LedgerQueryPlanInvalid>());
    });
  });
}
