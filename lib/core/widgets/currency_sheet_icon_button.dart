import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/widgets/currency_picker_sheet.dart';

/// 頂部左上角純圖示幣別切換按鈕（點擊喚起共用底部抽屜 [CurrencyPickerSheet]）。
class CurrencySheetIconButton extends StatelessWidget {
  final List<String> currencyCodes;
  final String selectedCurrencyCode;
  final ValueChanged<String> onSelected;

  const CurrencySheetIconButton({
    super.key,
    required this.currencyCodes,
    required this.selectedCurrencyCode,
    required this.onSelected,
  });

  Future<void> _openSheet(BuildContext context) async {
    HapticFeedback.selectionClick();
    final currencies = currencyCodes
        .map(CurrencyRegistry.tryOf)
        .whereType<Currency>()
        .toList(growable: false);

    final picked = await CurrencyPickerSheet.show(
      context,
      currencies: currencies,
      selectedCode: selectedCurrencyCode,
      title: 'VIEW CURRENCY',
    );
    if (picked != null && picked.code != selectedCurrencyCode) {
      onSelected(picked.code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      onPressed: () => _openSheet(context),
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      padding: EdgeInsets.zero,
      tooltip: 'Switch Currency',
      icon: Icon(
        Icons.paid_outlined,
        color: isDark ? Colors.white70 : Colors.black54,
        size: 24,
      ),
    );
  }
}
