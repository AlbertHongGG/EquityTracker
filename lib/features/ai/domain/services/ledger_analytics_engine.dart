import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_analytics_report.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/services/ledger_match_grouper.dart';

/// 確定性帳本統計分析引擎 (Pure Domain Service)
///
/// 負責所有計數、時間間隔、近 7/30/90 天頻率、近 3 月趨勢、
/// 多幣別金額彙總與代表性樣本挑選，確保 LLM 回答 100% 基於精確事實。
class LedgerAnalyticsEngine {
  final DateTime Function() _now;

  LedgerAnalyticsEngine({
    DateTime Function()? nowProvider,
  }) : _now = nowProvider ?? DateTime.now;

  LedgerAnalyticsReport analyze({
    required LedgerQueryPlan plan,
    required List<AITransactionSummary> transactions,
    int maxEvidenceSamples = 6,
  }) {
    final referenceNow = _now();
    if (transactions.isEmpty) {
      return LedgerAnalyticsReport(
        subjectLabel: plan.subjectLabel,
        questionType: plan.questionType,
        referenceNow: referenceNow,
        totalCount: 0,
        uniqueDaysCount: 0,
        firstTransaction: null,
        lastTransaction: null,
        daysSinceFirst: null,
        daysSinceLast: null,
        frequency: const LedgerFrequencyMetrics(
          countLast7Days: 0,
          countLast30Days: 0,
          countLast90Days: 0,
          averageIntervalDays: null,
          averagePerWeekLast30Days: 0,
          averagePerMonth: 0,
          recentMonthlyCounts: {},
          level: FrequencyLevel.rare,
        ),
        currencyStats: const [],
        topItems: const [],
        evidenceSamples: const [],
      );
    }

    // 依日期升冪排序（同日則依 id 升冪），方便取得首末次與相鄰間隔
    final sortedAsc = List<AITransactionSummary>.from(transactions)
      ..sort((a, b) {
        final dateCmp = a.date.compareTo(b.date);
        if (dateCmp != 0) return dateCmp;
        return a.id.compareTo(b.id);
      });

    final firstTx = sortedAsc.first;
    final lastTx = sortedAsc.last;

    final todayDate = DateTime(
      referenceNow.year,
      referenceNow.month,
      referenceNow.day,
    );
    final daysSinceFirst = _calendarDaysBetween(firstTx.date, todayDate);
    final daysSinceLast = _calendarDaysBetween(lastTx.date, todayDate);

    final uniqueDays = <DateTime>{
      for (final tx in sortedAsc)
        DateTime(tx.date.year, tx.date.month, tx.date.day),
    };

    final frequency = _computeFrequency(
      sortedAsc: sortedAsc,
      todayDate: todayDate,
    );
    final currencyStats = _computeCurrencyStats(sortedAsc);
    final topItems = _computeTopItems(sortedAsc, limit: 5);
    final evidenceSamples = _pickEvidenceSamples(
      sortedAsc: sortedAsc,
      questionType: plan.questionType,
      limit: maxEvidenceSamples,
    );

    return LedgerAnalyticsReport(
      subjectLabel: plan.subjectLabel,
      questionType: plan.questionType,
      referenceNow: referenceNow,
      totalCount: sortedAsc.length,
      uniqueDaysCount: uniqueDays.length,
      firstTransaction: firstTx,
      lastTransaction: lastTx,
      daysSinceFirst: daysSinceFirst,
      daysSinceLast: daysSinceLast,
      frequency: frequency,
      currencyStats: currencyStats,
      topItems: topItems,
      evidenceSamples: evidenceSamples,
    );
  }

  int _calendarDaysBetween(DateTime from, DateTime toDay) {
    final fromDay = DateTime(from.year, from.month, from.day);
    final diff = toDay.difference(fromDay).inDays;
    return diff < 0 ? 0 : diff;
  }

