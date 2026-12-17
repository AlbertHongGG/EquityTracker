import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/api_log_record.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/exceptions/ai_connection_error.dart';
import 'package:equity_tracker/features/ai/domain/exceptions/ai_parsing_error.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/base_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/batch_categorization_agent/batch_categorization_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/intent_router_agent/intent_router_agent.dart';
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
  final Object? streamError;
  GenerateRequest? lastRequest;

  _ScriptedProvider({
    required this.name,
    required this.model,
    this.chunks = const [],
    this.streamError,
  });

  @override
  Future<GenerateResponse> generate(GenerateRequest request) async {
    lastRequest = request;
    if (streamError != null) throw streamError!;
    return GenerateResponse(text: chunks.map((c) => c.text).join());
  }

  @override
  Stream<GenerateResponse> generateStream(GenerateRequest request) async* {
    lastRequest = request;
    if (streamError != null) throw streamError!;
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

    test('extractJson 免疫字串內括號、跳脫雙引號與外層說明文字括號', () async {
      final logger = _RecordingLogger();
      final provider = _ScriptedProvider(
        name: 'google_ai_studio',
        model: 'gemini-3.5-flash-lite',
        chunks: [
          GenerateResponse(
            text:
                '以下為分類結果 [僅供參考]：\n[{"id":2092,"r":"[可可]\\"飲料\\"","c":"c2"}]\n完成 [結束]',
            finishReason: 'STOP',
          ),
        ],
      );

      final agent = _TestArrayAgent(provider, logger);
      final parsed = await agent.execute('test');
      expect(parsed, hasLength(1));
      final item = parsed.first as Map<String, dynamic>;
      expect(item['id'], 2092);
      expect(item['r'], '[可可]"飲料"');
      expect(item['c'], 'c2');
    });

    test('BatchCategorizationAgent 選項 B：前置 r 保留於 API Log 且不汙染 Domain 結果',
        () async {
      final logger = _RecordingLogger();
      final provider = _ScriptedProvider(
        name: 'google_ai_studio',
        model: 'gemini-3.5-flash-lite',
        chunks: [
          GenerateResponse(
            text: '[{"id":2092,"r":"[可可]飲料","c":"c2"}]',
            finishReason: 'STOP',
          ),
        ],
      );

      final agent = BatchCategorizationAgent(provider, logger);
      final proposals = await agent.execute(
        BatchCategorizationInput(
          items: [
            AITransactionSummary(
              id: 2092,
              title: '全聯福利中心',
              note: '可可好朋友 x1',
              money: Money(minorUnits: 75, currencyCode: 'TWD'),
              categoryId: 'cat_invoice',
              date: DateTime(2026, 12, 16),
            ),
          ],
          categories: const [
            AICategoryRef(id: 'cat_food', name: '伙食', isExpense: true),
            AICategoryRef(id: 'cat_drink', name: '飲料', isExpense: true),
            AICategoryRef(id: 'cat_other', name: '其他', isExpense: true),
          ],
          fallbackCategoryId: 'cat_other',
        ),
      );

      expect(proposals, hasLength(1));
      expect(proposals.single.transactionId, 2092);
      expect(proposals.single.categoryId, 'cat_drink');

      // 驗證 systemPrompt 明確要求 r 排在 c 之前
      expect(provider.lastRequest?.systemPrompt, contains('"r":'));
      expect(provider.lastRequest?.systemPrompt, contains('r 必須排在 c 前面'));

      // 驗證 API Log 完整保留 r 供人類審計
      final logBody =
          (logger.records.single.toJson()['response'] as Map<String, dynamic>)['body']
              as List<dynamic>;
      expect((logBody.single as Map<String, dynamic>)['r'], '[可可]飲料');
    });

    test('IntentRouterAgent 遇連線與解析錯誤必上拋例外（不再吞成 unsupported）', () async {
      final logger = _RecordingLogger();

      final connAgent = IntentRouterAgent(
        _ScriptedProvider(
          name: 'google_ai_studio',
          model: 'gemini-3.5-flash-lite',
          streamError: AIConnectionError('google_ai_studio', 'timeout'),
        ),
        logger,
      );
      await expectLater(
        connAgent.execute(
          const IntentRouterInput(userInput: '午餐 100', availableWorkflows: []),
        ),
        throwsA(isA<AIConnectionError>()),
      );

      final parseAgent = IntentRouterAgent(
        _ScriptedProvider(
          name: 'google_ai_studio',
          model: 'gemini-3.5-flash-lite',
          chunks: [GenerateResponse(text: '{truncated', finishReason: 'MAX_TOKENS')],
        ),
        logger,
      );
      await expectLater(
        parseAgent.execute(
          const IntentRouterInput(userInput: '午餐 100', availableWorkflows: []),
        ),
        throwsA(isA<AIParsingError>()),
      );
    });
  });
}
