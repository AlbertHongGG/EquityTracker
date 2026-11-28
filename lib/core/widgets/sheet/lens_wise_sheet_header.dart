import 'package:flutter/material.dart';

/// LensWise 標準抽屜標題列 (LensWiseSheetHeader)
/// 左右嚴格對稱：左側 48dp Spacer + 置中追蹤字距標題 + 右側 32dp 實心圓確認按鈕。
class LensWiseSheetHeader extends StatelessWidget {
  final String title;
  final VoidCallback onConfirm;
  final bool? isDark;

  const LensWiseSheetHeader({
    super.key,
    required this.title,
    required this.onConfirm,
    this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveDark = isDark ?? (Theme.of(context).brightness == Brightness.dark);
    final secondaryTextColor = effectiveDark
        ? Colors.white.withValues(alpha: 0.54)
        : Colors.black.withValues(alpha: 0.54);
    final checkButtonBgColor =
        effectiveDark ? const Color(0xFF475569) : const Color(0xFF334155);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          const SizedBox(width: 48),
          Expanded(
            child: Text(
              title.toUpperCase(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                letterSpacing: 2.0,
                color: secondaryTextColor,
              ),
            ),
          ),
          SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: GestureDetector(
                onTap: onConfirm,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: checkButtonBgColor,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
