import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 極簡金額與幣別顯示元件（無背景、無邊框、無下拉箭頭）。
///
/// 幣別符號採 `baseline` 對齊數字底線，點擊幣別可切換幣別，點擊數字可開啟計算機。
class AmountCurrencyDisplay extends StatelessWidget {
  final String currencySymbol;
  final String amountText;
  final Color accentColor;
  final VoidCallback onAmountTap;
  final VoidCallback onCurrencyTap;
  final double amountFontSize;
  final double symbolFontSize;

  const AmountCurrencyDisplay({
    super.key,
    required this.currencySymbol,
    required this.amountText,
    required this.accentColor,
    required this.onAmountTap,
    required this.onCurrencyTap,
    this.amountFontSize = 64,
    this.symbolFontSize = 32,
  });

  @override
  Widget build(BuildContext context) {
    final displayAmount = amountText.isEmpty ? '0' : amountText;

    return IntrinsicWidth(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: accentColor.withValues(alpha: 0.3),
              width: 2,
            ),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onCurrencyTap();
                },
                child: Padding(
                  padding: const EdgeInsets.only(right: 6, top: 4, bottom: 4),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: Text(
                      currencySymbol,
                      key: ValueKey(currencySymbol),
                      style: TextStyle(
                        fontSize: symbolFontSize,
                        color: Colors.grey,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Outfit',
                      ),
                    ),
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onAmountTap,
                child: Text(
                  displayAmount,
                  style: TextStyle(
                    fontSize: amountFontSize,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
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
