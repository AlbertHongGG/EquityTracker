import 'package:flutter/material.dart';
import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/widgets/currency_picker_sheet.dart';
import 'package:equity_tracker/core/widgets/scale_button.dart';

/// 頂部左側幣別簡寫浮面徽章按鈕（點擊喚起共用底部抽屜 [CurrencyPickerSheet]）。
class CurrencyBadgeButton extends StatelessWidget {
  final List<String> currencyCodes;
  final String selectedCurrencyCode;
  final ValueChanged<String> onSelected;
  final String sheetTitle;

  const CurrencyBadgeButton({
    super.key,
    required this.currencyCodes,
    required this.selectedCurrencyCode,
    required this.onSelected,
    this.sheetTitle = 'VIEW CURRENCY',
  });

  Future<void> _openSheet(BuildContext context) async {
    final currencies = currencyCodes
        .map(CurrencyRegistry.tryOf)
        .whereType<Currency>()
        .toList(growable: false);

    final picked = await CurrencyPickerSheet.show(
      context,
      currencies: currencies,
      selectedCode: selectedCurrencyCode,
      title: sheetTitle,
    );
    if (picked != null && picked.code != selectedCurrencyCode) {
      onSelected(picked.code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final code = selectedCurrencyCode.toUpperCase();
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final chevronColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Semantics(
      button: true,
      label: 'Switch Currency, current $code',
      child: Tooltip(
        message: 'Switch Currency',
        child: ScaleButton(
          scale: 0.94,
          onTap: () => _openSheet(context),
          child: Container(
            height: 32,
            padding: const EdgeInsets.only(left: 10, right: 7),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(12),
              border: isDark
                  ? Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                      width: 1,
                    )
                  : null,
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  transitionBuilder: (child, animation) =>
                      FadeTransition(opacity: animation, child: child),
                  child: Text(
                    code,
                    key: ValueKey(code),
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      height: 1.0,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: textColor,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.unfold_more_rounded,
                  size: 13,
                  color: chevronColor.withValues(alpha: 0.75),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