  LedgerFrequencyMetrics _computeFrequency({
    required List<AITransactionSummary> sortedAsc,
    required DateTime todayDate,
  }) {
    final cutoff7 = todayDate.subtract(const Duration(days: 6));
    final cutoff30 = todayDate.subtract(const Duration(days: 29));
    final cutoff90 = todayDate.subtract(const Duration(days: 89));

    var count7 = 0;
    var count30 = 0;
    var count90 = 0;

    for (final tx in sortedAsc) {
      final txDay = DateTime(tx.date.year, tx.date.month, tx.date.day);
      if (txDay.isAfter(todayDate)) continue;
      if (!txDay.isBefore(cutoff7)) count7++;
      if (!txDay.isBefore(cutoff30)) count30++;
      if (!txDay.isBefore(cutoff90)) count90++;
    }

    double? avgIntervalDays;
    if (sortedAsc.length >= 2) {
      final firstDay = DateTime(
        sortedAsc.first.date.year,
        sortedAsc.first.date.month,
        sortedAsc.first.date.day,
      );
      final lastDay = DateTime(
        sortedAsc.last.date.year,
        sortedAsc.last.date.month,
        sortedAsc.last.date.day,
      );
      final spanDays = lastDay.difference(firstDay).inDays;
      avgIntervalDays = spanDays / (sortedAsc.length - 1);
    }

    final avgPerWeek30 = count30 / (30.0 / 7.0);

    final firstTxDay = DateTime(
      sortedAsc.first.date.year,
      sortedAsc.first.date.month,
      sortedAsc.first.date.day,
    );
    final activeSpanDays =
        (todayDate.difference(firstTxDay).inDays + 1).clamp(30, 36500);
    final avgPerMonth = sortedAsc.length / (activeSpanDays / 30.0);

    // 近 3 個月各月次數（由早到晚）
    final recentMonthlyCounts = <String, int>{};
    for (var offset = 2; offset >= 0; offset--) {
      final targetMonth = DateTime(todayDate.year, todayDate.month - offset, 1);
      final key =
          '${targetMonth.year}-${targetMonth.month.toString().padLeft(2, '0')}';
      recentMonthlyCounts[key] = 0;
    }
    for (final tx in sortedAsc) {
      final key =
          '${tx.date.year}-${tx.date.month.toString().padLeft(2, '0')}';
      if (recentMonthlyCounts.containsKey(key)) {
        recentMonthlyCounts[key] = recentMonthlyCounts[key]! + 1;
      }
    }

    final level = _classifyFrequencyLevel(
      count30: count30,
      count90: count90,
      avgIntervalDays: avgIntervalDays,
    );

    return LedgerFrequencyMetrics(
      countLast7Days: count7,
      countLast30Days: count30,
      countLast90Days: count90,
      averageIntervalDays: avgIntervalDays,
      averagePerWeekLast30Days: avgPerWeek30,
      averagePerMonth: avgPerMonth,
      recentMonthlyCounts: Map<String, int>.unmodifiable(recentMonthlyCounts),
      level: level,
    );
  }

  FrequencyLevel _classifyFrequencyLevel({
    required int count30,
    required int count90,
    required double? avgIntervalDays,
  }) {
    if (count30 >= 12) return FrequencyLevel.veryHigh;
    if (count30 >= 6) return FrequencyLevel.high;
    if (count30 >= 3 || (avgIntervalDays != null && avgIntervalDays <= 10)) {
      return FrequencyLevel.moderate;
    }
    if (count30 >= 1 || count90 >= 2) {
      return FrequencyLevel.occasional;
    }
    return FrequencyLevel.rare;
  }

