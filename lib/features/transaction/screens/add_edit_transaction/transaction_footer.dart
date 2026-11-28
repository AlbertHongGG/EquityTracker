import 'package:flutter/material.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/widgets/scale_button.dart';

class TransactionFooter extends StatelessWidget {
  final bool hasDetails;
  final VoidCallback onDetailsTap;
  final VoidCallback onSave;

  const TransactionFooter({
    super.key,
    required this.hasDetails,
    required this.onDetailsTap,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? AppColors.surfaceDark : Colors.white;
    final primaryColor = Theme.of(context).primaryColor;
    final detailBgColor = isDark ? AppColors.backgroundDark : Colors.grey[100]!;
    final detailIconColor =
        hasDetails ? primaryColor : (isDark ? Colors.white70 : Colors.grey[700]!);

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      decoration: BoxDecoration(
        color: surfaceColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: Row(
        children: [
          SizedBox(
            width: 50,
            height: 50,
            child: ScaleButton(
              onPressed: onDetailsTap,
              child: Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: detailBgColor,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: hasDetails
                        ? primaryColor.withValues(alpha: 0.45)
                        : Colors.transparent,
                    width: 1.5,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 22,
                      color: detailIconColor,
                    ),
                    if (hasDetails)
                      Positioned(
                        top: 9,
                        right: 9,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: primaryColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SizedBox(
              height: 50,
              child: ScaleButton(
                onPressed: onSave,
                child: Container(
                  height: 50,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: primaryColor,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'Save',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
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
