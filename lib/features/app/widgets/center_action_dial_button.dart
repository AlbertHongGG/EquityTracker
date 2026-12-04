import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:equity_tracker/features/app/domain/creation_mode.dart';

/// 底部中央可上滑／下滑切換新增模式的滾輪動畫按鈕。
///
/// 互動規格：
/// - 垂直上滑／下滑超過閾值：觸覺回饋 + 阻尼跟手 + 滾輪翻轉動畫切換 [CreationMode]。
/// - 點擊：依目前模式導向記帳頁或換匯頁。
/// - 長按：開啟 AI 記帳視窗（與原體驗完全相容）。
class CenterActionDialButton extends ConsumerStatefulWidget {
  final ValueChanged<CreationMode> onActivate;
  final VoidCallback onLongPress;

  const CenterActionDialButton({
    super.key,
    required this.onActivate,
    required this.onLongPress,
  });

  @override
  ConsumerState<CenterActionDialButton> createState() =>
      _CenterActionDialButtonState();
}

class _CenterActionDialButtonState
    extends ConsumerState<CenterActionDialButton> {
  static const double _dragThreshold = 14.0;
  static const double _velocityThreshold = 200.0;

  double _dragDelta = 0.0;
  int _lastDirection = 1;
  bool _isPressed = false;

  void _triggerModeSwitch(int direction) {
    HapticFeedback.selectionClick();
    setState(() {
      _lastDirection = direction >= 0 ? 1 : -1;
      _dragDelta = 0.0;
    });
    ref.read(creationModeProvider.notifier).cycle(direction);
  }

  Widget _buildIconFor(CreationMode mode) {
    switch (mode) {
      case CreationMode.transaction:
        return const FaIcon(
          FontAwesomeIcons.plus,
          key: ValueKey(CreationMode.transaction),
          color: Colors.white,
          size: 20,
        );
      case CreationMode.exchange:
        return const Icon(
          Icons.currency_exchange_rounded,
          key: ValueKey(CreationMode.exchange),
          color: Colors.white,
          size: 22,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(creationModeProvider);
    final primary = Theme.of(context).primaryColor;
    final colors = [primary, primary.withValues(alpha: 0.8)];
    final dampedOffset = (_dragDelta * 0.35).clamp(-7.0, 7.0);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapCancel: () => setState(() => _isPressed = false),
      onTapUp: (_) => setState(() => _isPressed = false),
      onTap: () => widget.onActivate(mode),
      onLongPress: () {
        setState(() => _isPressed = false);
        HapticFeedback.mediumImpact();
        widget.onLongPress();
      },
      onVerticalDragStart: (_) {
        setState(() {
          _isPressed = false;
          _dragDelta = 0.0;
        });
      },
      onVerticalDragUpdate: (details) {
        setState(() {
          _dragDelta += details.delta.dy;
        });
      },
      onVerticalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0.0;
        if (_dragDelta <= -_dragThreshold || velocity <= -_velocityThreshold) {
          // 上滑
          _triggerModeSwitch(1);
        } else if (_dragDelta >= _dragThreshold ||
            velocity >= _velocityThreshold) {
          // 下滑
          _triggerModeSwitch(-1);
        } else {
          setState(() => _dragDelta = 0.0);
        }
      },
      onVerticalDragCancel: () {
        setState(() => _dragDelta = 0.0);
      },
      child: AnimatedScale(
        scale: _isPressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          height: 50,
          width: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: colors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: primary.withValues(alpha: 0.4),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipOval(
            child: Stack(
              alignment: Alignment.center,
              children: [
                // 細微上下滑動提示微點
                Positioned(
                  top: 5,
                  child: Container(
                    width: 4,
                    height: 2,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 5,
                  child: Container(
                    width: 4,
                    height: 2,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
                // 跟手位移 + 滾輪翻轉切換動畫
                Transform.translate(
                  offset: Offset(0, dampedOffset),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      final isIncoming =
                          child.key == ValueKey<CreationMode>(mode);
                      final beginOffset = isIncoming
                          ? Offset(0, _lastDirection > 0 ? 0.75 : -0.75)
                          : Offset(0, _lastDirection > 0 ? -0.75 : 0.75);
                      return SlideTransition(
                        position: Tween<Offset>(
                          begin: beginOffset,
                          end: Offset.zero,
                        ).animate(animation),
                        child: FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.75, end: 1.0)
                                .animate(animation),
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: _buildIconFor(mode),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
