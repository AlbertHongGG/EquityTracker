import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/features/ai/presentation/controllers/ai_session_controller.dart';
import 'package:equity_tracker/features/ai/domain/models/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/presentation/controllers/ai_config_controller.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/logging/presentation/screens/api_log_viewer_screen.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/thinking_orb.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/action_prompt_cards.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/ai_markdown_text.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/attachment_result_cards.dart';
import 'package:equity_tracker/core/voice/controllers/voice_controller.dart';
import 'package:equity_tracker/core/notifications/providers/notification_providers.dart';
import 'dart:math' as math;

void showAiInputBottomSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => const AiInputBottomSheet(),
  );
}

class AiInputBottomSheet extends ConsumerStatefulWidget {
  const AiInputBottomSheet({super.key});

  @override
  ConsumerState<AiInputBottomSheet> createState() => _AiInputBottomSheetState();
}

class _AiInputBottomSheetState extends ConsumerState<AiInputBottomSheet> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ScrollController _textFieldScrollController = ScrollController();
  String _baseTypedText = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(voiceControllerProvider.notifier).initialize();
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutQuart,
        );
      }
    });
  }

  void _scrollTextFieldToRight() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_textFieldScrollController.hasClients) {
        _textFieldScrollController.animateTo(
          _textFieldScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _handleSubmit([String? overrideText]) {
    final text = (overrideText ?? _controller.text).trim();
    if (text.isEmpty) return;

    ref.read(aiSessionControllerProvider.notifier).sendMessage(text);

    _controller.clear();
    _baseTypedText = '';
    ref.read(voiceControllerProvider.notifier).clearText();
  }

  void _handleMicToggle(bool isCurrentlyListening) {
    if (!isCurrentlyListening) {
      _baseTypedText = _controller.text.trim();
    }
    ref.read(voiceControllerProvider.notifier).toggleListening();
  }

  @override
  Widget build(BuildContext context) {
    final sessionState = ref.watch(aiSessionControllerProvider);
    final aiConfig = ref.watch(aiConfigControllerProvider);
    final voiceState = ref.watch(voiceControllerProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    ref.listen<AISessionState>(
      aiSessionControllerProvider,
      (previous, next) => _scrollToBottom(),
    );

    ref.listen<VoiceState>(voiceControllerProvider, (previous, next) {
      if (next.recognizedText != previous?.recognizedText) {
        final newText = _baseTypedText.isEmpty
            ? next.recognizedText
            : (_baseTypedText +
                  (next.recognizedText.isNotEmpty
                      ? ' ${next.recognizedText}'
                      : ''));

        if (_controller.text != newText) {
          _controller.text = newText;
          _controller.selection = TextSelection.fromPosition(
            TextPosition(offset: _controller.text.length),
          );
          _scrollTextFieldToRight();
        }
      }
      if (next.hasError && !(previous?.hasError ?? false)) {
        ref
            .read(inAppNotificationServiceProvider)
            .showError('無法啟動語音辨識，請確認麥克風權限或系統是否支援。');
      }
    });

    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardHeight),
      child: Container(
        height: math.max(
          0.0,
          (MediaQuery.sizeOf(context).height * 0.85) - keyboardHeight,
        ),
        decoration: BoxDecoration(
          color: isDark ? AppColors.backgroundDark : AppColors.backgroundLight,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 40,
              offset: const Offset(0, -10),
            ),
          ],
        ),
        child: Column(
          children: [
            _buildHeader(isDark),
            if (!aiConfig.isAIAgentEnabled)
              Expanded(child: _buildDisabledState(context, isDark))
            else ...[
              Expanded(
                child: Container(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.2)
                      : Colors.white.withValues(alpha: 0.5),
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 20,
                    ),
                    itemCount:
                        sessionState.messages.length +
                        (sessionState.isProcessing ? 1 : 0) +
                        (sessionState.suspendedState != null ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index < sessionState.messages.length) {
                        return _buildChatBubble(
                          sessionState.messages[index],
                          isDark,
                        );
                      }

                      int offset = sessionState.messages.length;

                      if (sessionState.isProcessing) {
                        if (index == offset) {
                          return _buildThinkingBubble(sessionState, isDark);
                        }
                        offset++;
                      }

                      if (sessionState.suspendedState != null) {
                        if (index == offset) {
                          return ActionPromptCards(
                            suspendedState: sessionState.suspendedState!,
                            isDark: isDark,
                            onActionSelected: (action) => ref
                                .read(aiSessionControllerProvider.notifier)
                                .submitAction(action),
                            onCancel: () => ref
                                .read(aiSessionControllerProvider.notifier)
                                .cancelActiveWorkflow(),
                          );
                        }
                      }

                      return const SizedBox.shrink();
                    },
                  ),
                ),
              ),
              _buildInputArea(sessionState, voiceState, isDark),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDisabledState(BuildContext context, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.power_off_rounded,
                size: 64,
                color: Theme.of(context).primaryColor.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'AI Feature Disabled',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'AI 財務助手目前處於停用狀態，請至 AI 引擎設定中開啟。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white70 : Colors.black54,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : Colors.black12,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).primaryColor.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.auto_awesome,
                      color: Theme.of(context).primaryColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'AI 智慧財務助手',
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: Icon(
                  Icons.terminal_rounded,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
                tooltip: 'Developer Logs',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ApiLogViewerScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChatBubble(ChatMessage message, bool isDark) {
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
            child: Text(
              message.text,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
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
              message: message,
              isUser: isUser,
              isError: isError,
              isDark: isDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageContent(
    BuildContext context, {
    required ChatMessage message,
    required bool isUser,
    required bool isError,
    required bool isDark,
  }) {
    final payload = message.payload;

    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isUser
            ? Theme.of(context).primaryColor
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
            ? []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: !isUser && !isError
          ? AiMarkdownText(
              content: message.text,
              isDark: isDark,
            )
          : Text(
              message.text,
              style: TextStyle(
                fontSize: 15,
                color: isUser ? Colors.white : Colors.red,
              ),
            ),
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
        ),
      ],
    );
  }

  Widget _buildThinkingBubble(AISessionState sessionState, bool isDark) {
    if (!sessionState.isProcessing) return const SizedBox();

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: Theme.of(
              context,
            ).primaryColor.withValues(alpha: 0.1),
            child: Icon(
              Icons.smart_toy_outlined,
              size: 16,
              color: Theme.of(context).primaryColor,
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
                          color: Theme.of(context).primaryColor,
                        ),
                      ),
                    ],
                  ),
                  if (sessionState.thinkingSteps.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    ...sessionState.thinkingSteps.map(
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
                                  color: isDark
                                      ? Colors.white54
                                      : Colors.black54,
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

  Widget _buildInputArea(
    AISessionState sessionState,
    VoiceState voiceState,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!sessionState.isProcessing &&
                sessionState.suspendedState?.interactionSpec
                    is TextClarificationSpec)
              _buildClarificationStatusBar(
                sessionState.suspendedState!.interactionSpec
                    as TextClarificationSpec,
                isDark,
              ),
            Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.2)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isDark ? Colors.white12 : Colors.black12,
                  ),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        scrollController: _textFieldScrollController,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        decoration: InputDecoration(
                          hintText: voiceState.isListening
                              ? '聆聽中...'
                              : (sessionState.suspendedState != null
                                    ? '請輸入回答...'
                                    : '請輸入需求...'),
                          hintStyle: TextStyle(
                            color: voiceState.isListening
                                ? Theme.of(context).primaryColor
                                : (isDark ? Colors.white30 : Colors.black38),
                          ),
                          border: InputBorder.none,
                        ),
                        onSubmitted: (_) {
                          if (!sessionState.isProcessing) _handleSubmit();
                        },
                      ),
                    ),
                    if (voiceState.isListening)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8.0),
                        child: ThinkingOrb(isDark: isDark, size: 24),
                      ),
                    GestureDetector(
                      onLongPress: () {
                        if (!voiceState.isListening) {
                          _handleMicToggle(voiceState.isListening);
                        }
                      },
                      onLongPressUp: () {
                        ref
                            .read(voiceControllerProvider.notifier)
                            .stopListening();
                      },
                      onTap: () {
                        _handleMicToggle(voiceState.isListening);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: voiceState.isListening
                              ? Theme.of(
                                  context,
                                ).primaryColor.withValues(alpha: 0.1)
                              : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          voiceState.isListening ? Icons.mic : Icons.mic_none,
                          color: voiceState.isListening
                              ? Theme.of(context).primaryColor
                              : (isDark ? Colors.white54 : Colors.black54),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.send_rounded,
                        color: sessionState.isProcessing
                            ? (isDark ? Colors.white24 : Colors.black26)
                            : Theme.of(context).primaryColor,
                      ),
                      onPressed: sessionState.isProcessing
                          ? null
                          : () => _handleSubmit(),
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
            ),
          ],
        ),
          ],
        ),
      ),
    );
  }

  Widget _buildClarificationStatusBar(
    TextClarificationSpec spec,
    bool isDark,
  ) {
    final accent = Theme.of(context).primaryColor;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4, right: 4),
      child: Row(
        children: [
          Icon(Icons.reply_rounded, size: 15, color: accent),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              spec.hint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ),
          TextButton(
            onPressed: () => ref
                .read(aiSessionControllerProvider.notifier)
                .cancelActiveWorkflow(),
            style: TextButton.styleFrom(
              foregroundColor: isDark ? Colors.white54 : Colors.black45,
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('取消', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
