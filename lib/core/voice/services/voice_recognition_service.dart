import 'package:speech_to_text/speech_to_text.dart' as stt;

/// 語音辨識引擎抽象介面 (DIP，便於單元測試與替換底層引擎)
abstract interface class IVoiceRecognitionService {
  bool get isListening;
  bool get isInitialized;

  Future<bool> initialize({required void Function(String status) onStatus});

  Future<void> startListening({
    required void Function(String recognizedWords, bool isFinal) onResult,
  });

  /// 正常結束收音並允許引擎補發最終辨識結果（用於使用者主動停止以編輯文字）
  Future<void> stopListening();

  /// 立即中止並丟棄引擎緩衝（用於送出訊息、取消或離開頁面）
  Future<void> cancelListening();
}

class SpeechToTextVoiceService implements IVoiceRecognitionService {
  final stt.SpeechToText _speechToText = stt.SpeechToText();
  bool _isInitialized = false;
  void Function(String status)? _statusHandler;

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
  }) async {
    _statusHandler = onStatus;
    try {
      _isInitialized = await _speechToText.initialize(
        onStatus: (status) => _statusHandler?.call(status),
        onError: (_) => _statusHandler?.call('error'),
      );
      return _isInitialized;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> startListening({
    required void Function(String recognizedWords, bool isFinal) onResult,
  }) async {
    if (!_isInitialized) {
      final success = await initialize(
        onStatus: _statusHandler ?? (_) {},
      );
      if (!success) return;
    }

    await _speechToText.listen(
      onResult: (result) {
        onResult(result.recognizedWords, result.finalResult);
      },
      listenOptions: stt.SpeechListenOptions(
        localeId: 'zh_TW',
        pauseFor: const Duration(seconds: 5),
      ),
    );
  }

  @override
  Future<void> stopListening() async {
    await _speechToText.stop();
  }

  @override
  Future<void> cancelListening() async {
    await _speechToText.cancel();
  }

  @override
  bool get isListening => _speechToText.isListening;

  @override
  bool get isInitialized => _isInitialized;
}
