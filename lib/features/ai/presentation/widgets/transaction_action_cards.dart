import 'package:flutter/material.dart';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/router/app_router.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/category_correction_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/title_correction_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/ai_result_card_shell.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/transaction_modification_diff_row.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

/// 新增交易成功結果卡
class CreatedTransactionsCard extends StatelessWidget {
  final List<AITransactionViewItem> items;
  final bool isDark;

  const CreatedTransactionsCard({
    super.key,
    required this.items,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).primaryColor;
    final borderColor = isDark ? Colors.white12 : Colors.black12;

    return AiResultCardShell(
      icon: Icons.receipt_long_rounded,
      title: '新增帳務明細',
      badgeText: '共 ${items.length} 筆',
      isDark: isDark,
      children: [
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: borderColor)),
          ),
          child: AiExpandableList<AITransactionViewItem>(
            items: items,
            isDark: isDark,
            itemBuilder: (context, item) {
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  final tx = item.isExchange && item.exchangeReceivedMoney != null
                      ? TransactionModel.exchange(
                          id: item.id,
                          title: item.title,
                          spent: item.money,
                          received: item.exchangeReceivedMoney!,
                          date: item.date,
                          note: item.note,
                        )
                      : TransactionModel(
                          id: item.id,
                          title: item.title,
                          money: item.money,
                          categoryId: item.categoryId,
                          type: item.type,
                          date: item.date,
                          createdAt: DateTime.now(),
                          note: item.note,
                        );
                  Navigator.of(context).pop();
                  openTransactionEditor(context, tx);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 9,
                    horizontal: 2,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title.isNotEmpty ? item.title : '未命名',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            if (item.note != null &&
                                item.note!.trim().isNotEmpty)
                              Text(
                                item.note!.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color:
                                      isDark ? Colors.white54 : Colors.black45,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        CurrencyFormatter.format(item.money),
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 發票類別矯正結果卡
class CategoryCorrectionCard extends StatelessWidget {
  final List<CategoryCorrectionItem> items;
  final bool isDark;

  const CategoryCorrectionCard({
    super.key,
    required this.items,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).primaryColor;
    final borderColor = isDark ? Colors.white12 : Colors.black12;

    return AiResultCardShell(
      icon: Icons.auto_fix_high_rounded,
      title: '類別矯正明細',
      badgeText: '共 ${items.length} 筆',
      isDark: isDark,
      children: [
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: borderColor)),
          ),
          child: AiExpandableList<CategoryCorrectionItem>(
            items: items,
            isDark: isDark,
            itemBuilder: (context, item) {
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  final tx = TransactionModel.expense(
                    id: item.transactionId,
                    title: item.title,
                    money: item.money,
                    categoryId: item.newCategoryId,
                    date: item.date,
                    note: item.note,
                  );
                  Navigator.of(context).pop();
                  openTransactionEditor(context, tx);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 9,
                    horizontal: 2,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title.isNotEmpty ? item.title : '未命名',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Text(
                                  item.oldCategoryName,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: isDark
                                        ? Colors.white38
                                        : Colors.black38,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 11,
                                  color: primaryColor,
                                ),
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: primaryColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    item.newCategoryName,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: primaryColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        CurrencyFormatter.format(item.money),
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 發票營業人名稱修正結果卡
class TitleCorrectionCard extends StatelessWidget {
  final List<TitleCorrectionItem> items;
  final bool isDark;

  const TitleCorrectionCard({
    super.key,
    required this.items,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).primaryColor;
    final borderColor = isDark ? Colors.white12 : Colors.black12;

    return AiResultCardShell(
      icon: Icons.drive_file_rename_outline_rounded,
      title: '店名修正明細',
      badgeText: '共 ${items.length} 筆',
      isDark: isDark,
      children: [
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: borderColor)),
          ),
          child: AiExpandableList<TitleCorrectionItem>(
            items: items,
            isDark: isDark,
            itemBuilder: (context, item) {
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  final tx = TransactionModel.expense(
                    id: item.transactionId,
                    title: item.newTitle,
                    money: item.money,
                    categoryId: item.categoryId,
                    date: item.date,
                    note: item.note,
                  );
                  Navigator.of(context).pop();
                  openTransactionEditor(context, tx);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 9,
                    horizontal: 2,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.newTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.oldTitle.isNotEmpty ? item.oldTitle : '未命名',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white38 : Colors.black38,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        CurrencyFormatter.format(item.money),
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 範圍刪除交易完成卡（唯讀摘要清單）
class DeletedTransactionsCard extends StatelessWidget {
  final List<AITransactionSummary> items;
  final String totalAmountSummary;
  final bool isDark;

  const DeletedTransactionsCard({
    super.key,
    required this.items,
    required this.totalAmountSummary,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = isDark ? Colors.white12 : Colors.black12;

    return AiResultCardShell(
      icon: Icons.delete_outline_rounded,
      title: '已刪除明細',
      badgeText: '總計 $totalAmountSummary',
      accentColor: Colors.redAccent,
      isDark: isDark,
      children: [
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: borderColor)),
          ),
          child: AiExpandableList<AITransactionSummary>(
            items: items,
            isDark: isDark,
            accentColor: Colors.redAccent,
            itemBuilder: (context, item) {
              final dateStr =
                  '${item.date.month}/${item.date.day.toString().padLeft(2, '0')}';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
                child: Row(
                  children: [
                    Text(
                      dateStr,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.title.isNotEmpty ? item.title : '未命名',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          decoration: TextDecoration.lineThrough,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      CurrencyFormatter.format(item.money),
                      style: TextStyle(
                        fontSize: 13,
                        fontFamily: 'Outfit',
                        decoration: TextDecoration.lineThrough,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 帳務精準/批次修改完成結果卡（支援展開收合與點擊跳轉交易編輯頁）
class ModifiedTransactionsCard extends StatelessWidget {
  final List<TransactionModificationProposal> proposals;
  final bool isDark;

  const ModifiedTransactionsCard({
    super.key,
    required this.proposals,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = isDark ? Colors.white12 : Colors.black12;

    return AiResultCardShell(
      icon: Icons.edit_note_rounded,
      title: '帳務修改明細',
      badgeText: '共 ${proposals.length} 筆',
      isDark: isDark,
      children: [
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: borderColor)),
          ),
          child: AiExpandableList<TransactionModificationProposal>(
            items: proposals,
            isDark: isDark,
            itemBuilder: (context, proposal) {
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  final tx = TransactionModel.expense(
                    id: proposal.transactionId,
                    title: proposal.afterTitle,
                    money: proposal.afterMoney,
                    categoryId: proposal.afterCategoryId,
                    date: proposal.afterDate,
                    createdAt: DateTime.now(),
                    note: proposal.afterNote,
                  );
                  Navigator.of(context).pop();
                  openTransactionEditor(context, tx);
                },
                child: TransactionModificationDiffRow(
                  proposal: proposal,
                  isDark: isDark,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
