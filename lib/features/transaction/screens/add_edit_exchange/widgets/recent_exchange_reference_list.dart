import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

/// 換匯頁下方「近期換匯參考」清單元件。
class RecentExchangeReferenceList extends StatelessWidget {
  final List<TransactionModel> exchanges;
  final String activeFromCurrencyCode;
  final String activeToCurrencyCode;
  final ValueChanged<TransactionModel> onSelectReference;

  const RecentExchangeReferenceList({
    super.key,
    required this.exchanges,
    required this.activeFromCurrencyCode,
    required this.activeToCurrencyCode,
    required this.onSelectReference,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headerColor = isDark ? Colors.white54 : Colors.black54;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '近期換匯參考',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: headerColor,
              ),
            ),
            if (exchanges.isNotEmpty)
              Text(
                '點擊套用幣別',
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.white38 : Colors.black38,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (exchanges.isEmpty)
          _EmptyExchangeState(isDark: isDark)
        else
          Column(
            children: [
              for (int i = 0; i < exchanges.length; i++) ...[
                _RecentExchangeTile(
                  transaction: exchanges[i],
                  isMatchingPair: exchanges[i].money.currencyCode ==
                          activeFromCurrencyCode &&
                      exchanges[i].exchangeDetail?.received.currencyCode ==
                          activeToCurrencyCode,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelectReference(exchanges[i]);
                  },
                ),
                if (i < exchanges.length - 1) const SizedBox(height: 10),
              ],
            ],
          ),
      ],
    );
  }
}

class _RecentExchangeTile extends StatelessWidget {
  final TransactionModel transaction;
  final bool isMatchingPair;
  final VoidCallback onTap;

  const _RecentExchangeTile({
    required this.transaction,
    required this.isMatchingPair,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final detail = transaction.exchangeDetail;
    if (detail == null) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;
    final spent = transaction.money;
    final received = detail.received;
    final title = (transaction.title?.trim().isNotEmpty ?? false)
        ? transaction.title!.trim()
        : '${spent.currencyCode} → ${received.currencyCode}';
    final dateText = DateFormat('MM/dd').format(transaction.date);
    final rateText =
        (spent.majorUnits / received.majorUnits).toStringAsFixed(4);

    final bgColor = isDark
        ? Colors.white.withValues(alpha: 0.045)
        : Colors.black.withValues(alpha: 0.025);
    final borderColor = isMatchingPair
        ? primaryColor.withValues(alpha: 0.28)
        : (isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.black.withValues(alpha: 0.05));

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            children: [
              // 日期徽章
              Container(
                width: 44,
                padding: const EdgeInsets.symmetric(vertical: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  dateText,
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // 標題與雙邊金額流向
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            CurrencyFormatter.format(spent),
                            style: TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.expense.withValues(alpha: 0.85),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: Icon(
                              Icons.arrow_forward_rounded,
                              size: 12,
                              color: isDark ? Colors.white38 : Colors.black38,
                            ),
                          ),
                          Text(
                            CurrencyFormatter.format(received),
                            style: TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.income.withValues(alpha: 0.9),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // 右側純數值匯率對齊欄
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    rateText,
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: primaryColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '匯率',
                    style: TextStyle(
                      fontSize: 10,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyExchangeState extends StatelessWidget {
  final bool isDark;

  const _EmptyExchangeState({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.currency_exchange_rounded,
            size: 28,
            color: isDark ? Colors.white24 : Colors.black26,
          ),
          const SizedBox(height: 10),
          Text(
            '尚無近期換匯紀錄',
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ),
        ],
      ),
    );
  }
}
