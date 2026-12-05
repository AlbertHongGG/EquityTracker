import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/category_correction_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/title_correction_item.dart';

enum ChatMessageType { user, ai, system, error }

/// 結構化訊息附件 (Sealed class)
sealed class ChatAttachmentPayload {
  const ChatAttachmentPayload();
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

/// 帳本問答統計指標項目
class LedgerQueryMetricItem {
  final String label;
  final String value;

  const LedgerQueryMetricItem({
    required this.label,
    required this.value,
  });
}

/// 帳本問答查詢結果附件（顯示關鍵統計指標與可點擊查證的相關交易）
final class LedgerQueryResultAttachment extends ChatAttachmentPayload {
  final String subjectLabel;
  final List<LedgerQueryMetricItem> metrics;
  final List<AITransactionSummary> sampleTransactions;

  const LedgerQueryResultAttachment({
    required this.subjectLabel,
    required this.metrics,
    required this.sampleTransactions,
  });
}

class ChatMessage {
  final String id;
  final String text;
  final ChatMessageType type;
  final ChatAttachmentPayload? payload;
  final DateTime timestamp;

  ChatMessage({
    required this.id,
    required this.text,
    required this.type,
    this.payload,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}
