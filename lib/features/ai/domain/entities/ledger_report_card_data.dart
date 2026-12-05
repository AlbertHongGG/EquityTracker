import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';

/// 統一消費檔案卡之精簡統計格（2x2 等寬對齊，無框線雜訊）
class LedgerStatCell {
  final String label;
  final String value;

  const LedgerStatCell({
    required this.label,
    required this.value,
  });
}

/// 近 3 個月消費次數趨勢條
class LedgerMonthlyBar {
  final String monthLabel;
  final int count;
  final double ratio;

  const LedgerMonthlyBar({
    required this.monthLabel,
    required this.count,
    required this.ratio,
  });
}

/// 具明確語意角色標籤與相對時間的可點擊錨點紀錄（支援單筆合併「首次 · 最近」）
class LedgerTaggedRecord {
  final List<String> tags;
  final String? relativeTimeLabel;
  final AITransactionSummary transaction;

  const LedgerTaggedRecord({
    required this.tags,
    this.relativeTimeLabel,
    required this.transaction,
  });

  String get combinedTagLabel => tags.join(' · ');
}
