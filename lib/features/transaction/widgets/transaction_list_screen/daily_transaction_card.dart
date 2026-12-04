import 'package:flutter/material.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:equity_tracker/core/router/app_router.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/domain/calculate_daily_totals_usecase.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/add_edit_transaction_screen.dart';
import 'package:equity_tracker/features/transaction/widgets/common/date_header.dart';
import 'package:equity_tracker/features/transaction/widgets/common/exchange_transaction_item.dart';
import 'package:equity_tracker/features/transaction/widgets/common/transaction_item.dart';

class DailyTransactionCard extends StatelessWidget {
  final DateTime date;
  final List<TransactionModel> transactions;
  final int index;
  final String activeCurrencyCode;

  const DailyTransactionCard({
    super.key,
    required this.date,
    required this.transactions,
    required this.index,
    required this.activeCurrencyCode,
  });

  @override
  Widget build(BuildContext context) {
    const dailyTotalsUseCase = CalculateDailyTotalsUseCase();
    final dayNet = dailyTotalsUseCase.execute(
      transactions: transactions,
      currencyCode: activeCurrencyCode,
    );

    return AnimationConfiguration.staggeredList(
      position: index,
      duration: const Duration(milliseconds: 375),
      child: SlideAnimation(
        verticalOffset: 50.0,
        child: FadeInAnimation(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            AddEditTransactionScreen(initialDate: date),
                      ),
                    );
                  },
                  child: DateHeader(
                    date: date,
                    netAmount: dayNet,
                  ),
                ),
                for (var i = 0; i < transactions.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 74, right: 16),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.05),
                      ),
                    ),
                  if (transactions[i].isExchange)
                    ExchangeTransactionItem(
                      transaction: transactions[i],
                      activeCurrencyCode: activeCurrencyCode,
                      onTap: () =>
                          openTransactionEditor(context, transactions[i]),
                    )
                  else
                    TransactionItem(
                      transaction: transactions[i],
                      onTap: () =>
                          openTransactionEditor(context, transactions[i]),
                    ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
