import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/api_log_record.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/exceptions/ai_parsing_error.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

class _RecordingLogger implements IApiLogger {
  final List<ApiLogRecord> records = [];

  @override
  Future<void> logInteraction(ApiLogRecord record) async {
    records.add(record);
  }
}

class _ScriptedProvider implements AIProvider {
  @override
  final String name;

  @override
  final String model;

  final List<GenerateResponse> chunks;

  _ScriptedProvider({
    required this.name,
    required this.model,
    required this.chunks,
  });

  @override
  Future<GenerateResponse> generate(GenerateRequest request) async =>
      GenerateResponse(text: chunks.map((c) => c.text).join());

  @override
  Stream<GenerateResponse> generateStream(GenerateRequest request) async* {
    for (final c in chunks) {
      yield c;
    }
  }
}

class _TestArrayAgent extends BaseAgent<String, List<dynamic>> {
  _TestArrayAgent(AIProvider provider, IApiLogger logger)
      : super(
          'TestArray',
          provider,
          category: ApiLogCategory.aiCategoryCorrection,
          logManager: logger,
        );

  @override
  Future<List<dynamic>> execute(
    String input, {
    void Function(String)? onChunk,
  }) {
    return executeJsonArray(input, 'sys', onChunk: onChunk);
  }
}

void main() {
  group('BaseAgent 通用診斷中繼資料與錯誤標記測試', () {
    test('截斷 JSON 引發 AIParsingError 時，日誌必標記 isError: true 並附帶 finishReason 與 usage',
        () async {
      final logger = _RecordingLogger();
      final provider = _ScriptedProvider(
        name: 'google_ai_studio',
        model: 'gemini-3-flash-preview',
        chunks: [
          GenerateResponse(text: '[{"id": 1, "categoryId": "04aad'),
          // 模擬無正文尾幀帶入最終 finishReason 與 usageMetadata
          GenerateResponse(
            text: '',
            finishReason: 'MAX_TOKENS',
            usage: const TokenUsage(
              promptTokens: 500,
              outputTokens: 250,
              thoughtTokens: 7800,
              totalTokens: 8550,
            ),
          ),
        ],
      );

      final agent = _TestArrayAgent(provider, logger);

      await expectLater(
        agent.execute('classify 9 items'),
        throwsA(isA<AIParsingError>()),
      );

      expect(logger.records, hasLength(1));
      final record = logger.records.single;
      expect(record.isError, isTrue);

      final json = record.toJson();
      final response = json['response'] as Map<String, dynamic>;
      expect(response['error'], contains('TestArray'));
      expect(response['body'], '[{"id": 1, "categoryId": "04aad');

      final metadata = response['metadata'] as Map<String, dynamic>;
      expect(metadata['provider'], 'google_ai_studio');
      expect(metadata['model'], 'gemini-3-flash-preview');
      expect(metadata['finishReason'], 'MAX_TOKENS');
      expect(metadata['usage'], {
        'promptTokens': 500,
        'outputTokens': 250,
        'thoughtTokens': 7800,
        'totalTokens': 8550,
      });
    });

    test('無 finishReason / usage 之供應商不產生多餘空欄位 (Zero-Phantom-Field)', () async {
      final logger = _RecordingLogger();
      final provider = _ScriptedProvider(
        name: 'geminiflow',
        model: 'gemini-3.6-flash',
        chunks: [
          GenerateResponse(text: '[{"id": 1}]'),
        ],
      );

      final agent = _TestArrayAgent(provider, logger);
      final parsed = await agent.execute('classify 1 item');

      expect(parsed, hasLength(1));
      final record = logger.records.single;
      expect(record.isError, isFalse);

      final response = record.toJson()['response'] as Map<String, dynamic>;
      final metadata = response['metadata'] as Map<String, dynamic>;
      expect(metadata, {
        'provider': 'geminiflow',
        'model': 'gemini-3.6-flash',
      });
      expect(metadata.containsKey('finishReason'), isFalse);
      expect(metadata.containsKey('usage'), isFalse);
      expect(response.containsKey('error'), isFalse);
    });
  });
}
