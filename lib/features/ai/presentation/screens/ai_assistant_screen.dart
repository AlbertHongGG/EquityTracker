import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/logging/presentation/screens/api_log_viewer_screen.dart';
import 'package:equity_tracker/core/notifications/providers/notification_providers.dart';
import 'package:equity_tracker/core/router/app_router.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/voice/controllers/voice_controller.dart';
import 'package:equity_tracker/core/widgets/immersive_scaffold.dart';
import 'package:equity_tracker/core/widgets/sheet/swipe_to_confirm_drawer.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/presentation/controllers/ai_config_controller.dart';
import 'package:equity_tracker/features/ai/presentation/controllers/ai_session_controller.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/action_prompt_cards.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/ai_chat_message_item.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/ai_input_dock.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/clarification_status_pill.dart';
import 'package:equity_tracker/features/ai/presentation/widgets/prompt_bookmark_sheet.dart';

/// 獨立全螢幕 AI 智慧財務助手頁面（對齊 GeminiFlowApp `PlaygroundScreen` 風格）
class AiAssistantScreen extends ConsumerStatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  late final VoiceController _voiceController;
  String _baseTypedText = '';

  @override
  void initState() {
    super.initState();
    _voiceController = ref.read(voiceControllerProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _voiceController.initialize();
      _scrollToBottom(animate: false);
    });
  }

  @override
  void dispose() {
    _voiceController.discardSession();
    _inputController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (animate) {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutQuart,
        );
      } else {
        _scrollController.jumpTo(target);
      }
    });
  }

  void _handleSubmit([String? overrideText]) {
    final text = (overrideText ?? _inputController.text).trim();
    if (text.isEmpty) return;

    ref.read(aiSessionControllerProvider.notifier).sendMessage(text);
    _inputController.clear();
    _baseTypedText = '';
    _voiceController.discardSession();
  }

  void _handleMicToggle(bool isCurrentlyListening) {
    if (!isCurrentlyListening) {
      _baseTypedText = _inputController.text.trim();
    }
    _voiceController.toggleListening();
  }

  void _applyBookmark(String content) {
    _voiceController.discardSession();
    _inputController.text = content;
    _inputController.selection = TextSelection.fromPosition(
      TextPosition(offset: content.length),
    );
    _baseTypedText = content;
    _inputFocusNode.requestFocus();
  }

  void _openBookmarks() {
    showPromptBookmarkSheet(
      context: context,
      currentDraftText: _inputController.text,
      onSelectBookmark: _applyBookmark,
    );
  }

  void _confirmClearHistory() {
    SwipeToConfirmDrawer.show(
      context: context,
      title: 'CLEAR CHAT HISTORY',
      sliderTitle: 'SLIDE TO CLEAR',
      confirmedTitle: 'RELEASE TO CLEAR',
      onConfirm: () {
        _voiceController.discardSession();
        ref.read(aiSessionControllerProvider.notifier).clearHistory();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessionState = ref.watch(aiSessionControllerProvider);
    final aiConfig = ref.watch(aiConfigControllerProvider);
    final voiceState = ref.watch(voiceControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    ref.listen<AISessionState>(aiSessionControllerProvider, (previous, next) {
      final prevLen = previous?.messages.length ?? 0;
      final nextLen = next.messages.length;
      final prevSteps = previous?.thinkingSteps.length ?? 0;
      final nextSteps = next.thinkingSteps.length;
      if (nextLen != prevLen ||
          nextSteps != prevSteps ||
          next.isProcessing != previous?.isProcessing ||
          next.suspendedState != previous?.suspendedState) {
        _scrollToBottom(animate: prevLen > 0);
      }
    });

    ref.listen<VoiceState>(voiceControllerProvider, (previous, next) {
      if (next.recognizedText.isNotEmpty &&
          next.recognizedText != previous?.recognizedText) {
        final newText = _baseTypedText.isEmpty
            ? next.recognizedText
            : '$_baseTypedText ${next.recognizedText}';
        if (_inputController.text != newText) {
          _inputController.text = newText;
          _inputController.selection = TextSelection.fromPosition(
            TextPosition(offset: _inputController.text.length),
          );
        }
      }
      if (next.hasError && !(previous?.hasError ?? false)) {
        ref
            .read(inAppNotificationServiceProvider)
            .showError('無法啟動語音辨識，請確認麥克風權限或系統是否支援。');
      }
    });

    final showClarificationPill = !sessionState.isProcessing &&
        sessionState.suspendedState?.interactionSpec is TextClarificationSpec;
    final hasConversation = sessionState.messages.isNotEmpty ||
        sessionState.isProcessing ||
        sessionState.suspendedState != null;

    return ImmersiveScaffold(
      body: Column(
        children: [
          _buildHeader(context, sessionState: sessionState, isDark: isDark),
          if (!aiConfig.isAIAgentEnabled)
            Expanded(child: _buildDisabledState(context, isDark))
          else ...[
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => FocusScope.of(context).unfocus(),
                child: hasConversation
                    ? _buildConversationList(sessionState, isDark)
                    : _buildEmptyState(context, isDark),
              ),
            ),
            if (showClarificationPill)
              ClarificationStatusPill(
                label: (sessionState.suspendedState!.interactionSpec
                        as TextClarificationSpec)
                    .hint,
                isDark: isDark,
                onCancel: () => ref
                    .read(aiSessionControllerProvider.notifier)
                    .cancelActiveWorkflow(),
              ),
            AiInputDock(
              controller: _inputController,
              focusNode: _inputFocusNode,
              isProcessing: sessionState.isProcessing,
              isListening: voiceState.isListening,
              isWaitingClarification: sessionState.suspendedState != null,
              isDark: isDark,
              onSend: _handleSubmit,
              onOpenBookmarks: _openBookmarks,
              onMicTap: () => _handleMicToggle(voiceState.isListening),
              onMicLongPressStart: () {
                if (!voiceState.isListening) {
                  _handleMicToggle(voiceState.isListening);
                }
              },
              onMicLongPressEnd: () {
                ref.read(voiceControllerProvider.notifier).stopListening();
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context, {
    required AISessionState sessionState,
    required bool isDark,
  }) {
    final titleColor =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final subtitleColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final buttonBg = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFF1F5F9);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'AI 財務助手',
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: titleColor,
                  letterSpacing: -0.5,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'SMART LEDGER ASSISTANT',
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: subtitleColor,
                  letterSpacing: 1.5,
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (sessionState.messages.isNotEmpty &&
                  !sessionState.isProcessing) ...[
                _HeaderCircleButton(
                  icon: Icons.delete_outline_rounded,
                  tooltip: '清空對話紀錄',
                  backgroundColor: buttonBg,
                  iconColor: subtitleColor,
                  onPressed: _confirmClearHistory,
                ),
                const SizedBox(width: 8),
              ],
              _HeaderCircleButton(
                icon: Icons.terminal_rounded,
                tooltip: 'Developer Logs',
                backgroundColor: buttonBg,
                iconColor: subtitleColor,
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ApiLogViewerScreen(),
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

  Widget _buildEmptyState(BuildContext context, bool isDark) {
    final titleColor =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final subtitleColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final iconBg = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFF0F172A).withValues(alpha: 0.06);
    final iconColor = isDark ? Colors.white : const Color(0xFF0F172A);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: iconBg,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.auto_awesome,
                size: 26,
                color: iconColor,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '有什麼我可以幫您？',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: titleColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '記帳、查帳、修正或批次整理都能直接說',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: subtitleColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConversationList(AISessionState sessionState, bool isDark) {
    final itemCount = sessionState.messages.length +
        (sessionState.isProcessing ? 1 : 0) +
        (sessionState.suspendedState != null ? 1 : 0);

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index < sessionState.messages.length) {
          return AiChatMessageItem(
            message: sessionState.messages[index],
            isDark: isDark,
            onTransactionTap: (txId) {
              // 獨立頁面無需先關閉 AI 視窗，編輯完成按返回可無縫回到原對話
              openTransactionEditorById(
                context,
                ref,
                txId,
                popCurrentFirst: false,
              );
            },
          );
        }

        var offset = sessionState.messages.length;
        if (sessionState.isProcessing) {
          if (index == offset) {
            return AiThinkingBubble(
              thinkingSteps: sessionState.thinkingSteps,
              isDark: isDark,
            );
          }
          offset++;
        }

        if (sessionState.suspendedState != null && index == offset) {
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

        return const SizedBox.shrink();
      },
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
                size: 56,
                color: Theme.of(context).primaryColor.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'AI Feature Disabled',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 10),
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
}

class _HeaderCircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color backgroundColor;
  final Color iconColor;
  final VoidCallback onPressed;

  const _HeaderCircleButton({
    required this.icon,
    required this.tooltip,
    required this.backgroundColor,
    required this.iconColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 38,
        height: 38,
        child: Material(
          color: backgroundColor,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: Center(
              child: Icon(icon, size: 20, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}
