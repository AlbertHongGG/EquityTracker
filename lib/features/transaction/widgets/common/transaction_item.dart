import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';

import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/widgets/scale_button.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/category/providers/category_notifier.dart';
import 'package:equity_tracker/features/notion_sync/controllers/notion_config_controller.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

class TransactionItem extends ConsumerWidget {
  final TransactionModel transaction;
  final VoidCallback? onTap;
  final bool showDate;

  const TransactionItem({
    super.key,
    required this.transaction,
    this.onTap,
    this.showDate = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(categoryListProvider);
    final notionState = ref.watch(notionConfigControllerProvider);
    final syncEnabled = notionState.isEnabled && notionState.connectionSuccess;

    final category = categoriesAsync.asData?.value.firstWhere(
      (c) => c.id == transaction.categoryId,
      orElse: () => CategoryModel(
        id: 'unknown',
        name: 'Unknown',
        iconCodePoint: FontAwesomeIcons.question.codePoint,
        colorValue: Colors.grey.toARGB32(),
        type: transaction.type,
        isSystem: false,
        isEnabled: true,
      ),
    );

    final color = transaction.type == TransactionType.income
        ? AppColors.income
        : AppColors.expense;

    return ScaleButton(
      onTap: onTap,
      scale: 0.98,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: const BoxDecoration(color: Colors.transparent),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: category?.color.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(category?.iconData, color: category?.color, size: 18),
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
                          transaction.title?.isNotEmpty == true
                              ? transaction.title!
                              : (category?.name ?? 'Unknown'),
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (syncEnabled) ...[
                        const SizedBox(width: 6),
                        _buildSyncIcon(transaction.syncStatus),
                      ],
                    ],
                  ),
                  if (showDate || transaction.title?.isNotEmpty == true)
                    Text(
                      showDate
                          ? DateFormat('MM/dd').format(transaction.date)
                          : (category?.name ?? ''),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.5),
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
            Text(
              CurrencyFormatter.formatSigned(
                transaction.money,
                isPositive: transaction.type == TransactionType.income,
              ),
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 16,
                fontFamily: 'Outfit',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSyncIcon(SyncStatus status) {
    final isSynced = status == SyncStatus.synced;
    return Tooltip(
      message: isSynced ? 'Synced to Notion' : 'Sync pending...',
      child: Icon(
        isSynced ? Icons.cloud_done_outlined : Icons.cloud_upload_outlined,
        size: 14,
        color: Colors.grey.withValues(alpha: isSynced ? 0.6 : 0.8),
      ),
    );
  }
}
