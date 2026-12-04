import 'package:flutter/material.dart';
import 'package:function_tree/function_tree.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';

class CalculatorPad extends StatelessWidget {
  final String value;
  final int minorUnitDigits;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;

  const CalculatorPad({
    super.key,
    required this.value,
    this.minorUnitDigits = 0,
    required this.onChanged,
    required this.onSubmit,
  });

  bool get _allowsDecimal => minorUnitDigits > 0;

  bool get _canCalculate {
    final operators = RegExp(r'[+\-*/]');
    return value.contains(operators) &&
        !value.endsWith('+') &&
        !value.endsWith('-') &&
        !value.endsWith('*') &&
        !value.endsWith('/');
  }

  void _handleTap(String text) {
    if (text == 'AC') {
      onChanged('');
    } else if (text.trim() == '⌫') {
      if (value.isNotEmpty) {
        onChanged(value.substring(0, value.length - 1));
      }
    } else if (text == 'OK') {
      onSubmit();
    } else if (text == '=') {
      _calculate();
    } else if (['+', '-', 'x', '÷'].contains(text)) {
      if (value.isEmpty) return;
      if (_isOperator(value.characters.last)) {
        onChanged(
          '${value.substring(0, value.length - 1)}${_convertDisplayToMath(text)}',
        );
        return;
      }
      onChanged(value + _convertDisplayToMath(text));
    } else if (text == '.') {
      if (!_allowsDecimal) return;
      if (_lastNumberSegmentHasDot(value)) return;
      if (value.isEmpty || _isOperator(value.characters.last)) {
        onChanged('${value}0.');
      } else {
        onChanged('$value.');
      }
    } else {
      // 限制小數點後位數不超過幣別定義（minorUnitDigits）
      final lastSegment = _lastNumberSegment(value);
      if (lastSegment.contains('.')) {
        final fracLen = lastSegment.split('.').last.length;
        if (fracLen + text.length > minorUnitDigits) {
          final allowed = minorUnitDigits - fracLen;
          if (allowed <= 0) return;
          onChanged(value + text.substring(0, allowed));
          return;
        }
      }
      onChanged(value + text);
    }
  }

  bool _isOperator(String char) {
    return ['+', '-', '*', '/'].contains(char);
  }

  String _convertDisplayToMath(String text) {
    switch (text) {
      case 'x':
        return '*';
      case '÷':
        return '/';
      default:
        return text;
    }
  }

  String _lastNumberSegment(String val) {
    final parts = val.split(RegExp(r'[+\-*/]'));
    return parts.isEmpty ? '' : parts.last;
  }

  bool _lastNumberSegmentHasDot(String val) {
    return _lastNumberSegment(val).contains('.');
  }

