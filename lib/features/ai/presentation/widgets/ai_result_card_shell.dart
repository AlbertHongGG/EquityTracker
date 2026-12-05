import 'package:flutter/material.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';

/// 所有 AI 結果附件卡片共用之統一視覺容器 (SSOT)
///
/// 統一外框、圓角、1px 細框、微陰影與標準標頭（圓角方塊圖示 + 標題 + 徽章）。
class AiResultCardShell extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? badgeText;
  final Color? accentColor;
  final bool isDark;
  final List<Widget> children;

  const AiResultCardShell({
    super.key,
    required this.icon,
    required this.title,
    this.badgeText,
    this.accentColor,
    required this.isDark,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveAccent = accentColor ?? Theme.of(context).primaryColor;
    final cardBg = isDark ? AppColors.surfaceDark : Colors.white;
    final borderColor = accentColor != null
        ? effectiveAccent.withValues(alpha: 0.25)
        : (isDark ? Colors.white12 : Colors.black12);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
          bottomRight: Radius.circular(20),
          bottomLeft: Radius.circular(4),
        ),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: effectiveAccent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  icon,
                  size: 15,
                  color: effectiveAccent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              if (badgeText != null && badgeText!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: effectiveAccent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    badgeText!,
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: effectiveAccent,
                    ),
                  ),
                ),
            ],
          ),
          ...children,
        ],
      ),
    );
  }
}

/// 支援預設截斷並一鍵展開／收合的輕量明細清單元件
class AiExpandableList<T> extends StatefulWidget {
  final List<T> items;
  final int initialVisibleCount;
  final bool isDark;
  final bool showDividers;
  final Color? accentColor;
  final Widget Function(BuildContext context, T item) itemBuilder;

  const AiExpandableList({
    super.key,
    required this.items,
    this.initialVisibleCount = 5,
    required this.isDark,
    this.showDividers = true,
    this.accentColor,
    required this.itemBuilder,
  });

  @override
  State<AiExpandableList<T>> createState() => _AiExpandableListState<T>();
}

class _AiExpandableListState<T> extends State<AiExpandableList<T>> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final total = widget.items.length;
    final hasOverflow = total > widget.initialVisibleCount;
    final visibleItems = (_expanded || !hasOverflow)
        ? widget.items
        : widget.items.take(widget.initialVisibleCount).toList(growable: false);
    final hiddenCount = total - widget.initialVisibleCount;
    final effectiveAccent =
        widget.accentColor ?? Theme.of(context).primaryColor;
    final dividerColor = widget.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < visibleItems.length; i++) ...[
          if (widget.showDividers && i > 0)
            Divider(height: 1, thickness: 1, color: dividerColor),
          widget.itemBuilder(context, visibleItems[i]),
        ],
        if (hasOverflow)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 16,
                      color: effectiveAccent,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _expanded ? '收合明細' : '展開其餘 $hiddenCount 筆',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: effectiveAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
