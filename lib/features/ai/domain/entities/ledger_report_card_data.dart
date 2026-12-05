import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';

/// 報表焦點主數據項目（自動適配 1 欄全寬或 2 欄並排對等排版）
class LedgerFocusItem {
  final String label;
  final String value;
  final String caption;

  const LedgerFocusItem({
    required this.label,
    required this.value,
    required this.caption,
  });
}

/// 報表精簡輔助數據格（等寬對齊列）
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

/// 具明確語意角色標籤的可點擊交易紀錄（支援單筆合併多標籤，如「首次 · 最近」）
class LedgerTaggedRecord {
  final List<String> tags;
  final AITransactionSummary transaction;

  const LedgerTaggedRecord({
    required this.tags,
    required this.transaction,
  });

  String get combinedTagLabel => tags.join(' · ');
}
