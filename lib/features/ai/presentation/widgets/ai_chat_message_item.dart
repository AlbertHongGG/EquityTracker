import 'package:flutter/material.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/ai_markdown_text.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/attachment_result_cards.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/thinking_orb.dart';

/// 單則 AI 對話訊息氣泡元件
///
/// - 使用者與 AI（含 Markdown）文字氣泡皆以獨立 [SelectionArea] 包裹，
///   原生支援字元級長按選取與系統複製選單，不附加多餘複製按鈕。
/// - 下方結構化結果附件位於 [SelectionArea] 之外，避免干擾點擊跳轉編輯事件。
class AiChatMessageItem extends StatelessWidget {
  final ChatMessage message;
  final bool isDark;
  final ValueChanged<int>? onTransactionTap;

  const AiChatMessageItem({
    super.key,
    required this.message,
    required this.isDark,
    this.onTransactionTap,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.type == ChatMessageType.user;
    final isError = message.type == ChatMessageType.error;
    final isSystem = message.type == ChatMessageType.system;

    if (isSystem) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white10
                  : Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(20),
            ),
            child: SelectionArea(
              child: Text(
                message.text,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isUser) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: isError
                  ? Colors.red.withValues(alpha: 0.1)
                  : Theme.of(context).primaryColor.withValues(alpha: 0.1),
              child: Icon(
                isError ? Icons.error_outline : Icons.smart_toy_rounded,
                size: 16,
                color: isError ? Colors.red : Theme.of(context).primaryColor,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: _buildMessageContent(
              context,
              isUser: isUser,
              isError: isError,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageContent(
    BuildContext context, {
    required bool isUser,
    required bool isError,
  }) {
    final payload = message.payload;
    final theme = Theme.of(context);

    Widget textContent = !isUser && !isError
        ? AiMarkdownText(
            content: message.text,
            isDark: isDark,
          )
        : Text(
            message.text,
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              color: isUser ? Colors.white : Colors.red,
            ),
          );

    if (isUser) {
      textContent = Theme(
        data: theme.copyWith(
          textSelectionTheme: TextSelectionThemeData(
            selectionColor: Colors.white.withValues(alpha: 0.28),
            selectionHandleColor: Colors.white,
          ),
        ),
        child: SelectionArea(child: textContent),
      );
    } else {
      textContent = SelectionArea(child: textContent);
    }

    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isUser
            ? theme.primaryColor
            : (isError
                ? Colors.red.withValues(alpha: 0.1)
                : (isDark ? AppColors.surfaceDark : Colors.white)),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(20),
          topRight: const Radius.circular(20),
          bottomLeft: Radius.circular(isUser ? 20 : 4),
          bottomRight: Radius.circular(isUser ? 4 : 20),
        ),
        boxShadow: isUser || isError
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: textContent,
    );

    if (payload == null) return bubble;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        bubble,
        const SizedBox(height: 8),
        AttachmentResultCards(
          payload: payload,
          isDark: isDark,
          onTransactionTap: onTransactionTap,
        ),
      ],
    );
  }
}

/// AI 處理中思考進度氣泡
class AiThinkingBubble extends StatelessWidget {
  final List<String> thinkingSteps;
  final bool isDark;

  const AiThinkingBubble({
    super.key,
    required this.thinkingSteps,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: primary.withValues(alpha: 0.1),
            child: Icon(
              Icons.smart_toy_outlined,
              size: 16,
              color: primary,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isDark ? AppColors.surfaceDark : Colors.white,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                  bottomRight: Radius.circular(20),
                  bottomLeft: Radius.circular(4),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ThinkingOrb(isDark: isDark, size: 24.0),
                      const SizedBox(width: 12),
                      Text(
                        'AI 思考中...',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: primary,
                        ),
                      ),
                    ],
                  ),
                  if (thinkingSteps.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    ...thinkingSteps.map(
                      (step) => Padding(
                        padding: const EdgeInsets.only(bottom: 4.0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.check_circle_outline,
                              size: 12,
                              color: isDark ? Colors.white54 : Colors.black54,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                step,
                                style: TextStyle(
                                  fontSize: 12,
                                  color:
                                      isDark ? Colors.white54 : Colors.black54,
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
