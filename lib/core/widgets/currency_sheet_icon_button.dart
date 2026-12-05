import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    final picked = await CurrencyPickerSheet.show(
      context,
      selectedCode: selectedCurrencyCode,
      allowedCodes: currencyCodes,
      prioritizedCodes: currencyCodes,
      title: '切換檢視幣別',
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
      tooltip: '切換幣別',
      icon: Icon(
        Icons.paid_outlined,
        color: isDark ? Colors.white70 : Colors.black54,
        size: 24,
      ),
    );
  }
}
