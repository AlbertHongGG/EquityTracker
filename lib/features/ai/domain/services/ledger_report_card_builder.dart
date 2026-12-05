import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_analytics_report.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_report_card_data.dart';
import 'package:equity_tracker/features/ai/domain/models/chat_message.dart';

/// 多維度總結報表建構器 (Pure Domain Service)
///
/// 依據 [LedgerAnalyticsReport.requestedAspects] 確定性組裝：
/// - 對等焦點主數據 ([focusItems])
/// - 嚴格去重之輔助數據列 ([secondaryStats])
/// - 按需出現之近 3 個月趨勢條 ([monthlyTrend])
/// - 合併重複交易角色徽章之關鍵紀錄 ([keyRecords])
class LedgerReportCardBuilder {
  const LedgerReportCardBuilder();

  LedgerQueryResultAttachment build(LedgerAnalyticsReport report) {
    final aspects = report.requestedAspects.isEmpty
        ? const {LedgerQueryAspect.overview}
        : report.requestedAspects;

    final focusItems = _buildFocusItems(report, aspects);
    final secondaryStats = _buildSecondaryStats(report, aspects);
    final monthlyTrend = _buildMonthlyTrend(report, aspects);
    final (:title, :records) = _buildKeyRecords(report, aspects);

    return LedgerQueryResultAttachment(
      subjectLabel: report.subjectLabel,
      reportSubtitle: _resolveSubtitle(aspects),
      badgeText: aspects.contains(LedgerQueryAspect.frequency)
          ? report.frequency.level.shortLabel
          : '共 ${report.totalCount} 筆',
      focusItems: focusItems,
      secondaryStats: secondaryStats,
      monthlyTrend: monthlyTrend,
      keyRecordsTitle: title,
      keyRecords: records,
    );
  }

  String _resolveSubtitle(Set<LedgerQueryAspect> aspects) {
    final isTimelineOnly = aspects.every(
      (a) =>
          a == LedgerQueryAspect.firstOccurrence ||
          a == LedgerQueryAspect.lastOccurrence,
    );
    if (isTimelineOnly) return '歷史軌跡';
    if (aspects.length == 1) {
      return switch (aspects.first) {
        LedgerQueryAspect.frequency => '頻率分析',
        LedgerQueryAspect.spending => '花費統計',
        LedgerQueryAspect.overview => '消費摘要',
        _ => '消費分析報告',
      };
    }
    return '消費分析報告';
  }

  List<LedgerFocusItem> _buildFocusItems(
    LedgerAnalyticsReport report,
    Set<LedgerQueryAspect> aspects,
  ) {
    final items = <LedgerFocusItem>[];

    for (final aspect in aspects) {
      switch (aspect) {
        case LedgerQueryAspect.firstOccurrence:
          final tx = report.firstTransaction;
          if (tx != null) {
            items.add(
              LedgerFocusItem(
                label: '首次消費',
                value: _formatDate(tx.date),
                caption:
                    '距今 ${report.daysSinceFirst ?? 0} 天 · ${CurrencyFormatter.format(tx.money)}',
              ),
            );
          }

        case LedgerQueryAspect.lastOccurrence:
          final tx = report.lastTransaction;
          if (tx != null) {
            items.add(
              LedgerFocusItem(
                label: '最近一次',
                value: _formatDate(tx.date),
                caption:
                    '距今 ${report.daysSinceLast ?? 0} 天 · ${CurrencyFormatter.format(tx.money)}',
              ),
            );
          }

        case LedgerQueryAspect.frequency:
          final avgInterval = report.frequency.averageIntervalDays;
          final caption = avgInterval != null
              ? '平均每 ${avgInterval.toStringAsFixed(1)} 天一次'
              : '累計 ${report.totalCount} 次';
          items.add(
            LedgerFocusItem(
              label: '近 30 天',
              value: '${report.frequency.countLast30Days} 次',
              caption: caption,
            ),
          );

        case LedgerQueryAspect.spending:
          final totalText = _formatCurrencyTotals(report);
          final caption = report.currencyStats.length == 1
              ? '共 ${report.totalCount} 筆 · 單筆平均 ${CurrencyFormatter.format(report.currencyStats.first.average)}'
              : '共 ${report.totalCount} 筆 · 多幣別分計';
          items.add(
            LedgerFocusItem(
              label: '累計花費',
              value: totalText,
              caption: caption,
            ),
          );

        case LedgerQueryAspect.overview:
          items.add(
            LedgerFocusItem(
              label: '累計次數',
              value: '${report.totalCount} 次',
              caption: '累計 ${_formatCurrencyTotals(report)}',
            ),
          );
      }
    }

    return List<LedgerFocusItem>.unmodifiable(items);
  }

