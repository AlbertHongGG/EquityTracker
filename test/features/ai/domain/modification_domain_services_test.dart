import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/services/modification_plan_validator.dart';
import 'package:equity_tracker/features/ai/domain/services/modification_proposal_engine.dart';
import 'package:equity_tracker/features/ai/domain/services/modification_proposal_sanitizer.dart';

void main() {
  const validator = ModificationPlanValidator();
  const engine = ModificationProposalEngine();
  const sanitizer = ModificationProposalSanitizer();

  const categoryMap = {
    'cat_cc': '信用卡',
    'cat_inv': '發票',
    'cat_traffic': '交通',
    'cat_food': '伙食',
    'cat_drink': '飲品',
  };

  group('ModificationPlanValidator', () {
    test('缺少實質查詢條件或缺少修改內容時回傳 Invalid', () {
      final noFilter = validator.validate(
        const ModificationPlan(
          criteria: TransactionQueryCriteria(isExpense: true),
          editSpec: UniformModificationSpec(
            changes: ModificationFieldChanges(title: '高鐵'),
          ),
        ),
        validCategoryIds: categoryMap.keys.toSet(),
      );
      expect(noFilter, isA<ModificationPlanInvalid>());

      final noEdit = validator.validate(
        const ModificationPlan(
          criteria: TransactionQueryCriteria(categoryIds: ['cat_cc'], limit: 2),
          editSpec: UniformModificationSpec(
            changes: ModificationFieldChanges(),
          ),
        ),
        validCategoryIds: categoryMap.keys.toSet(),
      );
      expect(noEdit, isA<ModificationPlanInvalid>());
    });

    test('拒絕負數金額並將不存在的分類 ID 轉為智慧分類推論', () {
      final neg = validator.validate(
        const ModificationPlan(
          criteria: TransactionQueryCriteria(keyword: '蘇打餅乾'),
          editSpec: UniformModificationSpec(
            changes: ModificationFieldChanges(amount: -10),
          ),
        ),
        validCategoryIds: categoryMap.keys.toSet(),
      );
      expect(neg, isA<ModificationPlanInvalid>());

      final unknownCat = validator.validate(
        const ModificationPlan(
          criteria: TransactionQueryCriteria(
            categoryIds: ['cat_cc'],
            minAmount: 280,
            maxAmount: 280,
          ),
          editSpec: UniformModificationSpec(
            changes: ModificationFieldChanges(
              title: '高鐵',
              categoryId: 'hallucinated_cat',
            ),
          ),
        ),
        validCategoryIds: categoryMap.keys.toSet(),
      );
      expect(unknownCat, isA<ModificationPlanValid>());
      final valid = unknownCat as ModificationPlanValid;
      final spec = valid.editSpec as UniformModificationSpec;
      expect(spec.changes.categoryId, isNull);
      expect(spec.changes.needsCategoryInference, isTrue);
    });
  });

  group('ModificationProposalEngine & Sanitizer', () {
    final ccTx1 = AITransactionSummary(
      id: 1,
      title: '玉山銀行',
      note: '原備註不可動',
      money: Money(minorUnits: 280, currencyCode: 'TWD'),
      categoryId: 'cat_cc',
      date: DateTime(2026, 12, 10),
    );
    final crackerTx = AITransactionSummary(
      id: 2,
      title: '全聯福利中心',
      note: '蘇打餅乾',
      money: Money(minorUnits: 29, currencyCode: 'TWD'),
      categoryId: 'cat_food',
      date: DateTime(2026, 10, 20),
    );

    test('範例 3：單純改金額 29→33 應走 0ms 確定論快路徑且不動其他欄位', () {
      const spec = UniformModificationSpec(
        changes: ModificationFieldChanges(amount: 33),
      );
      expect(
        engine.shouldUseProposalAgent(
          matched: [crackerTx],
          editSpec: spec,
          categoryIdToName: categoryMap,
        ),
        isFalse,
      );

      final allowed = engine.buildAllowedFieldsMap(
        matched: [crackerTx],
        editSpec: spec,
        categoryIdToName: categoryMap,
      );
      final raw = engine.buildDeterministicRawPatches(
        matched: [crackerTx],
        editSpec: spec,
      );
      final proposals = sanitizer.sanitize(
        rawPatches: raw,
        matchedById: {crackerTx.id: crackerTx},
        allowedFieldsByTxId: allowed,
        validCategoryIdToName: categoryMap,
      );

      expect(proposals, hasLength(1));
      expect(proposals.first.changedFields, {ModificationField.amount});
      expect(proposals.first.update.money, Money(minorUnits: 33, currencyCode: 'TWD'));
      expect(proposals.first.update.title, isNull);
      expect(proposals.first.update.note, isNull);
      expect(proposals.first.update.categoryId, isNull);
    });

    test('範例 1/2：信用卡帳目改為高鐵時自動授權智慧分類，且嚴格攔截 LLM 擅自修改 note', () {
      const spec = UniformModificationSpec(
        changes: ModificationFieldChanges(title: '高鐵'),
      );
      expect(
        engine.shouldUseProposalAgent(
          matched: [ccTx1],
          editSpec: spec,
          categoryIdToName: categoryMap,
        ),
        isTrue,
      );

      final allowed = engine.buildAllowedFieldsMap(
        matched: [ccTx1],
        editSpec: spec,
        categoryIdToName: categoryMap,
      );
      expect(allowed[ccTx1.id], {
        ModificationField.title,
        ModificationField.category,
      });

      // 模擬 LLM 幻覺：擅自回傳了 note 與非法 categoryId 的情境
      final proposals = sanitizer.sanitize(
        rawPatches: const [
          RawProposalPatch(
            transactionId: 1,
            title: '高鐵',
            note: 'LLM 擅自亂改的備註',
            categoryId: 'cat_traffic',
          ),
        ],
        matchedById: {ccTx1.id: ccTx1},
        allowedFieldsByTxId: allowed,
        validCategoryIdToName: categoryMap,
      );

      expect(proposals, hasLength(1));
      final p = proposals.first;
      expect(p.changedFields, {
        ModificationField.title,
        ModificationField.category,
      });
      expect(p.update.title, '高鐵');
      expect(p.update.categoryId, 'cat_traffic');
      expect(p.update.note, isNull); // 嚴格攔截！
      expect(p.afterNote, '原備註不可動');
    });

    test('Cycle B：支援剔除、微調覆寫與兩筆順序互換', () {
      final ccTx2 = AITransactionSummary(
        id: 10,
        title: '信用卡消費',
        money: Money(minorUnits: 45, currencyCode: 'TWD'),
        categoryId: 'cat_cc',
        date: DateTime(2026, 12, 9),
      );
      final ccTx3 = AITransactionSummary(
        id: 11,
        title: '信用卡消費',
        money: Money(minorUnits: 25, currencyCode: 'TWD'),
        categoryId: 'cat_cc',
        date: DateTime(2026, 12, 11),
      );

      final initial = sanitizer.sanitize(
        rawPatches: const [
          RawProposalPatch(
            transactionId: 11,
            title: '全聯',
            note: '舒跑',
            amount: 25,
            categoryId: 'cat_drink',
          ),
          RawProposalPatch(
            transactionId: 10,
            title: '50嵐',
            note: '四季春',
            amount: 45,
            categoryId: 'cat_drink',
          ),
        ],
        matchedById: {11: ccTx3, 10: ccTx2},
        allowedFieldsByTxId: {
          11: ModificationField.values.toSet(),
          10: ModificationField.values.toSet(),
        },
        validCategoryIdToName: categoryMap,
      );

      final swapped = sanitizer.swapProposals(
        current: initial,
        firstTxId: 11,
        secondTxId: 10,
        validCategoryIdToName: categoryMap,
      );
      expect(swapped.firstWhere((p) => p.transactionId == 11).afterTitle, '50嵐');
      expect(swapped.firstWhere((p) => p.transactionId == 10).afterTitle, '全聯');

      final excluded = sanitizer.excludeByIds(swapped, {10});
      expect(excluded, hasLength(1));
      expect(excluded.first.transactionId, 11);
    });
  });
}