  void _calculate() {
    try {
      final result = value.interpret().toDouble();
      if (!result.isFinite) return;
      if (minorUnitDigits == 0) {
        onChanged(result.round().toString());
      } else {
        var resultStr = result.toStringAsFixed(minorUnitDigits);
        resultStr = resultStr
            .replaceFirst(RegExp(r'0+$'), '')
            .replaceFirst(RegExp(r'\.$'), '');
        onChanged(resultStr);
      }
    } catch (e) {
      debugPrint('Calc error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rowHeight = MediaQuery.sizeOf(context).height < 700 ? 55.0 : 65.0;

    final backgroundColor =
        isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final primaryColor = Theme.of(context).primaryColor;
    final numberTextColor =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    const operatorBlue = Color(0xFF2AB5F6);
    final operatorTextColor = operatorBlue;
    final operatorBgColor = operatorBlue.withValues(alpha: 0.1);

    final buttonBgColor = isDark ? const Color(0xFF2C2F3E) : Colors.white;
    final dangerBgColor = AppColors.expense.withValues(alpha: 0.1);

    return Container(
      color: backgroundColor,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20, top: 8),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[700] : Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: Column(
                  children: [
                    _buildRow(
                      ['7', '8', '9', '÷'],
                      rowHeight,
                      numberTextColor,
                      operatorTextColor,
                      buttonBgColor,
                      operatorBgColor,
                    ),
                    const SizedBox(height: 8),
                    _buildRow(
                      ['4', '5', '6', 'x'],
                      rowHeight,
                      numberTextColor,
                      operatorTextColor,
                      buttonBgColor,
                      operatorBgColor,
                    ),
                    const SizedBox(height: 8),
                    _buildRow(
                      ['1', '2', '3', '+'],
                      rowHeight,
                      numberTextColor,
                      operatorTextColor,
                      buttonBgColor,
                      operatorBgColor,
                    ),
                    const SizedBox(height: 8),
                    _buildRow(
                      ['00', '0', '.', '-'],
                      rowHeight,
                      numberTextColor,
                      operatorTextColor,
                      buttonBgColor,
                      operatorBgColor,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 1,
                child: Column(
                  children: [
                    _buildButton(
                      'AC',
                      height: rowHeight,
                      color: dangerBgColor,
                      textColor: AppColors.expense,
                      isBold: true,
                      enableShadow: true,
                    ),
                    const SizedBox(height: 8),
                    _buildButton(
                      '⌫ ',
                      height: rowHeight,
                      color: dangerBgColor,
                      textColor: AppColors.expense,
                      isBold: true,
                      enableShadow: true,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: (rowHeight * 2) + 8,
                      child: _buildButton(
                        _canCalculate ? '=' : 'OK',
                        height: (rowHeight * 2) + 8,
                        color: primaryColor.withValues(alpha: 0.15),
                        textColor: primaryColor,
                        isBold: true,
                        enableShadow: false,
                        onTapOverride: () {
                          if (_canCalculate) {
                            _handleTap('=');
                          } else {
                            _handleTap('OK');
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRow(
    List<String> items,
    double height,
    Color numberColor,
    Color operatorColor,
    Color buttonBgColor,
    Color operatorBgColor,
  ) {
    return Row(
      children: items.map((text) {
        final isOperator = ['÷', 'x', '+', '-'].contains(text);
        final isDisabledDot = text == '.' && !_allowsDecimal;
        final btnColor = isOperator ? operatorBgColor : buttonBgColor;

        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Opacity(
              opacity: isDisabledDot ? 0.3 : 1.0,
              child: _buildButton(
                text,
                height: height,
                color: btnColor,
                textColor: isOperator ? operatorColor : numberColor,
                isOperator: isOperator,
                enableShadow: !isDisabledDot,
                enabled: !isDisabledDot,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildButton(
    String text, {
    required double height,
    Color? color,
    Color? textColor,
    bool isBold = false,
    bool isOperator = false,
    bool enableShadow = false,
    bool enabled = true,
    VoidCallback? onTapOverride,
  }) {
    final isPill = text == 'OK' || text == '=';
    final shape = isPill ? BoxShape.rectangle : BoxShape.circle;
    final borderRadius = isPill ? BorderRadius.circular(30) : null;

    final Widget button = Container(
      height: height,
      width: isPill ? null : height,
      decoration: BoxDecoration(
        color: color,
        shape: shape,
        borderRadius: borderRadius,
        boxShadow: enableShadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? (onTapOverride ?? () => _handleTap(text)) : null,
          customBorder: isPill
              ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))
              : const CircleBorder(),
          child: Center(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 24,
                fontWeight: isBold || Utils.isOperator(text)
                    ? FontWeight.bold
                    : FontWeight.w500,
                color: textColor,
              ),
            ),
          ),
        ),
      ),
    );

    if (!isPill) {
      return Center(child: button);
    }
    return button;
  }
}

class Utils {
  static bool isOperator(String text) {
    return ['÷', 'x', '+', '-', '=', 'AC', '⌫', 'OK'].contains(text);
  }
}
