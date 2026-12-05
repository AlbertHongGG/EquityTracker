import 'package:flutter/material.dart';
import 'package:equity_tracker/core/widgets/app_switch.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/capture_rule.dart';

class CaptureRuleTile extends StatelessWidget {
  final CaptureRule rule;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const CaptureRuleTile({
    super.key,
    required this.rule,
    required this.onToggle,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final baseColor = rule.isEnabled
        ? theme.colorScheme.primary
        : (isDark ? Colors.white38 : Colors.grey.shade400);

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: baseColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.credit_card_rounded,
                color: baseColor,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    rule.name,
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: rule.isEnabled
                          ? (isDark ? Colors.white : const Color(0xFF1A1D2B))
                          : Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Title: ${rule.transactionTitle}',
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 12,
                      color: isDark ? Colors.white54 : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            AppSwitch(
              value: rule.isEnabled,
              onChanged: onToggle,
            ),
          ],
        ),
      ),
    );
  }
}
