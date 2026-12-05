import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_handle.dart';

/// 純展示型的 ISO 4217 幣別選擇器底部抽屜。
///
/// 過濾與常用度排序皆由呼叫端（[CurrencyRanker] / Provider）於進入前完成。
class CurrencyPickerSheet extends StatelessWidget {
  final List<Currency> currencies;
  final String selectedCode;
  final Set<String> disabledCodes;
  final ValueChanged<Currency> onSelected;
  final String title;

  const CurrencyPickerSheet({
    super.key,
    required this.currencies,
    required this.selectedCode,
    required this.onSelected,
    this.disabledCodes = const {},
    this.title = 'SELECT CURRENCY',
  });

  static Future<Currency?> show(
    BuildContext context, {
    required List<Currency> currencies,
    required String selectedCode,
    Set<String> disabledCodes = const {},
    String title = 'SELECT CURRENCY',
  }) {
    return showModalBottomSheet<Currency>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => CurrencyPickerSheet(
        currencies: currencies,
        selectedCode: selectedCode,
        disabledCodes: disabledCodes,
        title: title,
        onSelected: (currency) => Navigator.pop(ctx, currency),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.65,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.paddingOf(context).bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LensWiseSheetHandle(isDark: isDark),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              title,
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white54 : Colors.black54,
                letterSpacing: 2.0,
              ),
            ),
          ),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: currencies.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, index) {
                final currency = currencies[index];
                final isSelected = currency.code == selectedCode;
                final isDisabled = disabledCodes.contains(currency.code);

                return Opacity(
                  opacity: isDisabled ? 0.35 : 1.0,
                  child: Material(
                    color: isSelected
                        ? primaryColor.withValues(alpha: 0.14)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: isDisabled
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              onSelected(currency);
                            },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : Colors.black.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                currency.symbol,
                                style: TextStyle(
                                  fontFamily: 'Outfit',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: isSelected
                                      ? primaryColor
                                      : (isDark
                                            ? Colors.white
                                            : Colors.black87),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    currency.code,
                                    style: TextStyle(
                                      fontFamily: 'Outfit',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: isSelected
                                          ? primaryColor
                                          : (isDark
                                                ? Colors.white
                                                : Colors.black87),
                                    ),
                                  ),
                                  Text(
                                    currency.displayName,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white54
                                          : Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              Icon(
                                Icons.check_circle_rounded,
                                color: primaryColor,
                                size: 22,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
