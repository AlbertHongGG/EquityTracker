import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/category_correction_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_report_card_data.dart';
import 'package:equity_tracker/features/ai/domain/entities/title_correction_item.dart';

enum ChatMessageType { user, ai, system, error }

/// 結構化訊息附件 (Sealed class)
sealed class ChatAttachmentPayload {
  const ChatAttachmentPayload();

  /// 是否於對話串中拆分為獨立卡片訊息（不包在文字氣泡內）
  bool get renderAsStandaloneMessage => false;
}

/// 新增交易成功附件 (可點擊檢視/編輯交易)
final class CreatedTransactionsAttachment extends ChatAttachmentPayload {
  final List<AITransactionViewItem> items;
  const CreatedTransactionsAttachment(this.items);
}

/// 發票類別矯正結果附件 (展示每筆前後對比)
final class CategoryCorrectionAttachment extends ChatAttachmentPayload {
  final List<CategoryCorrectionItem> items;
  const CategoryCorrectionAttachment(this.items);
}

/// 發票營業人名稱修正結果附件 (展示每筆舊名稱 -> 真實店名對比)
final class TitleCorrectionAttachment extends ChatAttachmentPayload {
  final List<TitleCorrectionItem> items;
  const TitleCorrectionAttachment(this.items);
}

/// 範圍刪除交易完成附件 (唯讀摘要清單，不可點擊跳轉編輯)
final class DeletedTransactionsAttachment extends ChatAttachmentPayload {
  final List<AITransactionSummary> items;
  final String totalAmountSummary;

  const DeletedTransactionsAttachment({
    required this.items,
    required this.totalAmountSummary,
  });
}

/// 帳本問答總結報表附件（獨立訊息呈現，依提問面向動態組合區段）
final class LedgerQueryResultAttachment extends ChatAttachmentPayload {
  final String subjectLabel;
  final String reportSubtitle;
  final String? badgeText;
  final List<LedgerFocusItem> focusItems;
  final List<LedgerStatCell> secondaryStats;
  final List<LedgerMonthlyBar> monthlyTrend;
  final String keyRecordsTitle;
  final List<LedgerTaggedRecord> keyRecords;

  const LedgerQueryResultAttachment({
    required this.subjectLabel,
    required this.reportSubtitle,
    this.badgeText,
    required this.focusItems,
    required this.secondaryStats,
    required this.monthlyTrend,
    required this.keyRecordsTitle,
    required this.keyRecords,
  });

  @override
  bool get renderAsStandaloneMessage => true;
}

class ChatMessage {
  final String id;
  final String text;
  final ChatMessageType type;
  final ChatAttachmentPayload? payload;
  final DateTime timestamp;

  bool get isStandaloneAttachment => text.trim().isEmpty && payload != null;

  ChatMessage({
    required this.id,
    required this.text,
    required this.type,
    this.payload,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}
