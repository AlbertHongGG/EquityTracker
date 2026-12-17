import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/features/ai/di/ai_providers.dart';
import 'package:equity_tracker/features/ai/domain/exceptions/ai_connection_error.dart';
import 'package:equity_tracker/features/ai/domain/exceptions/ai_parsing_error.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';

export 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';

class AISessionState {
  final bool isProcessing;
  final WorkflowSuspendedState? suspendedState;
  final List<ChatMessage> messages;
  final List<String> thinkingSteps;

  AISessionState({
    this.isProcessing = false,
    this.suspendedState,
    this.messages = const [],
    this.thinkingSteps = const [],
  });

  AISessionState copyWith({
    bool? isProcessing,
    WorkflowSuspendedState? suspendedState,
    bool clearSuspendedState = false,
    List<ChatMessage>? messages,
    List<String>? thinkingSteps,
  }) {
    return AISessionState(
      isProcessing: isProcessing ?? this.isProcessing,
      suspendedState: clearSuspendedState ? null : (suspendedState ?? this.suspendedState),
      messages: messages ?? this.messages,
      thinkingSteps: thinkingSteps ?? this.thinkingSteps,
    );
  }
}

class AISessionController extends Notifier<AISessionState> {
  @override
  AISessionState build() {
    return AISessionState();
  }

  void _addMessage(String text, ChatMessageType type, {ChatAttachmentPayload? payload}) {
    final msg = ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      text: text,
      type: type,
      payload: payload,
    );
    state = state.copyWith(messages: [...state.messages, msg]);
  }

  void _addProgress(String msg) {
    state = state.copyWith(thinkingSteps: [...state.thinkingSteps, msg]);
  }

  /// 送出使用者自由輸入之對話文字（永遠產生使用者對話氣泡）
  Future<void> sendMessage(String input) async {
    final trimmed = input.trim();
    if (trimmed.isEmpty || state.isProcessing) return;

    await _dispatchToOrchestrator(trimmed, userEchoText: trimmed);
  }

  /// 送出互動卡片觸發之結構化動作（silent 命令不產生使用者氣泡，echo 選項顯示自然語言回顯）
  Future<void> submitAction(WorkflowActionSelection action) async {
    final payload = action.payload.trim();
    if (payload.isEmpty || state.isProcessing) return;

    final echo = action.displayEchoText?.trim();
    await _dispatchToOrchestrator(
      payload,
      userEchoText: (echo != null && echo.isNotEmpty) ? echo : null,
    );
  }

  Future<void> _dispatchToOrchestrator(
    String payload, {
    String? userEchoText,
  }) async {
    if (userEchoText != null) {
      _addMessage(userEchoText, ChatMessageType.user);
    }

    final currentSuspended = state.suspendedState;
    state = state.copyWith(
      isProcessing: true,
      thinkingSteps: [],
      clearSuspendedState: true,
    );

    try {
      final orchestrator = ref.read(aiOrchestratorProvider);
      final result = await orchestrator.handleInput(
        payload,
        suspendedState: currentSuspended,
        onProgress: _addProgress,
      );

      _handleResult(result);
    } catch (e) {
      _addMessage(_formatErrorMessage(e), ChatMessageType.error);
      // 保留先前的掛起狀態，避免暫態網路錯誤導致使用者多輪進度歸零
      state = state.copyWith(
        isProcessing: false,
        suspendedState: currentSuspended,
        clearSuspendedState: currentSuspended == null,
      );
    }
  }

  String _formatErrorMessage(Object error) {
    if (error is AIConnectionError) {
      return 'AI 服務連線異常，請稍後再試。';
    }
    if (error is AIParsingError) {
      return 'AI 回應格式異常，請重新傳送一次。';
    }
    return '處理時發生異常：$error';
  }

  /// 主動中止當前掛起的多輪工作流，釋放狀態以便切換其他功能
  void cancelActiveWorkflow() {
    if (state.isProcessing || state.suspendedState == null) return;
    _addMessage('已取消目前步驟，您可以開始新的需求。', ChatMessageType.system);
    state = state.copyWith(clearSuspendedState: true);
  }

  void _handleResult(WorkflowStepResult result) {
    switch (result) {
      case WorkflowRequiresInput(:final suspendedState, :final promptMessage):
        if (promptMessage != null && promptMessage.isNotEmpty) {
          _addMessage(promptMessage, ChatMessageType.ai);
        }
        state = state.copyWith(
          isProcessing: false,
          suspendedState: suspendedState,
        );
      case WorkflowCompleted(:final message, :final payload):
        _addMessage(message, ChatMessageType.ai, payload: payload);
        state = state.copyWith(
          isProcessing: false,
          clearSuspendedState: true,
        );
      case WorkflowFailed(:final errorMessage):
        _addMessage(errorMessage, ChatMessageType.error);
        state = state.copyWith(
          isProcessing: false,
          clearSuspendedState: true,
        );
    }
  }
}

final aiSessionControllerProvider =
    NotifierProvider<AISessionController, AISessionState>(
  AISessionController.new,
);
