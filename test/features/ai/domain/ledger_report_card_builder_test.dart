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
        title: '健身',
        money: Money(minorUnits: minor, currencyCode: 'TWD'),
        categoryId: 'fitness',
        date: date,
      );

  group('LedgerReportCardBuilder (統一消費檔案卡)', () {
    test('完整產出 4 項摘要統計、3 個月趨勢與首次/最近錨點（含距今天數）', () {
      final report = engine.analyze(
        plan: const LedgerQueryPlan(
          aspects: {
            LedgerQueryAspect.firstOccurrence,
            LedgerQueryAspect.lastOccurrence,
          },
          subjectLabel: '健身',
          keyword: '健身',
        ),
        transactions: [
          tx(1, 50, DateTime(2026, 9, 15)),
          tx(2, 50, DateTime(2026, 10, 21)),
          tx(3, 50, DateTime(2026, 12, 5)),
        ],
      );

      final card = builder.build(report);
      expect(card.detachFromBubble, isTrue);
      expect(card.subjectLabel, '健身');
      expect(card.summaryStats.map((s) => s.label).toList(), [
        '累計次數',
        '近 30 天',
        '累計金額',
        '平均單筆',
      ]);
      expect(card.summaryStats[0].value, '3 次');
      expect(card.summaryStats[1].value, '1 次');
      expect(card.summaryStats[2].value, 'NT\$150');
      expect(card.summaryStats[3].value, 'NT\$50');
      expect(card.monthlyTrend.length, 3);
      expect(card.anchorRecords.length, 2);
      expect(card.anchorRecords[0].tags, ['首次']);
      expect(card.anchorRecords[0].relativeTimeLabel, '81 天前');
      expect(card.anchorRecords[1].tags, ['最近']);
      expect(card.anchorRecords[1].relativeTimeLabel, '今天');
    });

    test('僅有一筆交易時自動合併錨點標籤為 首次 · 最近 不重複顯示', () {
      final report = engine.analyze(
        plan: const LedgerQueryPlan(
          aspects: {LedgerQueryAspect.overview},
          subjectLabel: '春宅',
          keyword: '春宅',
        ),
        transactions: [
          tx(1, 60, DateTime(2026, 12, 1)),
        ],
      );

      final card = builder.build(report);
      expect(card.anchorRecords.length, 1);
      expect(card.anchorRecords.single.combinedTagLabel, '首次 · 最近');
      expect(card.anchorRecords.single.relativeTimeLabel, '4 天前');
    });
  });
}
