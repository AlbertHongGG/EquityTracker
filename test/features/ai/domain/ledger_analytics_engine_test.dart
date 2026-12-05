import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_analytics_report.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/services/ledger_analytics_engine.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 5, 14, 0);
  final engine = LedgerAnalyticsEngine(nowProvider: () => fixedNow);

  AITransactionSummary tx({
    required int id,
    required String title,
    required int minorUnits,
    required DateTime date,
    String currencyCode = 'TWD',
  }) {
    return AITransactionSummary(
      id: id,
      title: title,
      money: Money(minorUnits: minorUnits, currencyCode: currencyCode),
      categoryId: 'food',
      date: date,
    );
  }

  group('LedgerAnalyticsEngine', () {
    test('空資料回傳零統計報告', () {
      const plan = LedgerQueryPlan(
        aspects: {LedgerQueryAspect.lastOccurrence},
        subjectLabel: '拉麵',
        keyword: '拉麵',
      );
      final report = engine.analyze(plan: plan, transactions: const []);
      expect(report.totalCount, 0);
      expect(report.firstTransaction, isNull);
      expect(report.lastTransaction, isNull);
      expect(report.currencyStats, isEmpty);
      expect(report.frequency.level, FrequencyLevel.rare);
    });

    test('精確計算首末次、距今天數、近 7/30/90 天次數、月趨勢與高頻等級', () {
      const plan = LedgerQueryPlan(
        aspects: {LedgerQueryAspect.frequency},
        subjectLabel: '50嵐',
        keyword: '50嵐',
      );

      // 近 30 天（11/6 ~ 12/5）共 12 筆，觸發 veryHigh
      final txs = <AITransactionSummary>[
        tx(id: 1, title: '50嵐', minorUnits: 50, date: DateTime(2026, 10, 10)),
        for (var i = 0; i < 12; i++)
          tx(
            id: i + 2,
            title: '50嵐',
            minorUnits: 60,
            date: DateTime(2026, 12, 5).subtract(Duration(days: i * 2)),
          ),
      ];

      final report = engine.analyze(plan: plan, transactions: txs);
      expect(report.totalCount, 13);
      expect(report.firstTransaction?.id, 1);
      expect(report.lastTransaction?.id, 2);
      expect(report.daysSinceLast, 0);
      expect(report.daysSinceFirst, 56);
      expect(report.frequency.countLast7Days, 4); // 12/5, 12/3, 12/1, 11/29
      expect(report.frequency.countLast30Days, 12);
      expect(report.frequency.countLast90Days, 13);
      expect(report.frequency.level, FrequencyLevel.veryHigh);
      expect(report.frequency.recentMonthlyCounts, {
        '2026-10': 1,
        '2026-11': 9,
        '2026-12': 3,
      });
      expect(report.currencyStats.single.total.minorUnits, 50 + 12 * 60);
    });

    test('多幣別嚴格分開統計且不跨幣別相加', () {
      const plan = LedgerQueryPlan(
        aspects: {LedgerQueryAspect.spending},
        subjectLabel: '星巴克',
        keyword: '星巴克',
      );
      final txs = [
        tx(id: 1, title: '星巴克', minorUnits: 150, date: DateTime(2026, 11, 1), currencyCode: 'TWD'),
        tx(id: 2, title: '星巴克', minorUnits: 200, date: DateTime(2026, 11, 10), currencyCode: 'TWD'),
        tx(id: 3, title: '星巴克', minorUnits: 650, date: DateTime(2026, 12, 1), currencyCode: 'JPY'),
      ];

      final report = engine.analyze(plan: plan, transactions: txs);
      expect(report.currencyStats.length, 2);
      expect(report.currencyStats[0].currencyCode, 'TWD');
      expect(report.currencyStats[0].total.minorUnits, 350);
      expect(report.currencyStats[1].currencyCode, 'JPY');
      expect(report.currencyStats[1].total.minorUnits, 650);
    });

    test('firstOccurrence 優先挑選最早紀錄作為證據樣本', () {
      const plan = LedgerQueryPlan(
        aspects: {LedgerQueryAspect.firstOccurrence},
        subjectLabel: '拉麵',
        keyword: '拉麵',
      );
      final txs = [
        for (var i = 1; i <= 10; i++)
          tx(id: i, title: '拉麵', minorUnits: 280, date: DateTime(2026, 1, i)),
      ];

      final report = engine.analyze(
        plan: plan,
        transactions: txs,
        maxEvidenceSamples: 4,
      );
      expect(report.firstTransaction?.id, 1);
      expect(report.evidenceSamples.first.id, 1);
      expect(report.evidenceSamples.length, 4);
    });
  });
}