  List<CurrencySpendingStat> _computeCurrencyStats(
    List<AITransactionSummary> sortedAsc,
  ) {
    final byCurrency = <String, List<Money>>{};
    for (final tx in sortedAsc) {
      byCurrency
          .putIfAbsent(tx.money.currencyCode, () => <Money>[])
          .add(tx.money);
    }

    final stats = <CurrencySpendingStat>[];
    for (final entry in byCurrency.entries) {
      final code = entry.key;
      final list = entry.value;
      var totalMinor = 0;
      var maxMinor = list.first.minorUnits;
      var minMinor = list.first.minorUnits;

      for (final m in list) {
        totalMinor += m.minorUnits;
        if (m.minorUnits > maxMinor) maxMinor = m.minorUnits;
        if (m.minorUnits < minMinor) minMinor = m.minorUnits;
      }

      stats.add(
        CurrencySpendingStat(
          currencyCode: code,
          count: list.length,
          total: Money(minorUnits: totalMinor, currencyCode: code),
          average: Money(
            minorUnits: (totalMinor / list.length).round(),
            currencyCode: code,
          ),
          max: Money(minorUnits: maxMinor, currencyCode: code),
          min: Money(minorUnits: minMinor, currencyCode: code),
        ),
      );
    }

    stats.sort((a, b) => b.count.compareTo(a.count));
    return List<CurrencySpendingStat>.unmodifiable(stats);
  }

  List<LedgerGroupStat> _computeTopItems(
    List<AITransactionSummary> sortedAsc, {
    required int limit,
  }) {
    final buckets = <String, _TopItemBucket>{};
    for (final tx in sortedAsc) {
      final label = LedgerMatchGrouper.resolveDisplayLabel(tx);
      final key = label.toLowerCase();
      final bucket = buckets.putIfAbsent(
        key,
        () => _TopItemBucket(label: label),
      );
      bucket.count++;
      final code = tx.money.currencyCode;
      final prev = bucket.totalsByCurrency[code] ?? Money.zero(code);
      bucket.totalsByCurrency[code] = prev + tx.money;
    }

    final list = buckets.values.toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    return list
        .take(limit)
        .map(
          (b) => LedgerGroupStat(
            label: b.label,
            count: b.count,
            totalsByCurrency:
                List<Money>.unmodifiable(b.totalsByCurrency.values),
          ),
        )
        .toList(growable: false);
  }

  List<AITransactionSummary> _pickEvidenceSamples({
    required List<AITransactionSummary> sortedAsc,
    required LedgerQuestionType questionType,
    required int limit,
  }) {
    if (sortedAsc.length <= limit) {
      if (questionType == LedgerQuestionType.firstOccurrence) {
        return List<AITransactionSummary>.unmodifiable(sortedAsc);
      }
      return List<AITransactionSummary>.unmodifiable(sortedAsc.reversed);
    }

    switch (questionType) {
      case LedgerQuestionType.firstOccurrence:
        // 最早的記錄優先，並附帶最後 1 筆作對比
        final head = sortedAsc.take(limit - 1).toList();
        head.add(sortedAsc.last);
        return List<AITransactionSummary>.unmodifiable(head);

      case LedgerQuestionType.spendingSummary:
      case LedgerQuestionType.ranking:
        // 混合最高金額與最近消費
        final byAmountDesc = List<AITransactionSummary>.from(sortedAsc)
          ..sort((a, b) => b.money.minorUnits.compareTo(a.money.minorUnits));
        final picked = <AITransactionSummary>[];
        final seenIds = <int>{};
        for (final tx in sortedAsc.reversed.take(limit ~/ 2)) {
          if (seenIds.add(tx.id)) picked.add(tx);
        }
        for (final tx in byAmountDesc) {
          if (picked.length >= limit) break;
          if (seenIds.add(tx.id)) picked.add(tx);
        }
        return List<AITransactionSummary>.unmodifiable(picked);

      case LedgerQuestionType.lastOccurrence:
      case LedgerQuestionType.frequency:
      case LedgerQuestionType.generalLookup:
        return List<AITransactionSummary>.unmodifiable(
          sortedAsc.reversed.take(limit),
        );
    }
  }
}

class _TopItemBucket {
  final String label;
  int count = 0;
  final Map<String, Money> totalsByCurrency = {};

  _TopItemBucket({required this.label});
}
