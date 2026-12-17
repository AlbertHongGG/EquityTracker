import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/geminiflow/sdk/client.dart';
import 'package:equity_tracker/features/ai/domain/exceptions/ai_connection_error.dart';

class GeminiFlowProvider implements AIProvider {
  @override
  final String name = 'geminiflow';
  
  final GeminiFlowClient _client;
  final String _model;

  @override
  String get model => _model;

  GeminiFlowProvider({
    required String modelName,
    required String baseUrl,
  })  : _model = modelName,
        _client = GeminiFlowClient(baseUrl: baseUrl);

  @override
  Future<GenerateResponse> generate(GenerateRequest request) async {
    try {
      final response = await _client.chat(
        prompt: request.prompt,
        systemPrompt: request.systemPrompt,
        model: _model,
        language: 'zh-TW',
        saveImages: false,
      );

      return GenerateResponse(
        text: response.text,
      );
    } catch (e) {
      throw AIConnectionError(name, e.toString());
    }
  }

  @override
  Stream<GenerateResponse> generateStream(GenerateRequest request) async* {
    try {
      final stream = _client.stream(
        prompt: request.prompt,
        systemPrompt: request.systemPrompt,
        model: _model,
        language: 'zh-TW',
        saveImages: false,
      );

      await for (final chunk in stream) {
        yield GenerateResponse(
          text: chunk.text,
          finishReason: chunk.finishReason,
          usage: _parseUsage(chunk.usage),
        );
      }
    } on UnimplementedError {
      rethrow;
    } catch (e) {
      throw AIConnectionError(name, e.toString());
    }
  }

  TokenUsage? _parseUsage(Map<String, dynamic>? raw) {
    if (raw == null) return null;
    final usage = TokenUsage(
      promptTokens:
          (raw['prompt_tokens'] ?? raw['promptTokens'] ?? raw['promptTokenCount'] as num?)
              ?.toInt(),
      outputTokens: (raw['completion_tokens'] ??
              raw['output_tokens'] ??
              raw['outputTokens'] ??
              raw['candidatesTokenCount'] as num?)
          ?.toInt(),
      thoughtTokens:
          (raw['thought_tokens'] ?? raw['thoughtTokens'] ?? raw['thoughtsTokenCount'] as num?)
              ?.toInt(),
      totalTokens:
          (raw['total_tokens'] ?? raw['totalTokens'] ?? raw['totalTokenCount'] as num?)
              ?.toInt(),
    );
    return usage.isEmpty ? null : usage;
  }
}
