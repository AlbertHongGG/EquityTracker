import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';

/// 客觀消費頻率分級（依近 30 天次數與平均間隔確定性計算）
enum FrequencyLevel {
  veryHigh('頻率極高', '極高（幾乎每隔 1-2 天）'),
  high('頻率偏高', '偏高（每週數次）'),
  moderate('頻率中等', '中等（每週約 1 次）'),
  occasional('偶爾消費', '偶爾（每月 1-2 次）'),
  rare('很少消費', '很少（數月一次或單次）');

  final String shortLabel;
  final String description;

  const FrequencyLevel(this.shortLabel, this.description);
}

/// 單一幣別消費彙總統計（嚴格不跨幣別混算）
class CurrencySpendingStat {
  final String currencyCode;
  final int count;
  final Money total;
  final Money average;
  final Money max;
  final Money min;

  const CurrencySpendingStat({
    required this.currencyCode,
    required this.count,
    required this.total,
    required this.average,
    required this.max,
    required this.min,
  });

  Map<String, dynamic> toPromptJson() => {
        'currency': currencyCode,
        'count': count,
        'total': CurrencyFormatter.format(total),
        'average': CurrencyFormatter.format(average),
        'max': CurrencyFormatter.format(max),
        'min': CurrencyFormatter.format(min),
      };
}

/// 消費頻率與時間節奏指標
class LedgerFrequencyMetrics {
  final int countLast7Days;
  final int countLast30Days;
  final int countLast90Days;
  final double? averageIntervalDays;
  final double averagePerWeekLast30Days;
  final double averagePerMonth;
  final Map<String, int> recentMonthlyCounts;
  final FrequencyLevel level;

  const LedgerFrequencyMetrics({
    required this.countLast7Days,
    required this.countLast30Days,
    required this.countLast90Days,
    required this.averageIntervalDays,
    required this.averagePerWeekLast30Days,
    required this.averagePerMonth,
    required this.recentMonthlyCounts,
    required this.level,
  });

  Map<String, dynamic> toPromptJson() => {
        'count_last_7_days': countLast7Days,
        'count_last_30_days': countLast30Days,
        'count_last_90_days': countLast90Days,
        if (averageIntervalDays != null)
          'average_interval_days':
              double.parse(averageIntervalDays!.toStringAsFixed(1)),
        'average_per_week_last_30_days':
            double.parse(averagePerWeekLast30Days.toStringAsFixed(1)),
        'average_per_month':
            double.parse(averagePerMonth.toStringAsFixed(1)),
        'recent_monthly_counts': recentMonthlyCounts,
        'frequency_level': level.name,
        'frequency_level_description': level.description,
      };
}

/// 細項／店家分佈統計
class LedgerGroupStat {
  final String label;
  final int count;
  final List<Money> totalsByCurrency;

  const LedgerGroupStat({
    required this.label,
    required this.count,
    required this.totalsByCurrency,
  });

  String get formattedTotals =>
      totalsByCurrency.map(CurrencyFormatter.format).join('、');

  Map<String, dynamic> toPromptJson() => {
        'label': label,
        'count': count,
        'totals': formattedTotals,
      };
}

/// 確定性帳本統計分析報告（Pure Dart 計算產出，供 AnswerAgent 與報表建構器使用）
class LedgerAnalyticsReport {
  final String subjectLabel;
  final Set<LedgerQueryAspect> requestedAspects;
  final DateTime referenceNow;
  final int totalCount;
  final int uniqueDaysCount;
  final AITransactionSummary? firstTransaction;
  final AITransactionSummary? lastTransaction;
  final AITransactionSummary? highestTransaction;
  final int? daysSinceFirst;
  final int? daysSinceLast;
  final LedgerFrequencyMetrics frequency;
  final List<CurrencySpendingStat> currencyStats;
  final List<LedgerGroupStat> topItems;
  final List<AITransactionSummary> evidenceSamples;

  const LedgerAnalyticsReport({
    required this.subjectLabel,
    required this.requestedAspects,
    required this.referenceNow,
    required this.totalCount,
    required this.uniqueDaysCount,
    required this.firstTransaction,
    required this.lastTransaction,
    required this.highestTransaction,
    required this.daysSinceFirst,
    required this.daysSinceLast,
    required this.frequency,
    required this.currencyStats,
    required this.topItems,
    required this.evidenceSamples,
  });

  Map<String, dynamic> toPromptJson() {
    String fmtDate(DateTime dt) => dt.toIso8601String().substring(0, 10);

    Map<String, dynamic> txBrief(AITransactionSummary tx) => {
          'date': fmtDate(tx.date),
          'title': tx.title,
          if (tx.note != null && tx.note!.trim().isNotEmpty) 'note': tx.note,
          'amount': CurrencyFormatter.format(tx.money),
        };

    return {
      'subject': subjectLabel,
      'requested_aspects':
          requestedAspects.map((a) => a.wireName).toList(growable: false),
      'reference_today': fmtDate(referenceNow),
      'total_count': totalCount,
      'unique_days_count': uniqueDaysCount,
      if (firstTransaction != null)
        'first_occurrence': {
          ...txBrief(firstTransaction!),
          'days_ago': daysSinceFirst,
        },
      if (lastTransaction != null)
        'last_occurrence': {
          ...txBrief(lastTransaction!),
          'days_ago': daysSinceLast,
        },
      if (highestTransaction != null)
        'highest_spending': txBrief(highestTransaction!),
      'frequency': frequency.toPromptJson(),
      'spending_by_currency':
          currencyStats.map((s) => s.toPromptJson()).toList(),
      'top_items': topItems.map((i) => i.toPromptJson()).toList(),
      'evidence_samples': evidenceSamples.map(txBrief).toList(),
    };
  }
}
