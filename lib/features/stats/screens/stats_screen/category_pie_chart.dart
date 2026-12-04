import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/stats/domain/category_stat.dart';

class CategoryPieChart extends StatefulWidget {
  final List<CategoryStat> stats;
  final Money totalMoney;
  final TransactionType type;

  const CategoryPieChart({
    super.key,
    required this.stats,
    required this.totalMoney,
    required this.type,
  });

  @override
  State<CategoryPieChart> createState() => _CategoryPieChartState();
}

class _CategoryPieChartState extends State<CategoryPieChart>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _animation;
  int _touchedIndex = -1;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _animation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    );
    _animationController.forward();
  }

  @override
  void didUpdateWidget(CategoryPieChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.type != oldWidget.type ||
        widget.totalMoney.currencyCode != oldWidget.totalMoney.currencyCode) {
      _touchedIndex = -1;
      _animationController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void _handleTap(Offset localPosition, double size) {
    if (widget.stats.isEmpty || widget.totalMoney.minorUnits <= 0) return;

    final center = Offset(size / 2, size / 2);
    final dx = localPosition.dx - center.dx;
    final dy = localPosition.dy - center.dy;
    final distance = math.sqrt(dx * dx + dy * dy);

    if (distance < 65 || distance > 120) {
      setState(() => _touchedIndex = -1);
      return;
    }

    var touchAngle = math.atan2(dy, dx);
    touchAngle += math.pi / 2;
    if (touchAngle < 0) touchAngle += 2 * math.pi;

    final sortedData = List<CategoryStat>.from(widget.stats)
      ..sort((a, b) =>
          b.totalMoney.minorUnits.compareTo(a.totalMoney.minorUnits));

    var currentAngle = 0.0;
    for (var i = 0; i < sortedData.length; i++) {
      final stat = sortedData[i];
      final sweepAngle =
          (stat.totalMoney.minorUnits / widget.totalMoney.minorUnits) *
              2 *
              math.pi;

      if (touchAngle >= currentAngle &&
          touchAngle <= currentAngle + sweepAngle) {
        setState(() {
          _touchedIndex = (_touchedIndex == i) ? -1 : i;
        });
        return;
      }
      currentAngle += sweepAngle;
    }

    setState(() => _touchedIndex = -1);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final sortedData = List<CategoryStat>.from(widget.stats)
      ..sort((a, b) =>
          b.totalMoney.minorUnits.compareTo(a.totalMoney.minorUnits));

    Widget centerWidget;
    if (_touchedIndex == -1 || _touchedIndex >= sortedData.length) {
      centerWidget = Column(
        key: const ValueKey('total'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.type == TransactionType.expense ? 'Expense' : 'Income',
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white54 : Colors.black54,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            CurrencyFormatter.format(widget.totalMoney),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ],
      );
    } else {
      final touchedStat = sortedData[_touchedIndex];
      final percentage = touchedStat.percentage * 100;

      centerWidget = Column(
        key: ValueKey('touched_$_touchedIndex'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: touchedStat.category.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  touchedStat.category.name,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white54 : Colors.black54,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            CurrencyFormatter.format(touchedStat.totalMoney),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${percentage.toStringAsFixed(1)}%',
            style: TextStyle(
              fontSize: 13,
              color: touchedStat.category.color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = math.min(constraints.maxWidth, 240.0);

        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              GestureDetector(
                onTapUp: (details) => _handleTap(details.localPosition, size),
                behavior: HitTestBehavior.opaque,
                child: AnimatedBuilder(
                  animation: _animation,
                  builder: (context, child) {
                    return CustomPaint(
                      size: Size(size, size),
                      painter: DonutChartPainter(
                        stats: sortedData,
                        totalMinorUnits: widget.totalMoney.minorUnits,
                        touchedIndex: _touchedIndex,
                        animationValue: _animation.value,
                        isDark: isDark,
                      ),
                    );
                  },
                ),
              ),
              IgnorePointer(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeIn,
                  switchOutCurve: Curves.easeOut,
                  child: centerWidget,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class DonutChartPainter extends CustomPainter {
  final List<CategoryStat> stats;
  final int totalMinorUnits;
  final int touchedIndex;
  final double animationValue;
  final bool isDark;

  DonutChartPainter({
    required this.stats,
    required this.totalMinorUnits,
    required this.touchedIndex,
    required this.animationValue,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    const innerRadius = 65.0;
    const baseStrokeWidth = 45.0;

    final drawRadius = innerRadius + (baseStrokeWidth / 2);
    final rect = Rect.fromCircle(center: center, radius: drawRadius);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;

    if (stats.isEmpty || totalMinorUnits == 0) {
      paint.color = isDark
          ? Colors.grey.withValues(alpha: 0.1)
          : Colors.grey.withValues(alpha: 0.2);
      paint.strokeWidth = baseStrokeWidth;
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * animationValue,
        false,
        paint,
      );
      return;
    }

    final double gapAngle = stats.length > 1 ? 0.03 : 0.0;
    var startAngle = -math.pi / 2;
    var remainingSweepToDraw = 2 * math.pi * animationValue;

    for (var i = 0; i < stats.length; i++) {
      if (remainingSweepToDraw <= 0) break;

      final stat = stats[i];
      final isTouched = i == touchedIndex;
      final categorySweep =
          (stat.totalMoney.minorUnits / totalMinorUnits) * 2 * math.pi;

      var arcSweep = categorySweep - gapAngle;
      if (arcSweep < 0) arcSweep = categorySweep;

      final sweepToDraw = math.min(arcSweep, remainingSweepToDraw);
      paint.color = stat.category.color;

      if (isTouched) {
        paint.strokeWidth = baseStrokeWidth + 10.0;
        final touchedDrawRadius = innerRadius + (paint.strokeWidth / 2);
        final touchedRect =
            Rect.fromCircle(center: center, radius: touchedDrawRadius);
        canvas.drawArc(touchedRect, startAngle, sweepToDraw, false, paint);
      } else {
        paint.strokeWidth = baseStrokeWidth;
        canvas.drawArc(rect, startAngle, sweepToDraw, false, paint);
      }

      startAngle += categorySweep;
      remainingSweepToDraw -= categorySweep;
    }
  }

  @override
  bool shouldRepaint(covariant DonutChartPainter oldDelegate) {
    return oldDelegate.animationValue != animationValue ||
        oldDelegate.touchedIndex != touchedIndex ||
        oldDelegate.isDark != isDark ||
        oldDelegate.totalMinorUnits != totalMinorUnits ||
        oldDelegate.stats != stats;
  }
}
