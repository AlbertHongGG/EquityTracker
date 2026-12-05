import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/services/ledger_analytics_engine.dart';
import 'package:equity_tracker/features/ai/domain/services/ledger_report_card_builder.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 5);
  final engine = LedgerAnalyticsEngine(nowProvider: () => fixedNow);
  const builder = LedgerReportCardBuilder();

  AITransactionSummary tx(int id, int minor, DateTime date) =>
      AITransactionSummary(
        id: id,
        title: '春宅',
        money: Money(minorUnits: minor, currencyCode: 'TWD'),
        categoryId: 'drink',
        date: date,
      );

  group('LedgerReportCardBuilder', () {
    test('單一面向 firstOccurrence：單一焦點 + 歷史軌跡 + 僅列 [首次] 關鍵紀錄', () {
      final report = engine.analyze(
        plan: const LedgerQueryPlan(
          aspects: {LedgerQueryAspect.firstOccurrence},
          subjectLabel: '春宅',
          keyword: '春宅',
        ),
        transactions: [
          tx(1, 60, DateTime(2025, 11, 30)),
          tx(2, 80, DateTime(2026, 7, 27)),
        ],
      );

      final card = builder.build(report);
      expect(card.renderAsStandaloneMessage, isTrue);
      expect(card.reportSubtitle, '歷史軌跡');
      expect(card.focusItems.length, 1);
      expect(card.focusItems.single.label, '首次消費');
      expect(card.focusItems.single.value, '2025/11/30');
      expect(card.monthlyTrend, isEmpty);
      expect(card.keyRecordsTitle, '關鍵紀錄');
      expect(card.keyRecords.length, 1);
      expect(card.keyRecords.single.tags, ['首次']);
    });

    test('複合面向 firstOccurrence + lastOccurrence：雙焦點對等並排 + 去重輔助列 + [首次][最近]', () {
      final report = engine.analyze(
        plan: const LedgerQueryPlan(
          aspects: {
            LedgerQueryAspect.firstOccurrence,
            LedgerQueryAspect.lastOccurrence,
          },
          subjectLabel: '春宅',
          keyword: '春宅',
        ),
        transactions: [
          tx(1, 60, DateTime(2025, 11, 30)),
          tx(2, 80, DateTime(2026, 7, 27)),
        ],
      );

      final card = builder.build(report);
      expect(card.reportSubtitle, '歷史軌跡');
      expect(card.focusItems.map((f) => f.label).toList(), ['首次消費', '最近一次']);
      expect(card.secondaryStats.map((s) => s.label).toList(), ['累計次數', '累計金額']);
      expect(card.keyRecords.length, 2);
      expect(card.keyRecords[0].tags, ['首次']);
      expect(card.keyRecords[1].tags, ['最近']);
    });

    test('僅有一筆紀錄且同時問首次與最近一次：合併標籤為 首次 · 最近 不重複列兩筆', () {
      final report = engine.analyze(
        plan: const LedgerQueryPlan(
          aspects: {
            LedgerQueryAspect.firstOccurrence,
            LedgerQueryAspect.lastOccurrence,
          },
          subjectLabel: '春宅',
          keyword: '春宅',
        ),
        transactions: [
          tx(1, 60, DateTime(2026, 12, 1)),
        ],
      );

      final card = builder.build(report);
      expect(card.keyRecords.length, 1);
      expect(card.keyRecords.single.combinedTagLabel, '首次 · 最近');
    });

    test('複合面向 frequency + spending：雙焦點 + 近3月趨勢條 + 最高紀錄', () {
      final report = engine.analyze(
        plan: const LedgerQueryPlan(
          aspects: {
            LedgerQueryAspect.frequency,
            LedgerQueryAspect.spending,
          },
          subjectLabel: '春宅',
          keyword: '春宅',
        ),
        transactions: [
          tx(1, 60, DateTime(2026, 11, 10)),
          tx(2, 120, DateTime(2026, 12, 1)),
          tx(3, 50, DateTime(2026, 12, 4)),
        ],
      );

      final card = builder.build(report);
      expect(card.reportSubtitle, '消費分析報告');
      expect(card.focusItems.map((f) => f.label).toList(), ['近 30 天', '累計花費']);
      expect(card.monthlyTrend.length, 3);
      expect(card.keyRecordsTitle, '關鍵紀錄');
      expect(card.keyRecords.single.tags, ['最高']);
      expect(card.keyRecords.single.transaction.id, 2);
    });
  });
}
