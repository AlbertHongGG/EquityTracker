import 'package:flutter/material.dart';
import 'package:equity_tracker/core/currency/currency.dart';
import 'package:equity_tracker/core/widgets/app_switch.dart';

class CurrencyToggleTile extends StatelessWidget {
  final Currency currency;
  final bool isPrimary;
  final bool isEnabled;
  final ValueChanged<bool> onToggle;

  const CurrencyToggleTile({
    super.key,
    required this.currency,
    required this.isPrimary,
    required this.isEnabled,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = theme.colorScheme.primary;
    final active = isPrimary || isEnabled;

    final badgeBg = isPrimary
        ? primaryColor.withValues(alpha: 0.14)
        : (active
              ? primaryColor.withValues(alpha: 0.10)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04)));

    final symbolColor = active
        ? primaryColor
        : (isDark ? Colors.white38 : Colors.grey.shade500);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              currency.symbol,
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: symbolColor,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  currency.code,
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: active
                        ? (isDark ? Colors.white : const Color(0xFF1A1D2B))
                        : Colors.grey,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  currency.displayName,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : Colors.grey.shade600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (isPrimary)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Primary',
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: primaryColor,
                ),
              ),
            )
          else
            AppSwitch(
              value: isEnabled,
              onChanged: onToggle,
            ),
        ],
      ),
    );
  }
}
