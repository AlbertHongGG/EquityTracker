import 'package:flutter/material.dart';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/router/app_router.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_report_card_data.dart';
import 'package:equity_tracker/features/ai/domain/models/chat_message.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/ai_result_card_shell.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

/// 帳本問答統一消費檔案卡（套用 AiResultCardShell）
class LedgerReportCard extends StatelessWidget {
  final LedgerQueryResultAttachment data;
  final bool isDark;

  const LedgerReportCard({
    super.key,
    required this.data,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).primaryColor;
    final borderColor = isDark ? Colors.white12 : Colors.black12;

    return AiResultCardShell(
      icon: Icons.insights_rounded,
      title: data.subjectLabel,
      badgeText: data.badgeText,
      isDark: isDark,
      children: [
        if (data.summaryStats.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildSummaryGrid(borderColor),
        ],
        if (data.monthlyTrend.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildMonthlyTrendSection(primaryColor, borderColor),
        ],
        if (data.anchorRecords.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildAnchorRecordsSection(context, primaryColor, borderColor),
        ],
      ],
    );
  }

  Widget _buildSummaryGrid(Color borderColor) {
    final stats = data.summaryStats;
    final rows = <Widget>[];
    for (var i = 0; i < stats.length; i += 2) {
      final left = stats[i];
      final right = (i + 1 < stats.length) ? stats[i + 1] : null;
      rows.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
          child: Row(
            children: [
              Expanded(child: _buildStatCell(left)),
              const SizedBox(width: 14),
              Expanded(
                child: right != null
                    ? _buildStatCell(right)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: Column(children: rows),
    );
  }

  Widget _buildStatCell(LedgerStatCell cell) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          cell.label,
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.white54 : Colors.black54,
          ),
        ),
        Flexible(
          child: Text(
            cell.value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMonthlyTrendSection(Color primaryColor, Color borderColor) {
    return Container(
      padding: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '近 3 個月趨勢',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
          const SizedBox(height: 6),
          ...data.monthlyTrend.map((bar) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 34,
                    child: Text(
                      bar.monthLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        height: 7,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.06),
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: bar.ratio.clamp(0.0, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: primaryColor,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 34,
                    child: Text(
                      '${bar.count} 次',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildAnchorRecordsSection(
    BuildContext context,
    Color primaryColor,
    Color borderColor,
  ) {
    return Container(
      padding: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '關鍵紀錄',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
          const SizedBox(height: 6),
          ...data.anchorRecords.map((record) {
            final tx = record.transaction;
            final dateStr =
                '${tx.date.year}/${tx.date.month.toString().padLeft(2, '0')}/${tx.date.day.toString().padLeft(2, '0')}';
            final parts = <String>[
              dateStr,
              if (record.relativeTimeLabel != null) record.relativeTimeLabel!,
              if (tx.note != null && tx.note!.trim().isNotEmpty)
                tx.note!.trim(),
            ];
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                final model = TransactionModel.expense(
                  id: tx.id,
                  title: tx.title,
                  money: tx.money,
                  categoryId: tx.categoryId,
                  date: tx.date,
                  note: tx.note,
                );
                Navigator.of(context).pop();
                openTransactionEditor(context, model);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        record.combinedTagLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: primaryColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tx.title.isNotEmpty ? tx.title : '未命名',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.92)
                                  : Colors.black87,
                            ),
                          ),
                          Text(
                            parts.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? Colors.white54 : Colors.black45,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      CurrencyFormatter.format(tx.money),
                      style: TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: primaryColor,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
