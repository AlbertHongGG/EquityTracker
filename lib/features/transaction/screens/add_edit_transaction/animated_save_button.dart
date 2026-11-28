import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/widgets/scale_button.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/save_button_status.dart';

/// 動態儲存純 Icon 膠囊按鈕 (AnimatedSaveButton)
/// 採用風格 I（沉穩深藍灰微漸層），並由 [SaveButtonStatus] 宣告式驅動：
/// - idle：俐落打勾圖示
/// - saving：白色細旋轉指示器（禁用連點）
/// - success：透過 [CheckmarkPathPainter] 一筆繪製打勾動畫
/// - error：水平阻尼搖晃回饋
class AnimatedSaveButton extends StatefulWidget {
  final SaveButtonStatus status;
  final VoidCallback onPressed;

  const AnimatedSaveButton({
    super.key,
    required this.status,
    required this.onPressed,
  });

  @override
  State<AnimatedSaveButton> createState() => _AnimatedSaveButtonState();
}

class _AnimatedSaveButtonState extends State<AnimatedSaveButton>
    with TickerProviderStateMixin {
  late final AnimationController _checkController;
  late final Animation<double> _checkProgress;
  late final Animation<double> _successScale;

  late final AnimationController _shakeController;

  @override
  void initState() {
    super.initState();
    _checkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _checkProgress = CurvedAnimation(
      parent: _checkController,
      curve: Curves.easeOutCubic,
    );
    _successScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.04)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 50,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.04, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 50,
      ),
    ]).animate(_checkController);

    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    if (widget.status == SaveButtonStatus.success) {
      _checkController.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedSaveButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.status == oldWidget.status) return;

    switch (widget.status) {
      case SaveButtonStatus.success:
        HapticFeedback.mediumImpact();
        _checkController.forward(from: 0.0);
      case SaveButtonStatus.error:
        HapticFeedback.heavyImpact();
        _shakeController.forward(from: 0.0);
      case SaveButtonStatus.idle:
        _checkController.reset();
      case SaveButtonStatus.saving:
        break;
    }
  }

  @override
  void dispose() {
    _checkController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLocked = widget.status == SaveButtonStatus.saving ||
        widget.status == SaveButtonStatus.success;

    return AnimatedBuilder(
      animation: Listenable.merge([_shakeController, _checkController]),
      builder: (context, child) {
        final shakeProgress = _shakeController.value;
        final dx = shakeProgress == 0
            ? 0.0
            : math.sin(shakeProgress * math.pi * 4) * (1 - shakeProgress) * 6.0;

        return Transform.translate(
          offset: Offset(dx, 0),
          child: Transform.scale(
            scale: widget.status == SaveButtonStatus.success
                ? _successScale.value
                : 1.0,
            child: child,
          ),
        );
      },
      child: ScaleButton(
        onPressed: isLocked ? null : widget.onPressed,
        scale: 0.94,
        child: Container(
          height: 48,
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.25),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            child: _buildCenterContent(),
          ),
        ),
      ),
    );
  }

  Widget _buildCenterContent() {
    switch (widget.status) {
      case SaveButtonStatus.saving:
        return const SizedBox(
          key: ValueKey('saving'),
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
          ),
        );
      case SaveButtonStatus.success:
        return AnimatedBuilder(
          key: const ValueKey('success'),
          animation: _checkProgress,
          builder: (context, _) {
            return CustomPaint(
              size: const Size(24, 24),
              painter: CheckmarkPathPainter(progress: _checkProgress.value),
            );
          },
        );
      case SaveButtonStatus.idle:
      case SaveButtonStatus.error:
        return const Icon(
          Icons.check_rounded,
          key: ValueKey('idle'),
          color: Colors.white,
          size: 24,
        );
    }
  }
}

/// 使用 [PathMetric] 在 0.0 ~ 1.0 進度間流暢繪製向量打勾圖示
class CheckmarkPathPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double strokeWidth;

  CheckmarkPathPainter({
    required this.progress,
    this.color = Colors.white,
    this.strokeWidth = 2.8,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;

    final path = Path()
      ..moveTo(size.width * 0.18, size.height * 0.52)
      ..lineTo(size.width * 0.42, size.height * 0.76)
      ..lineTo(size.width * 0.84, size.height * 0.26);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final metric in path.computeMetrics()) {
      final extractLength = metric.length * progress.clamp(0.0, 1.0);
      canvas.drawPath(metric.extractPath(0, extractLength), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CheckmarkPathPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
