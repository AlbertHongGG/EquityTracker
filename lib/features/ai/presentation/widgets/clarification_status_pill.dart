import 'package:flutter/material.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';

/// 等待使用者補充回覆時的輕量浮動膠囊元件
///
/// 擺放於對話區底部、白色 Footer 外側，避免撐高 Footer 並遠離右側語音／送出按鈕，
/// 以圓形關閉圖示鍵提供優雅的一鍵退出多輪流程互動。
class ClarificationStatusPill extends StatelessWidget {
  final String label;
  final bool isDark;
  final VoidCallback onCancel;

  const ClarificationStatusPill({
    super.key,
    required this.label,
    required this.isDark,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;
    final bgColor = isDark ? AppColors.surfaceDark : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.08);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.1);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Center(
        child: Container(
          height: 32,
          padding: const EdgeInsets.only(left: 12, right: 4),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.reply_rounded, size: 14, color: accent),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
              const SizedBox(width: 8),
              Container(width: 1, height: 14, color: dividerColor),
              const SizedBox(width: 2),
              Tooltip(
                message: '取消目前補充流程',
                child: InkWell(
                  onTap: onCancel,
                  borderRadius: BorderRadius.circular(999),
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: Icon(
                      Icons.close_rounded,
                      size: 15,
                      color: isDark ? Colors.white54 : Colors.black45,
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
