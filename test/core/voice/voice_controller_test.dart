import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/voice/controllers/voice_controller.dart';
import 'package:equity_tracker/core/voice/services/voice_recognition_service.dart';

class _FakeVoiceRecognitionService implements IVoiceRecognitionService {
  bool _initialized = false;
  bool _listening = false;
  int stopCallCount = 0;
  int cancelCallCount = 0;

  void Function(String status)? _onStatus;
  final List<void Function(String words, bool isFinal)> resultListeners = [];

  @override
  bool get isInitialized => _initialized;

  @override
  bool get isListening => _listening;

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
  }) async {
    _initialized = true;
    _onStatus = onStatus;
    return true;
  }

  @override
  Future<void> startListening({
    required void Function(String recognizedWords, bool isFinal) onResult,
  }) async {
    _listening = true;
    resultListeners.add(onResult);
  }

  @override
  Future<void> stopListening() async {
    stopCallCount++;
    _listening = false;
  }

  @override
  Future<void> cancelListening() async {
    cancelCallCount++;
    _listening = false;
  }

  void emitStatus(String status) => _onStatus?.call(status);
}

void main() {
  group('VoiceController Session 代數隔離與遲到回調防護測試', () {
    late _FakeVoiceRecognitionService fakeService;
    late ProviderContainer container;

    setUp(() {
      fakeService = _FakeVoiceRecognitionService();
      container = ProviderContainer(
        overrides: [
          voiceRecognitionServiceProvider.overrideWithValue(fakeService),
        ],
      );
    });

    tearDown(() => container.dispose());

    test('送出呼叫 discardSession() 後，原生引擎遲到的 finalResult 與 status 皆被 100% 丟棄',
        () async {
      final controller = container.read(voiceControllerProvider.notifier);
      await controller.initialize();
      await controller.startListening();

      final session1Callback = fakeService.resultListeners.last;
      session1Callback('都改成高鐵消費', false);
      expect(
        container.read(voiceControllerProvider).recognizedText,
        '都改成高鐵消費',
      );

      // 模擬使用者點擊送出訊息
      await controller.discardSession();
      expect(fakeService.cancelCallCount, 1);
      expect(container.read(voiceControllerProvider).isListening, isFalse);
      expect(container.read(voiceControllerProvider).recognizedText, isEmpty);

      // 模擬 Android SpeechRecognizer 在 500ms 後遲到補發 finalResult 與 done/error
      session1Callback('都改成高鐵消費', true);
      fakeService.emitStatus('done');
      fakeService.emitStatus('error');

      final stateAfterLateCallbacks = container.read(voiceControllerProvider);
      expect(stateAfterLateCallbacks.recognizedText, isEmpty);
      expect(stateAfterLateCallbacks.isListening, isFalse);
      expect(stateAfterLateCallbacks.hasError, isFalse);
    });

    test('快速「送出 → 立即重開麥克風」時，舊 Session 的遲到結果絕不污染新 Session', () async {
      final controller = container.read(voiceControllerProvider.notifier);
      await controller.initialize();

      // Session 1
      await controller.startListening();
      final session1Callback = fakeService.resultListeners.last;
      session1Callback('舊的句子', false);

      // 送出並作廢 Session 1
      await controller.discardSession();

      // 立即開啟 Session 2
      await controller.startListening();
      final session2Callback = fakeService.resultListeners.last;

      // Session 1 的遲到 finalResult 回來了 → 必須被丟棄！
      session1Callback('舊的句子', true);
      expect(container.read(voiceControllerProvider).recognizedText, isEmpty);

      // Session 2 正常辨識
      session2Callback('新的需求', false);
      expect(container.read(voiceControllerProvider).recognizedText, '新的需求');
    });

    test('使用者主動 stopListening()（非送出）時，保留最後半句 finalResult 供繼續編輯', () async {
      final controller = container.read(voiceControllerProvider.notifier);
      await controller.initialize();
      await controller.startListening();

      final session1Callback = fakeService.resultListeners.last;
      session1Callback('幫我查', false);

      await controller.stopListening();
      expect(fakeService.stopCallCount, 1);
      expect(container.read(voiceControllerProvider).isListening, isFalse);

      // stop 後引擎補發完整結算句子，仍應保留給使用者編輯
      session1Callback('幫我查春宅', true);
      expect(container.read(voiceControllerProvider).recognizedText, '幫我查春宅');
    });
  });
}
