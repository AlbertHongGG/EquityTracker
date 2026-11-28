import 'package:flutter/material.dart';
import 'package:equity_tracker/core/widgets/scale_button.dart';

/// 統一視覺的無邊框純圓形明細按鈕 (DetailIconButton)
/// 不區分是否已填寫明細狀態，恆定呈現柔和圓形底色與純 Icon。
class DetailIconButton extends StatelessWidget {
  final VoidCallback onPressed;

  const DetailIconButton({
    super.key,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.grey[100]!;
    final iconColor = isDark ? Colors.white70 : const Color(0xFF475569);

    return ScaleButton(
      onPressed: onPressed,
      scale: 0.92,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: bgColor,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.receipt_long_outlined,
          size: 22,
          color: iconColor,
        ),
      ),
    );
  }
}
