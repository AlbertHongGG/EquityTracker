import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';

/// 統一的 ISO 4217 幣別選擇器底部抽屜。
class CurrencyPickerSheet extends StatelessWidget {
  final String selectedCode;
  final Set<String> disabledCodes;
  final List<String> prioritizedCodes;
  final List<String>? allowedCodes;
  final ValueChanged<Currency> onSelected;
  final String title;

  const CurrencyPickerSheet({
    super.key,
    required this.selectedCode,
    required this.onSelected,
    this.disabledCodes = const {},
    this.prioritizedCodes = const [],
    this.allowedCodes,
    this.title = 'SELECT CURRENCY',
  });

  static Future<Currency?> show(
    BuildContext context, {
    required String selectedCode,
    Set<String> disabledCodes = const {},
    List<String> prioritizedCodes = const [],
    List<String>? allowedCodes,
    String title = 'SELECT CURRENCY',
  }) {
    return showModalBottomSheet<Currency>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => CurrencyPickerSheet(
        selectedCode: selectedCode,
        disabledCodes: disabledCodes,
        prioritizedCodes: prioritizedCodes,
        allowedCodes: allowedCodes,
        title: title,
        onSelected: (currency) => Navigator.pop(ctx, currency),
      ),
    );
  }

  List<Currency> _orderedCurrencies() {
    final ordered = <Currency>[];
    final added = <String>{};
    final allowedSet = allowedCodes?.toSet();

    for (final code in prioritizedCodes) {
      final c = CurrencyRegistry.tryOf(code);
      if (c != null &&
          (allowedSet == null || allowedSet.contains(c.code)) &&
          added.add(c.code)) {
        ordered.add(c);
      }
    }
    if (allowedCodes != null) {
      for (final code in allowedCodes!) {
        final c = CurrencyRegistry.tryOf(code);
        if (c != null && added.add(c.code)) {
          ordered.add(c);
        }
      }
      return ordered;
    }
    for (final c in CurrencyRegistry.supported) {
      if (added.add(c.code)) {
        ordered.add(c);
      }
    }
    return ordered;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;
    final currencies = _orderedCurrencies();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.65,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.paddingOf(context).bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : Colors.black12,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              title,
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white54 : Colors.black54,
                letterSpacing: 1.5,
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
