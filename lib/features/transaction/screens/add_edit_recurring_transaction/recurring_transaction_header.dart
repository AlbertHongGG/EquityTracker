import 'package:flutter/material.dart';
import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/features/transaction/widgets/form/amount_currency_display.dart';

class RecurringTransactionHeader extends StatelessWidget {
  final TransactionType type;
  final Currency currency;
  final TextEditingController amountController;
  final TextEditingController titleController;
  final FocusNode titleFocusNode;
  final VoidCallback onAmountTap;
  final VoidCallback onCurrencyTap;

  const RecurringTransactionHeader({
    super.key,
    required this.type,
    required this.currency,
    required this.amountController,
    required this.titleController,
    required this.titleFocusNode,
    required this.onAmountTap,
    required this.onCurrencyTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final txtColor = isDark ? Colors.white : Colors.black;
    final accentColor =
        type == TransactionType.income ? AppColors.income : AppColors.expense;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Column(
        children: [
          AmountCurrencyDisplay(
            currencySymbol: currency.symbol,
            amountText: amountController.text,
            accentColor: accentColor,
            onAmountTap: onAmountTap,
            onCurrencyTap: onCurrencyTap,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: titleController,
            focusNode: titleFocusNode,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              color: txtColor,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'What is this for?',
              hintStyle: TextStyle(
                color: Colors.grey.withValues(alpha: 0.5),
              ),
              border: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }
}
