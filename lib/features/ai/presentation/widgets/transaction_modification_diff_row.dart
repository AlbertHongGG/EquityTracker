import 'package:flutter/material.dart';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';

/// 單筆帳務 Before → After 差異展示列（供預覽確認卡與完成結果卡共用，確保視覺一致且零重複）
class TransactionModificationDiffRow extends StatelessWidget {
  final TransactionModificationProposal proposal;
  final bool isDark;
  final Color? accentColor;

  const TransactionModificationDiffRow({
    super.key,
    required this.proposal,
    required this.isDark,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final accent = accentColor ?? Theme.of(context).primaryColor;
    final primaryText = isDark ? Colors.white : Colors.black87;
    final mutedText = isDark ? Colors.white54 : Colors.black45;
    final changed = proposal.changedFields;

    final titleChanged = changed.contains(ModificationField.title);
    final amountChanged = changed.contains(ModificationField.amount);
    final categoryChanged = changed.contains(ModificationField.category);
    final noteChanged = changed.contains(ModificationField.note);
    final dateChanged = changed.contains(ModificationField.date);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      proposal.afterTitle.isNotEmpty
                          ? proposal.afterTitle
                          : '未命名',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: primaryText,
                      ),
                    ),
                    if (titleChanged) ...[
                      const SizedBox(height: 2),
                      Text(
                        proposal.before.title.isNotEmpty
                            ? proposal.before.title
                            : '未命名',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: mutedText,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    CurrencyFormatter.format(proposal.afterMoney),
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: amountChanged ? accent : primaryText,
                    ),
                  ),
                  if (amountChanged)
                    Text(
                      CurrencyFormatter.format(proposal.before.money),
                      style: TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 11,
                        color: mutedText,
                        decoration: TextDecoration.lineThrough,
                      ),
                    )
                  else
                    Text(
                      _formatMonthDay(proposal.before.date),
                      style: TextStyle(
                        fontSize: 11,
                        color: mutedText,
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (categoryChanged) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  proposal.beforeCategoryName,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: mutedText,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    size: 12,
                    color: mutedText,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    proposal.afterCategoryName,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (noteChanged) ...[
            const SizedBox(height: 5),
            Text(
              _formatNoteDiff(
                beforeNote: proposal.before.note,
                afterNote: proposal.afterNote,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ],
          if (dateChanged) ...[
            const SizedBox(height: 4),
            Text(
              '日期：${_formatFullDate(proposal.before.date)} → ${_formatFullDate(proposal.afterDate)}',
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatNoteDiff({String? beforeNote, String? afterNote}) {
    final beforeTrim = beforeNote?.trim() ?? '';
    final afterTrim = afterNote?.trim() ?? '';
    if (afterTrim.isEmpty) {
      return '備註：已清除（原：$beforeTrim）';
    }
    if (beforeTrim.isEmpty) {
      return '備註：+ $afterTrim';
    }
    return '備註：$beforeTrim → $afterTrim';
  }

  String _formatMonthDay(DateTime d) =>
      '${d.month}/${d.day.toString().padLeft(2, '0')}';

  String _formatFullDate(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
}
