import 'package:flutter/material.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/animated_save_button.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/detail_icon_button.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/save_button_status.dart';

/// 懸浮膠囊島底部操作列 (TransactionFooter)
/// 僅負責膠囊底座外觀與左右排列，內部包含無邊框 [DetailIconButton] 與 [AnimatedSaveButton]。
class TransactionFooter extends StatelessWidget {
  final bool hasDetails;
  final int detailsVersion;
  final SaveButtonStatus saveStatus;
  final VoidCallback onDetailsTap;
  final VoidCallback onSave;

  const TransactionFooter({
    super.key,
    required this.hasDetails,
    this.detailsVersion = 0,
    this.saveStatus = SaveButtonStatus.idle,
    required this.onDetailsTap,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final islandColor = isDark ? AppColors.surfaceDark : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.05);

    return Container(
      height: 60,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: islandColor,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          DetailIconButton(
            hasDetails: hasDetails,
            detailsVersion: detailsVersion,
            onPressed: onDetailsTap,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AnimatedSaveButton(
              status: saveStatus,
              onPressed: onSave,
            ),
          ),
        ],
      ),
    );
  }
}
