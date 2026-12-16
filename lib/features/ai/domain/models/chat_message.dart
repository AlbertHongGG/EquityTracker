import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/category_correction_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_report_card_data.dart';
import 'package:equity_tracker/features/ai/domain/entities/title_correction_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';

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

/// 帳本問答統一消費檔案卡附件（固定結構、零內部重複）
final class LedgerQueryResultAttachment extends ChatAttachmentPayload {
  final String subjectLabel;
  final String badgeText;
  final List<LedgerStatCell> summaryStats;
  final List<LedgerMonthlyBar> monthlyTrend;
  final List<LedgerTaggedRecord> anchorRecords;

  const LedgerQueryResultAttachment({
    required this.subjectLabel,
    required this.badgeText,
    required this.summaryStats,
    required this.monthlyTrend,
    required this.anchorRecords,
  });
}

/// 帳務精準/批次修改完成附件 (展示每筆 Before → After 異動明細，可點擊跳轉編輯)
final class ModifiedTransactionsAttachment extends ChatAttachmentPayload {
  final List<TransactionModificationProposal> proposals;

  const ModifiedTransactionsAttachment(this.proposals);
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
