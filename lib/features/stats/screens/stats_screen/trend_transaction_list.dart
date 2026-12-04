import 'package:flutter/material.dart';
import 'package:equity_tracker/core/router/app_router.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/domain/calculate_daily_totals_usecase.dart';
import 'package:equity_tracker/features/transaction/widgets/common/date_header.dart';
import 'package:equity_tracker/features/transaction/widgets/common/exchange_transaction_item.dart';
import 'package:equity_tracker/features/transaction/widgets/common/transaction_item.dart';

class TrendTransactionList extends StatelessWidget {
  final int? selectedDay;
  final DateTime month;
  final List<TransactionModel> transactions;
  final String currencyCode;

  const TrendTransactionList({
    super.key,
    required this.selectedDay,
    required this.month,
    required this.transactions,
    required this.currencyCode,
  });

  @override
  Widget build(BuildContext context) {
    if (selectedDay == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 100),
        child: Center(
          child: Text(
            'Select a day to view transactions',
            style: TextStyle(color: Theme.of(context).hintColor),
          ),
        ),
      );
    }

    if (transactions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 100),
        child: Center(
          child: Text(
            'No transactions',
            style: TextStyle(color: Theme.of(context).hintColor),
          ),
        ),
      );
    }

    final dayTotal = const CalculateDailyTotalsUseCase().execute(
      transactions: transactions,
      currencyCode: currencyCode,
    );

    return ListView(
      padding: const EdgeInsets.only(
        left: 16,
        right: 16,
        top: 10,
        bottom: 100,
      ),
      children: [
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DateHeader(
                date: DateTime(
                  month.year,
                  month.month,
                  selectedDay!,
                ),
                netAmount: dayTotal,
              ),
              for (var i = 0; i < transactions.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.only(
                      left: 74,
                      right: 16,
                    ),
                    child: Divider(
                      height: 1,
                      thickness: 1,
                      color:
                          Theme.of(context).dividerColor.withValues(alpha: 0.1),
                    ),
                  ),
                if (transactions[i].isExchange)
                  ExchangeTransactionItem(
                    transaction: transactions[i],
                    activeCurrencyCode: currencyCode,
                    onTap: () => openTransactionEditor(context, transactions[i]),
                  )
                else
                  TransactionItem(
                    transaction: transactions[i],
                    onTap: () => openTransactionEditor(context, transactions[i]),
                  ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }
}
