import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/widgets/scale_button.dart';
import 'package:equity_tracker/features/notion_sync/controllers/notion_config_controller.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

/// 換匯交易專屬列表項目，依當前所在幣別分頁呈現金流進出與自動計算匯率。
class ExchangeTransactionItem extends ConsumerWidget {
  final TransactionModel transaction;
  final String activeCurrencyCode;
  final VoidCallback? onTap;

  const ExchangeTransactionItem({
    super.key,
    required this.transaction,
    required this.activeCurrencyCode,
    this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notionState = ref.watch(notionConfigControllerProvider);
    final syncEnabled = notionState.isEnabled && notionState.connectionSuccess;

    final spent = transaction.money;
    final detail = transaction.exchangeDetail!;
    final received = detail.received;
    final isReceivingPerspective = received.currencyCode == activeCurrencyCode;

    final primaryMoney = isReceivingPerspective ? received : spent;
    final counterMoney = isReceivingPerspective ? spent : received;
    final primaryColor =
        isReceivingPerspective ? AppColors.income : AppColors.expense;

    final displayTitle = transaction.title?.isNotEmpty == true
        ? transaction.title!
        : '${spent.currencyCode} → ${received.currencyCode}';
    final rateQuote = detail.formatQuote(spent);

    const exchangeAccent = Color(0xFF6366F1);

    return ScaleButton(
      onTap: onTap,
      scale: 0.98,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        color: Colors.transparent,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: exchangeAccent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.currency_exchange_rounded,
                color: exchangeAccent,
                size: 18,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          displayTitle,
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (syncEnabled) ...[
                        const SizedBox(width: 6),
                        Icon(
                          transaction.syncStatus == SyncStatus.synced
                              ? Icons.cloud_done_outlined
                              : Icons.cloud_upload_outlined,
                          size: 14,
                          color: Colors.grey.withValues(alpha: 0.7),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    '換匯 · $rateQuote',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.55),
                          fontSize: 12,
                        ),
                  ),
                  if (transaction.note != null && transaction.note!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        transaction.note!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.5),
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  CurrencyFormatter.formatSigned(
                    primaryMoney,
                    isPositive: isReceivingPerspective,
                  ),
                  style: TextStyle(
                    color: primaryColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    fontFamily: 'Outfit',
                  ),
                ),
                Text(
                  '${isReceivingPerspective ? '←' : '→'} ${CurrencyFormatter.format(counterMoney)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.5),
                        fontSize: 11,
                        fontFamily: 'Outfit',
                      ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