  List<LedgerStatCell> _buildSecondaryStats(
    LedgerAnalyticsReport report,
    Set<LedgerQueryAspect> aspects,
  ) {
    final cells = <LedgerStatCell>[];
    final hasSpendingFocus = aspects.contains(LedgerQueryAspect.spending);
    final hasFrequencyFocus = aspects.contains(LedgerQueryAspect.frequency);
    final hasOverviewFocus = aspects.contains(LedgerQueryAspect.overview);
    final hasFirstFocus = aspects.contains(LedgerQueryAspect.firstOccurrence);
    final hasLastFocus = aspects.contains(LedgerQueryAspect.lastOccurrence);

    if (hasFrequencyFocus) {
      cells.add(
        LedgerStatCell(
          label: '近 7 天',
          value: '${report.frequency.countLast7Days} 次',
        ),
      );
      cells.add(
        LedgerStatCell(
          label: '近 90 天',
          value: '${report.frequency.countLast90Days} 次',
        ),
      );
    }

    if (hasSpendingFocus && report.currencyStats.length == 1) {
      final stat = report.currencyStats.first;
      cells.add(
        LedgerStatCell(
          label: '最高單筆',
          value: CurrencyFormatter.format(stat.max),
        ),
      );
      cells.add(
        LedgerStatCell(
          label: '最低單筆',
          value: CurrencyFormatter.format(stat.min),
        ),
      );
    }

    if (!hasOverviewFocus) {
      cells.add(
        LedgerStatCell(
          label: '累計次數',
          value: '${report.totalCount} 次',
        ),
      );
    }

    if (!hasSpendingFocus && !hasOverviewFocus) {
      cells.add(
        LedgerStatCell(
          label: '累計金額',
          value: _formatCurrencyTotals(report),
        ),
      );
    }

    if (hasOverviewFocus) {
      if (report.lastTransaction != null) {
        cells.add(
          LedgerStatCell(
            label: '最近一次',
            value: _formatDate(report.lastTransaction!.date),
          ),
        );
      }
      if (report.firstTransaction != null) {
        cells.add(
          LedgerStatCell(
            label: '首次消費',
            value: _formatDate(report.firstTransaction!.date),
          ),
        );
      }
    }

    if (!hasSpendingFocus &&
        !hasFrequencyFocus &&
        !hasFirstFocus &&
        !hasLastFocus &&
        report.currencyStats.length == 1) {
      cells.add(
        LedgerStatCell(
          label: '平均單筆',
          value: CurrencyFormatter.format(report.currencyStats.first.average),
        ),
      );
    }

    // 限制最多 4 格；若剛好 3 格，在單幣別情況補齊單筆平均讓雙欄對齊，否則取前 2 格
    if (cells.length == 3) {
      if (report.currencyStats.length == 1 &&
          !cells.any((c) => c.label == '平均單筆')) {
        cells.add(
          LedgerStatCell(
            label: '平均單筆',
            value: CurrencyFormatter.format(report.currencyStats.first.average),
          ),
        );
      } else {
        return List<LedgerStatCell>.unmodifiable(cells.take(2));
      }
    }

    return List<LedgerStatCell>.unmodifiable(cells.take(4));
  }

  List<LedgerMonthlyBar> _buildMonthlyTrend(
    LedgerAnalyticsReport report,
    Set<LedgerQueryAspect> aspects,
  ) {
    if (!aspects.contains(LedgerQueryAspect.frequency) ||
        report.frequency.recentMonthlyCounts.isEmpty) {
      return const [];
    }

    final entries = report.frequency.recentMonthlyCounts.entries.toList();
    var maxCount = 0;
    for (final e in entries) {
      if (e.value > maxCount) maxCount = e.value;
    }

    return entries.map((e) {
      final parts = e.key.split('-');
      final monthNum = parts.length == 2 ? int.tryParse(parts[1]) : null;
      final label = monthNum != null ? '$monthNum月' : e.key;
      final ratio = maxCount == 0 ? 0.0 : e.value / maxCount;
      return LedgerMonthlyBar(
        monthLabel: label,
        count: e.value,
        ratio: ratio,
      );
    }).toList(growable: false);
  }

  ({String title, List<LedgerTaggedRecord> records}) _buildKeyRecords(
    LedgerAnalyticsReport report,
    Set<LedgerQueryAspect> aspects,
  ) {
    final orderedIds = <int>[];
    final txById = <int, AITransactionSummary>{};
    final tagsById = <int, List<String>>{};

    void addTagged(AITransactionSummary? tx, String tag) {
      if (tx == null) return;
      if (!txById.containsKey(tx.id)) {
        txById[tx.id] = tx;
        orderedIds.add(tx.id);
      }
      final list = tagsById.putIfAbsent(tx.id, () => <String>[]);
      if (!list.contains(tag)) list.add(tag);
    }

    if (aspects.contains(LedgerQueryAspect.firstOccurrence)) {
      addTagged(report.firstTransaction, '首次');
    }
    if (aspects.contains(LedgerQueryAspect.lastOccurrence)) {
      addTagged(report.lastTransaction, '最近');
    }
    if (aspects.contains(LedgerQueryAspect.spending)) {
      addTagged(report.highestTransaction, '最高');
    }

    if (orderedIds.isNotEmpty) {
      return (
        title: '關鍵紀錄',
        records: orderedIds
            .map(
              (id) => LedgerTaggedRecord(
                tags: List<String>.unmodifiable(tagsById[id]!),
                transaction: txById[id]!,
              ),
            )
            .toList(growable: false),
      );
    }

    // 僅問頻率或一般總覽時，清楚標示為「近期紀錄」
    final recentSamples = List<AITransactionSummary>.from(report.evidenceSamples)
      ..sort((a, b) => b.date.compareTo(a.date));

    return (
      title: '近期紀錄',
      records: recentSamples
          .take(3)
          .map(
            (tx) => LedgerTaggedRecord(
              tags: const ['近期'],
              transaction: tx,
            ),
          )
          .toList(growable: false),
    );
  }

  String _formatCurrencyTotals(LedgerAnalyticsReport report) {
    if (report.currencyStats.isEmpty) return '0';
    return report.currencyStats
        .map((s) => CurrencyFormatter.format(s.total))
        .join('、');
  }

  String _formatDate(DateTime dt) =>
      '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
}
