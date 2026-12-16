import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/voice/services/voice_recognition_service.dart';

class VoiceBufferAccumulator {
  final List<String> _confirmedChunks = [];
  String _activeChunk = '';

  String get fullText {
    if (_confirmedChunks.isEmpty) return _activeChunk;
    if (_activeChunk.isEmpty) return _confirmedChunks.join(' ');
    return '${_confirmedChunks.join(' ')} $_activeChunk';
  }

  void onNewText(String newText, bool isFinal) {
    newText = newText.trim();
    if (newText.isEmpty) return;

    if (isFinal) {
      _commit(newText);
      return;
    }

    if (_activeChunk.isEmpty) {
      _activeChunk = newText;
      return;
    }

    if (_isNewChunk(newText)) {
      _commit(_activeChunk);
      _activeChunk = newText;
    } else {
      _activeChunk = newText;
    }
  }

  void _commit(String text) {
    if (text.isNotEmpty) {
      _confirmedChunks.add(text);
      _activeChunk = '';
    }
  }

  bool _isNewChunk(String newText) {
    int commonLen = 0;
    int minLen = math.min(_activeChunk.length, newText.length);
    for (int i = 0; i < minLen; i++) {
      if (_activeChunk[i] == newText[i]) {
        commonLen++;
      } else {
        break;
      }
    }
    // 如果連前兩個字都不一樣 (或長度不足但全不同)，代表 OS 已經清空緩衝區，這是一個全新的句子
    if (commonLen < 2 && _activeChunk.length >= 2) return true;
    if (commonLen == 0) return true;
    return false;
  }
}

class VoiceState {
  final bool isListening;
  final bool hasError;
  final String recognizedText; // 本次麥克風連線的純語音文字

  const VoiceState({
    this.isListening = false,
    this.hasError = false,
    this.recognizedText = '',
  });

  VoiceState copyWith({
    bool? isListening,
    bool? hasError,
    String? recognizedText,
  }) {
    return VoiceState(
      isListening: isListening ?? this.isListening,
      hasError: hasError ?? this.hasError,
      recognizedText: recognizedText ?? this.recognizedText,
    );
  }
}

final voiceRecognitionServiceProvider = Provider<IVoiceRecognitionService>(
  (ref) => SpeechToTextVoiceService(),
);

/// 語音輸入狀態控制器
///
/// 透過單調遞增的 [_sessionSeq] / [_activeSessionId]（Session Generation Token）
/// 嚴格隔離每次錄音生命週期，徹底杜絕送出訊息或取消後，
/// 原生 SpeechRecognizer 遲到的 finalResult / status callback 污染輸入框。
class VoiceController extends Notifier<VoiceState> {
  late IVoiceRecognitionService _voiceService;
  VoiceBufferAccumulator _accumulator = VoiceBufferAccumulator();
  int _sessionSeq = 0;
  int? _activeSessionId;

  @override
  VoiceState build() {
    _voiceService = ref.watch(voiceRecognitionServiceProvider);
    ref.onDispose(() {
      _activeSessionId = null;
    });
    return const VoiceState();
  }

  Future<void> initialize() async {
    await _voiceService.initialize(
      onStatus: _handleEngineStatus,
    );
  }

  void _handleEngineStatus(String status) {
    // 若無活躍 Session，代表已送出／作廢，直接忽略引擎遲到的狀態事件
    if (_activeSessionId == null) return;

    if (status == 'notListening' || status == 'done') {
      state = state.copyWith(isListening: false);
    } else if (status == 'error') {
      state = state.copyWith(isListening: false, hasError: true);
    }
  }

  Future<void> toggleListening() async {
    if (state.isListening) {
      await stopListening();
    } else {
      await startListening();
    }
  }

  Future<void> startListening() async {
    final sessionId = ++_sessionSeq;
    _activeSessionId = sessionId;
    _accumulator = VoiceBufferAccumulator();
    state = const VoiceState(
      isListening: true,
      hasError: false,
      recognizedText: '',
    );

    await _voiceService.startListening(
      onResult: (text, isFinal) {
        // 嚴格代數守門：凡不屬於當前活躍 Session 的遲到回調一律丟棄
        if (_activeSessionId != sessionId) return;

        _accumulator.onNewText(text, isFinal);
        state = state.copyWith(recognizedText: _accumulator.fullText);
      },
    );
  }

  /// 主動結束收音，保留當前 Session 以接收最後半句 finalResult 供使用者繼續編輯
  Future<void> stopListening() async {
    if (!state.isListening) return;
    state = state.copyWith(isListening: false);
    await _voiceService.stopListening();
  }

  /// 立即作廢當前語音 Session、清空緩衝並取消底層引擎收音
  ///
  /// 用於訊息送出、手動清空或關閉面板，100% 阻斷任何在途中的遲到辨識文字。
  Future<void> discardSession() async {
    _activeSessionId = null;
    _accumulator = VoiceBufferAccumulator();
    state = const VoiceState();
    await _voiceService.cancelListening();
  }
}

final voiceControllerProvider =
    NotifierProvider<VoiceController, VoiceState>(VoiceController.new);
