import 'package:flutter/material.dart';

/// 統一設定區段內的表單輸入列（對齊 [SettingsTile] 圓形圖示泡泡與字型規範）。
class SettingsTextFieldTile extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String hint;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final bool obscureText;
  final bool isEnabled;

  const SettingsTextFieldTile({
    super.key,
    required this.icon,
    this.iconColor,
    required this.hint,
    required this.controller,
    this.onChanged,
    this.obscureText = false,
    this.isEnabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultIconColor = isDark ? Colors.white70 : const Color(0xFF64748B);
    final displayIconColor = iconColor ?? defaultIconColor;

    return Opacity(
      opacity: isEnabled ? 1.0 : 0.4,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: displayIconColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: displayIconColor),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: TextFormField(
                controller: controller,
                onChanged: onChanged,
                obscureText: obscureText,
                enabled: isEnabled,
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : const Color(0xFF1A1D2B),
                ),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 15,
                    color: isDark ? Colors.white30 : Colors.black38,
                  ),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
