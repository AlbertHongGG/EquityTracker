import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';

class DateHeader extends StatelessWidget {
  final DateTime date;

  /// 當日單幣別收支淨額（排除換匯；若當日僅有換匯則為 `null`）。
  final Money? netAmount;

  const DateHeader({
    super.key,
    required this.date,
    this.netAmount,
  });

  @override
  Widget build(BuildContext context) {
    Color totalColor = AppColors.textSecondaryDark;
    if (netAmount != null) {
      if (netAmount!.isPositive) totalColor = AppColors.income;
      if (netAmount!.isNegative) totalColor = AppColors.expense;
    }

    final dateStr = DateFormat('MM/dd').format(date);
    final weekdayStr = _getWeekdayString(date.weekday);
    final now = DateTime.now();
    final isToday =
        now.year == date.year && now.month == date.month && now.day == date.day;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(
                isToday ? 'Today' : weekdayStr,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
              ),
              const SizedBox(width: 8),
              Text(
                dateStr,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.6),
                    ),
              ),
            ],
          ),
          if (netAmount != null)
            Text(
              CurrencyFormatter.format(netAmount!),
              style: TextStyle(
                color: totalColor,
                fontWeight: FontWeight.bold,
                fontSize: 16,
                fontFamily: 'Outfit',
              ),
            ),
        ],
      ),
    );
  }

  String _getWeekdayString(int weekday) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    if (weekday >= 1 && weekday <= 7) {
      return weekdays[weekday - 1];
    }
    return '';
  }
}
