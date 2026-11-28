import 'package:flutter/material.dart';
import 'package:equity_tracker/core/widgets/scale_button.dart';

/// 無邊框純圓形明細按鈕 (DetailIconButton)
/// 支援狀態底色平滑漸變、右上角指示點彈性動畫，以及明細更新時的微幅彈跳回饋。
class DetailIconButton extends StatefulWidget {
  final bool hasDetails;
  final int detailsVersion;
  final VoidCallback onPressed;

  const DetailIconButton({
    super.key,
    required this.hasDetails,
    this.detailsVersion = 0,
    required this.onPressed,
  });

  @override
  State<DetailIconButton> createState() => _DetailIconButtonState();
}

class _DetailIconButtonState extends State<DetailIconButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounceController;
  late final Animation<double> _bounceAnimation;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _bounceAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.16)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.16, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 55,
      ),
    ]).animate(_bounceController);
  }

  @override
  void didUpdateWidget(covariant DetailIconButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.detailsVersion > oldWidget.detailsVersion) {
      _bounceController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _bounceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;
    final bgColor = widget.hasDetails
        ? primaryColor.withValues(alpha: isDark ? 0.22 : 0.12)
        : Colors.transparent;
    final iconColor = widget.hasDetails
        ? (isDark ? Colors.white : primaryColor)
        : (isDark ? Colors.white70 : Colors.grey[700]!);

    return ScaleButton(
      onPressed: widget.onPressed,
      scale: 0.92,
      child: ScaleTransition(
        scale: _bounceAnimation,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: bgColor,
            shape: BoxShape.circle,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                Icons.receipt_long_outlined,
                size: 22,
                color: iconColor,
              ),
              Positioned(
                top: 9,
                right: 9,
                child: AnimatedScale(
                  scale: widget.hasDetails ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: primaryColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
