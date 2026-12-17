import 'package:flutter/material.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/ledger_report_card.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/transaction_action_cards.dart';

class AttachmentResultCards extends StatelessWidget {
  final ChatAttachmentPayload payload;
  final bool isDark;
  final ValueChanged<int>? onTransactionTap;

  const AttachmentResultCards({
    super.key,
    required this.payload,
    required this.isDark,
    this.onTransactionTap,
  });

  @override
  Widget build(BuildContext context) {
    return switch (payload) {
      CreatedTransactionsAttachment(:final items) => CreatedTransactionsCard(
          items: items,
          isDark: isDark,
          onTransactionTap: onTransactionTap,
        ),
      CategoryCorrectionAttachment(:final items) => CategoryCorrectionCard(
          items: items,
          isDark: isDark,
          onTransactionTap: onTransactionTap,
        ),
      TitleCorrectionAttachment(:final items) => TitleCorrectionCard(
          items: items,
          isDark: isDark,
          onTransactionTap: onTransactionTap,
        ),
      DeletedTransactionsAttachment(
        :final items,
        :final totalAmountSummary,
      ) =>
        DeletedTransactionsCard(
          items: items,
          totalAmountSummary: totalAmountSummary,
          isDark: isDark,
        ),
      LedgerQueryResultAttachment() => LedgerReportCard(
          data: payload as LedgerQueryResultAttachment,
          isDark: isDark,
          onTransactionTap: onTransactionTap,
        ),
      ModifiedTransactionsAttachment(:final proposals) =>
        ModifiedTransactionsCard(
          proposals: proposals,
          isDark: isDark,
          onTransactionTap: onTransactionTap,
        ),
    };
  }
}
