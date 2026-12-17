import 'package:flutter/material.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/thinking_orb.dart';

/// 雙層沉浸式 AI 底部輸入座（對齊 GeminiFlowApp `PlaygroundInputDock` 結構）
///
/// - 上層：無框多行輸入區（自動長高至 5 行，不與按鈕擠壓）
/// - 下層工具列：左側書籤按鈕；右側語音輸入與圓形送出按鈕（不設模型切換 Pill）
class AiInputDock extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool isProcessing;
  final bool isListening;
  final bool isWaitingClarification;
  final bool isDark;
  final VoidCallback onSend;
  final VoidCallback onOpenBookmarks;
  final VoidCallback onMicTap;
  final VoidCallback onMicLongPressStart;
  final VoidCallback onMicLongPressEnd;

  const AiInputDock({
    super.key,
    required this.controller,
    this.focusNode,
    required this.isProcessing,
    required this.isListening,
    required this.isWaitingClarification,
    required this.isDark,
    required this.onSend,
    required this.onOpenBookmarks,
    required this.onMicTap,
    required this.onMicLongPressStart,
    required this.onMicLongPressEnd,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final surfaceColor = isDark ? AppColors.surfaceDark : Colors.white;
    final iconNeutralColor =
        isDark ? AppColors.textSecondaryDark : const Color(0xFF475569);

    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.07),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 上層：無框多行文字輸入區
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 38),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    minLines: 1,
                    maxLines: 5,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.4,
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.textPrimaryLight,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 6),
                      border: InputBorder.none,
                      hintText: isListening
                          ? '聆聽中...'
                          : (isWaitingClarification
                              ? '請輸入補充說明...'
                              : '問問 AI 財務助手...'),
                      hintStyle: TextStyle(
                        fontSize: 15,
                        color: isListening
                            ? primary
                            : (isDark
                                ? AppColors.textSecondaryDark
                                    .withValues(alpha: 0.7)
                                : AppColors.textSecondaryLight),
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // 下層：精簡工具列（左：書籤；右：語音 + 送出）
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _DockIconButton(
                    icon: Icons.bookmarks_outlined,
                    tooltip: '常用書籤',
                    iconColor: iconNeutralColor,
                    onPressed: onOpenBookmarks,
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isListening) ...[
                        ThinkingOrb(isDark: isDark, size: 22),
                        const SizedBox(width: 8),
                      ],
                      GestureDetector(
                        onLongPress: onMicLongPressStart,
                        onLongPressUp: onMicLongPressEnd,
                        onTap: onMicTap,
                        child: Tooltip(
                          message: isListening ? '停止語音輸入' : '語音輸入',
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: isListening
                                  ? primary.withValues(alpha: 0.14)
                                  : Colors.transparent,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isListening ? Icons.mic : Icons.mic_none_rounded,
                              size: 22,
                              color: isListening ? primary : iconNeutralColor,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: controller,
                        builder: (context, value, _) {
                          final canSend =
                              !isProcessing && value.text.trim().isNotEmpty;
                          final bgColor = canSend
                              ? (isDark
                                  ? primary
                                  : const Color(0xFFEFF4FA))
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : const Color(0xFFF1F5F9));
                          final fgColor = canSend
                              ? (isDark ? Colors.white : primary)
                              : (isDark
                                  ? Colors.white24
                                  : const Color(0xFF94A3B8));

                          return SizedBox(
                            width: 40,
                            height: 40,
                            child: Material(
                              color: bgColor,
                              shape: const CircleBorder(),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: canSend ? onSend : null,
                                customBorder: const CircleBorder(),
                                child: Center(
                                  child: Icon(
                                    Icons.send_rounded,
                                    size: 20,
                                    color: fgColor,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color iconColor;
  final VoidCallback onPressed;

  const _DockIconButton({
    required this.icon,
    required this.tooltip,
    required this.iconColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: Center(
              child: Icon(icon, size: 22, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}
