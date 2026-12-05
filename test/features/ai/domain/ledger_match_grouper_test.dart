import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/services/ledger_match_grouper.dart';

void main() {
  const grouper = LedgerMatchGrouper();
  final categories = [
    const AICategoryRef(id: 'drink', name: '飲料', isExpense: true),
    const AICategoryRef(id: 'dessert', name: '點心', isExpense: true),
  ];

  AITransactionSummary tx(int id, String title, String? note, String catId, int day) {
    return AITransactionSummary(
      id: id,
      title: title,
      note: note,
      money: Money(minorUnits: 50, currencyCode: 'TWD'),
      categoryId: catId,
      date: DateTime(2026, 12, day),
    );
  }

  group('LedgerMatchGrouper', () {
    test('依品項與備註分群並按筆數降冪排序', () {
      final list = [
        tx(1, '清心', '翡翠紅茶', 'drink', 1),
        tx(2, '清心', '翡翠紅茶', 'drink', 3),
        tx(3, '麥當勞', '檸檬紅茶', 'drink', 2),
        tx(4, '星巴克', '紅茶蛋糕', 'dessert', 4),
      ];

      final groups = grouper.group(list, categories: categories);
      expect(groups.length, 3);
      expect(groups[0].groupId, 'g0');
      expect(groups[0].displayLabel, '清心（翡翠紅茶）');
      expect(groups[0].count, 2);
      expect(groups[0].transactionIds, [1, 2]);
      expect(groups[0].categoryNames, ['飲料']);

      expect(groups[1].count, 1);
      expect(groups[2].count, 1);
    });

    test('shouldDisambiguate 僅在有關鍵字且命中 >= 2 組時回傳 true', () {
      const keywordPlan = LedgerQueryPlan(
        questionType: LedgerQuestionType.frequency,
        subjectLabel: '紅茶',
        keyword: '紅茶',
      );
      const categoryPlan = LedgerQueryPlan(
        questionType: LedgerQuestionType.frequency,
        subjectLabel: '飲料',
        categoryIds: ['drink'],
      );

      final singleGroup = grouper.group([
        tx(1, '麥當勞', null, 'drink', 1),
        tx(2, '麥當勞', null, 'drink', 2),
      ]);
      final multiGroup = grouper.group([
        tx(1, '翡翠紅茶', null, 'drink', 1),
        tx(2, '紅茶蛋糕', null, 'dessert', 2),
      ]);

      expect(grouper.shouldDisambiguate(keywordPlan, singleGroup), isFalse);
      expect(grouper.shouldDisambiguate(keywordPlan, multiGroup), isTrue);
      expect(grouper.shouldDisambiguate(categoryPlan, multiGroup), isFalse);
    });
  });
}
