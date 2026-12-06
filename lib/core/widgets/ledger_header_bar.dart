import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:equity_tracker/core/theme/app_theme.dart';

/// 帳本主頁專用的對稱置中頂部導覽列。
///
/// 透過 [CustomMultiChildLayout] 確保 [center] 在空間允許時嚴格置於螢幕水平正中央，
/// 並於窄螢幕或大字體下自動夾擠而不重疊。
class LedgerHeaderBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget? leading;
  final Widget center;
  final List<Widget> actions;
  final double height;
  final double horizontalPadding;
  final double actionSpacing;
  final double minCenterGap;
  final Color? backgroundColor;
  final SystemUiOverlayStyle? systemOverlayStyle;

  const LedgerHeaderBar({
    super.key,
    this.leading,
    required this.center,
    this.actions = const [],
    this.height = kToolbarHeight,
    this.horizontalPadding = 12,
    this.actionSpacing = 4,
    this.minCenterGap = 8,
    this.backgroundColor,
    this.systemOverlayStyle,
  });

  @override
  Size get preferredSize => Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final overlayStyle = systemOverlayStyle ??
        AppTheme.systemOverlayStyleFor(Theme.of(context).brightness);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Container(
        height: height,
        color: backgroundColor ?? Colors.transparent,
        child: CustomMultiChildLayout(
          delegate: _LedgerHeaderLayoutDelegate(
            horizontalPadding: horizontalPadding,
            minCenterGap: minCenterGap,
          ),
          children: [
            if (leading != null)
              LayoutId(
                id: _HeaderSlot.leading,
                child: leading!,
              ),
            LayoutId(
              id: _HeaderSlot.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: center,
              ),
            ),
            if (actions.isNotEmpty)
              LayoutId(
                id: _HeaderSlot.actions,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) SizedBox(width: actionSpacing),
                      actions[i],
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 供 `CustomScrollView` 使用的 [LedgerHeaderBar] Sliver 包裝器。
class SliverLedgerHeaderBar extends StatelessWidget {
  final Widget? leading;
  final Widget center;
  final List<Widget> actions;
  final double height;
  final double horizontalPadding;
  final double actionSpacing;
  final Color? backgroundColor;
  final SystemUiOverlayStyle? systemOverlayStyle;

  const SliverLedgerHeaderBar({
    super.key,
    this.leading,
    required this.center,
    this.actions = const [],
    this.height = kToolbarHeight,
    this.horizontalPadding = 12,
    this.actionSpacing = 4,
    this.backgroundColor,
    this.systemOverlayStyle,
  });

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? Theme.of(context).scaffoldBackgroundColor;
    return SliverToBoxAdapter(
      child: ColoredBox(
        color: bg,
        child: SafeArea(
          bottom: false,
          child: LedgerHeaderBar(
            leading: leading,
            center: center,
            actions: actions,
            height: height,
            horizontalPadding: horizontalPadding,
            actionSpacing: actionSpacing,
            backgroundColor: bg,
            systemOverlayStyle: systemOverlayStyle,
          ),
        ),
      ),
    );
  }
}

enum _HeaderSlot { leading, center, actions }

class _LedgerHeaderLayoutDelegate extends MultiChildLayoutDelegate {
  final double horizontalPadding;
  final double minCenterGap;

  _LedgerHeaderLayoutDelegate({
    required this.horizontalPadding,
    required this.minCenterGap,
  });

  @override
  void performLayout(Size size) {
    final maxSideWidth = math.max(0.0, size.width * 0.4);
    Size leadingSize = Size.zero;
    Size actionsSize = Size.zero;

    if (hasChild(_HeaderSlot.leading)) {
      leadingSize = layoutChild(
        _HeaderSlot.leading,
        BoxConstraints(maxWidth: maxSideWidth, maxHeight: size.height),
      );
      positionChild(
        _HeaderSlot.leading,
        Offset(horizontalPadding, (size.height - leadingSize.height) / 2),
      );
    }

    if (hasChild(_HeaderSlot.actions)) {
      actionsSize = layoutChild(
        _HeaderSlot.actions,
        BoxConstraints(maxWidth: maxSideWidth, maxHeight: size.height),
      );
      positionChild(
        _HeaderSlot.actions,
        Offset(
          size.width - horizontalPadding - actionsSize.width,
          (size.height - actionsSize.height) / 2,
        ),
      );
    }

    if (hasChild(_HeaderSlot.center)) {
      final leftEdge =
          horizontalPadding + (leadingSize.width > 0 ? leadingSize.width + minCenterGap : 0);
      final rightEdge =
          size.width - horizontalPadding - (actionsSize.width > 0 ? actionsSize.width + minCenterGap : 0);
      final availableCenterWidth = math.max(0.0, rightEdge - leftEdge);

      final centerSize = layoutChild(
        _HeaderSlot.center,
        BoxConstraints(maxWidth: availableCenterWidth, maxHeight: size.height),
      );

      final idealX = (size.width - centerSize.width) / 2;
      final minX = leftEdge;
      final maxX = math.max(minX, rightEdge - centerSize.width);
      final resolvedX = idealX.clamp(minX, maxX);

      positionChild(
        _HeaderSlot.center,
        Offset(resolvedX, (size.height - centerSize.height) / 2),
      );
    }
  }

  @override
  bool shouldRelayout(covariant _LedgerHeaderLayoutDelegate oldDelegate) {
    return oldDelegate.horizontalPadding != horizontalPadding ||
        oldDelegate.minCenterGap != minCenterGap;
  }
}
