import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_analytics_report.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_report_card_data.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';

/// 統一消費檔案卡建構器 (Pure Domain Service)
///
/// 不依提問類型變形，穩定提供一致且零內部重複的消費檔案輪廓：
/// 1. Header：主題 + 狀態徽章（頻率等級）
/// 2. 2x2 精簡統計列：累計次數、近 30 天、累計金額、平均單筆
/// 3. 近 3 個月趨勢條
/// 4. 關鍵紀錄錨點：[首次] 與 [最近]（單筆自動合併為「首次 · 最近」）
class LedgerReportCardBuilder {
  const LedgerReportCardBuilder();

  LedgerQueryResultAttachment build(LedgerAnalyticsReport report) {
    final totalText = report.currencyStats.isEmpty
        ? '0'
        : report.currencyStats
            .map((s) => CurrencyFormatter.format(s.total))
            .join('、');

    final avgText = report.currencyStats.length == 1
        ? CurrencyFormatter.format(report.currencyStats.first.average)
        : (report.currencyStats.isEmpty ? '0' : '多幣別分計');

    final summaryStats = <LedgerStatCell>[
      LedgerStatCell(label: '累計次數', value: '${report.totalCount} 次'),
      LedgerStatCell(
        label: '近 30 天',
        value: '${report.frequency.countLast30Days} 次',
      ),
      LedgerStatCell(label: '累計金額', value: totalText),
      LedgerStatCell(label: '平均單筆', value: avgText),
    ];

    final monthlyTrend = _buildMonthlyTrend(report);
    final anchorRecords = _buildAnchorRecords(report);

    return LedgerQueryResultAttachment(
      subjectLabel: report.subjectLabel,
      badgeText: report.frequency.level.shortLabel,
      summaryStats: List<LedgerStatCell>.unmodifiable(summaryStats),
      monthlyTrend: monthlyTrend,
      anchorRecords: anchorRecords,
    );
  }

  List<LedgerMonthlyBar> _buildMonthlyTrend(LedgerAnalyticsReport report) {
    final entries = report.frequency.recentMonthlyCounts.entries.toList();
    if (entries.isEmpty) return const [];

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

  List<LedgerTaggedRecord> _buildAnchorRecords(LedgerAnalyticsReport report) {
    final orderedIds = <int>[];
    final txById = <int, AITransactionSummary>{};
    final tagsById = <int, List<String>>{};
    final daysAgoById = <int, int?>{};

    void addAnchor(AITransactionSummary? tx, String tag, int? daysAgo) {
      if (tx == null) return;
      if (!txById.containsKey(tx.id)) {
        txById[tx.id] = tx;
        orderedIds.add(tx.id);
        daysAgoById[tx.id] = daysAgo;
      }
      final list = tagsById.putIfAbsent(tx.id, () => <String>[]);
      if (!list.contains(tag)) list.add(tag);
    }

    addAnchor(report.firstTransaction, '首次', report.daysSinceFirst);
    addAnchor(report.lastTransaction, '最近', report.daysSinceLast);

    return orderedIds.map((id) {
      final daysAgo = daysAgoById[id];
      final relativeLabel = daysAgo == null
          ? null
          : (daysAgo == 0 ? '今天' : '$daysAgo 天前');
      return LedgerTaggedRecord(
        tags: List<String>.unmodifiable(tagsById[id]!),
        relativeTimeLabel: relativeLabel,
        transaction: txById[id]!,
      );
    }).toList(growable: false);
  }
}
