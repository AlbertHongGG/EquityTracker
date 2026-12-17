import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:equity_tracker/core/providers/shared_prefs_provider.dart';
import 'package:equity_tracker/core/voice/controllers/voice_controller.dart';
import 'package:equity_tracker/core/voice/services/voice_recognition_service.dart';
import 'package:equity_tracker/core/widgets/sheet/swipe_to_confirm_drawer.dart';
import 'package:equity_tracker/features/ai/di/ai_providers.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ai_chat_history_repository.dart';
import 'package:equity_tracker/features/ai/presentation/controllers/ai_config_controller.dart';
import 'package:equity_tracker/features/ai/presentation/controllers/ai_session_controller.dart';
import 'package:equity_tracker/features/ai/presentation/screens/ai_assistant_screen.dart';

class _InMemoryChatHistoryRepo implements IAiChatHistoryRepository {
  List<ChatMessage> stored;

  _InMemoryChatHistoryRepo([List<ChatMessage>? initial])
      : stored = List<ChatMessage>.from(initial ?? const []);

  @override
  Future<List<ChatMessage>> loadMessages() async =>
      List<ChatMessage>.unmodifiable(stored);

  @override
  Future<void> saveMessages(List<ChatMessage> messages) async {
    stored = List<ChatMessage>.from(messages);
  }

  @override
  Future<void> clearMessages() async {
    stored = [];
  }
}

class _NoOpVoiceService implements IVoiceRecognitionService {
  @override
  bool get isInitialized => true;

  @override
  bool get isListening => false;

  @override
  Future<bool> initialize({required void Function(String status) onStatus}) async =>
      true;

  @override
  Future<void> startListening({
    required void Function(String recognizedWords, bool isFinal) onResult,
  }) async {}

  @override
  Future<void> stopListening() async {}

  @override
  Future<void> cancelListening() async {}
}

class _EnabledAiConfigController extends AIConfigController {
  @override
  AIConfigState build() => AIConfigState(isAIAgentEnabled: true);
}

void main() {
  testWidgets('獨立 AI 頁面空狀態渲染、不含模型切換 Pill，且書籤抽屜支援直存與帶入輸入框', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final historyRepo = _InMemoryChatHistoryRepo();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          aiChatHistoryRepositoryProvider.overrideWithValue(historyRepo),
          voiceRecognitionServiceProvider.overrideWithValue(_NoOpVoiceService()),
          aiConfigControllerProvider.overrideWith(_EnabledAiConfigController.new),
        ],
        child: const MaterialApp(home: AiAssistantScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AI 財務助手'), findsOneWidget);
    expect(find.text('有什麼我可以幫您？'), findsOneWidget);
    expect(find.textContaining('Flash'), findsNothing); // 確認無模型切換 Pill
    expect(find.byIcon(Icons.delete_outline_rounded), findsNothing); // 無訊息不顯示清空鈕

    // 先在輸入框打字，再點底部左側書籤鈕並按 ＋ 一鍵直存
    await tester.enterText(find.byType(TextField), '查詢本月咖啡花費');
    await tester.pump();

    await tester.tap(find.byIcon(Icons.bookmarks_outlined));
    await tester.pumpAndSettle();

    expect(find.text('常用書籤'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();

    expect(find.text('查詢本月咖啡花費'), findsWidgets);

    // 點擊既有預設書籤應帶入輸入框並關閉抽屜（不自動送出）
    await tester.tap(find.text('幫我把發票類別重新整理'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller?.text, '幫我把發票類別重新整理');
    expect(historyRepo.stored, isEmpty);
  });

  testWidgets('有對話紀錄時：使用者與 AI 氣泡皆含 SelectionArea，點擊刪除開啟 SwipeToConfirmDrawer', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final historyRepo = _InMemoryChatHistoryRepo([
      ChatMessage(id: 'u1', text: '這個月喝了幾次飲料', type: ChatMessageType.user),
      ChatMessage(
        id: 'a1',
        text: '您這個月共喝了 **3 次** 飲料。',
        type: ChatMessageType.ai,
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          aiChatHistoryRepositoryProvider.overrideWithValue(historyRepo),
          voiceRecognitionServiceProvider.overrideWithValue(_NoOpVoiceService()),
          aiConfigControllerProvider.overrideWith(_EnabledAiConfigController.new),
        ],
        child: const MaterialApp(home: AiAssistantScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('這個月喝了幾次飲料'), findsOneWidget);
    expect(find.byType(SelectionArea), findsNWidgets(2));
    expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();

    expect(find.byType(SwipeToConfirmDrawer), findsOneWidget);
    expect(find.text('CLEAR CHAT HISTORY'), findsOneWidget);
  });
}
