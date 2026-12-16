import 'package:flutter/material.dart';

/// 抽屜標題列次要動作描述 (Value Object)
class SheetHeaderAction {
  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;

  const SheetHeaderAction({
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });
}

/// LensWise 標準抽屜標題列 (LensWiseSheetHeader)
/// 左右嚴格對稱：左側 48dp 槽位（可選 32dp 次要圓形圖示鈕）+ 置中追蹤字距標題 + 右側 32dp 實心圓確認按鈕。
class LensWiseSheetHeader extends StatelessWidget {
  final String title;
  final VoidCallback onConfirm;
  final SheetHeaderAction? leadingAction;
  final bool? isDark;

  const LensWiseSheetHeader({
    super.key,
    required this.title,
    required this.onConfirm,
    this.leadingAction,
    this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveDark =
        isDark ?? (Theme.of(context).brightness == Brightness.dark);
    final secondaryTextColor = effectiveDark
        ? Colors.white.withValues(alpha: 0.54)
        : Colors.black.withValues(alpha: 0.54);
    final checkButtonBgColor =
        effectiveDark ? const Color(0xFF475569) : const Color(0xFF334155);
    final leadingButtonBgColor = effectiveDark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.black.withValues(alpha: 0.06);
    final leadingIconColor = effectiveDark
        ? Colors.white.withValues(alpha: 0.78)
        : const Color(0xFF475569);

    Widget buildLeading() {
      final action = leadingAction;
      if (action == null) {
        return const SizedBox(width: 48);
      }
      final button = SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: GestureDetector(
            onTap: action.onPressed,
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: leadingButtonBgColor,
                shape: BoxShape.circle,
              ),
              child: Icon(
                action.icon,
                color: leadingIconColor,
                size: 18,
              ),
            ),
          ),
        ),
      );
      if (action.tooltip != null && action.tooltip!.isNotEmpty) {
        return Tooltip(message: action.tooltip!, child: button);
      }
      return button;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          buildLeading(),
          Expanded(
            child: Text(
              title.toUpperCase(),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
