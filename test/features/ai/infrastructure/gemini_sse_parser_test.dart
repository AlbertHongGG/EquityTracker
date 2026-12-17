import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/batch_categorization_agent/batch_categorization_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/shared/gemini_sse_parser.dart';

class _StubProvider implements AIProvider {
  @override
  final String name = 'stub';

  @override
  final String model = 'stub-model';

  final String reply;
  GenerateRequest? lastRequest;

  _StubProvider(this.reply);

  @override
  Future<GenerateResponse> generate(GenerateRequest request) async {
    lastRequest = request;
    return GenerateResponse(text: reply, finishReason: 'STOP');
  }

  @override
  Stream<GenerateResponse> generateStream(GenerateRequest request) async* {
    lastRequest = request;
    yield GenerateResponse(text: reply, finishReason: 'STOP');
  }
}

void main() {
  group('GeminiSseParser Fail-Fast 完整性測試', () {
    test('正常串流含無正文尾幀 finishReason=STOP 與 usageMetadata 應完整產出', () async {
      final lines = Stream.fromIterable([
        'data: {"candidates":[{"content":{"parts":[{"text":"[{\\"id\\":1,"}]}}]}',
        'data:{"candidates":[{"content":{"parts":[{"thought":true,"text":"secret"},{"text":"\\"c\\":\\"c1\\"}]"}]}}]}',
        'data: {"candidates":[{"finishReason":"STOP"}],"usageMetadata":{"promptTokenCount":100,"candidatesTokenCount":20,"totalTokenCount":120}}',
        'data: [DONE]',
      ]);

      final responses = await GeminiSseParser.parseSseLines(lines).toList();
      expect(responses.map((r) => r.text).join(), '[{"id":1,"c":"c1"}]');
      expect(responses.last.finishReason, 'STOP');
      expect(responses.last.usage?.promptTokens, 100);
      expect(responses.last.usage?.outputTokens, 20);
    });

    test('串流未收到 finishReason 即提早結束 (EOF) 應顯性拋出 FormatException', () async {
      final lines = Stream.fromIterable([
        'data: {"candidates":[{"content":{"parts":[{"text":"[{\\"id\\":1"}]}}],"usageMetadata":{"promptTokenCount":100,"candidatesTokenCount":5}}',
      ]);

      await expectLater(
        GeminiSseParser.parseSseLines(lines).toList(),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('without finishReason'),
          ),
        ),
      );
    });

    test('收到壞幀 JSON 應顯性拋出 FormatException 並附帶原文摘要', () async {
      final lines = Stream.fromIterable([
        'data: {"candidates": [BROKEN_JSON',
      ]);

      await expectLater(
        GeminiSseParser.parseSseLines(lines).toList(),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('BROKEN_JSON'),
          ),
        ),
      );
    });

    test('收到 SSE event: error 應顯性拋出 FormatException', () async {
      final lines = Stream.fromIterable([
        'event: error',
        'data: {"code":503,"message":"upstream overloaded"}',
      ]);

      await expectLater(
        GeminiSseParser.parseSseLines(lines).toList(),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('upstream overloaded'),
          ),
        ),
      );
    });
  });

  group('BatchCategorizationAgent 短代碼映射測試', () {
    test('System Prompt 不含 36 字元 UUID，並能精準還原短代碼與降級無效代碼', () async {
      const foodUuid = 'c1677663-64d3-4209-94f3-5b71f87ed418';
      const drinkUuid = '99c73808-7da0-4ef6-bf51-1d9838913d27';
      const otherUuid = 'c1812738-6831-4f8a-897c-acb3b25be34f';

      final provider = _StubProvider('[{"id":10,"c":"c2"},{"id":11,"c":"c99"}]');
      final agent = BatchCategorizationAgent(provider);

      final result = await agent.execute(
        BatchCategorizationInput(
          categories: const [
            AICategoryRef(id: foodUuid, name: '伙食', isExpense: true),
            AICategoryRef(id: drinkUuid, name: '飲料', isExpense: true),
            AICategoryRef(id: otherUuid, name: '其他', isExpense: true),
          ],
          fallbackCategoryId: otherUuid,
          items: [
            AITransactionSummary(
              id: 10,
              title: '全聯',
              note: '可可好朋友',
              money: Money(minorUnits: 75, currencyCode: 'TWD'),
              categoryId: 'inv',
              date: DateTime(2026, 12, 16),
            ),
            AITransactionSummary(
              id: 11,
              title: '未知店家',
              money: Money(minorUnits: 10, currencyCode: 'TWD'),
              categoryId: 'inv',
              date: DateTime(2026, 12, 16),
            ),
          ],
        ),
      );

      expect(provider.lastRequest?.systemPrompt, isNot(contains(foodUuid)));
      expect(provider.lastRequest?.systemPrompt, contains('c2: 飲料'));
      expect(result, hasLength(2));
      expect(result[0].transactionId, 10);
      expect(result[0].categoryId, drinkUuid);
      expect(result[1].transactionId, 11);
      expect(result[1].categoryId, otherUuid);
    });
  });
}
