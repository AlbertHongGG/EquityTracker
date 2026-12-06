import 'package:flutter/material.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';

/// 頂部導覽列專用的緊湊動作按鈕。
///
/// 避免 Material 3 預設 `IconButton` 強制 48×48 占位導致右側群組過寬、擠壓置中標題。
class HeaderActionButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;
  final double size;
  final double iconSize;
  final bool isActive;
  final Color? iconColor;

  const HeaderActionButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 34,
    this.iconSize = 22,
    this.isActive = false,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultColor = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    final activeColor =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final resolvedColor = iconColor ?? (isActive ? activeColor : defaultColor);

    final button = SizedBox(
      width: size,
      height: size,
      child: Material(
        color: isActive
            ? (isDark
                ? Colors.white.withValues(alpha: 0.10)
                : Colors.black.withValues(alpha: 0.06))
            : Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: Center(
            child: Icon(
              icon,
              size: iconSize,
              color: resolvedColor,
            ),
          ),
        ),
      ),
    );

    if (tooltip == null || tooltip!.isEmpty) {
      return button;
    }

    return Tooltip(
      message: tooltip!,
      child: button,
    );
  }
}
