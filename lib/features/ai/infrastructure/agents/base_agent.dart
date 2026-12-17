import 'dart:convert';
import 'package:equity_tracker/features/ai/domain/exceptions/ai_parsing_error.dart';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';
import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/core/logging/domain/api_log_record.dart';
import 'package:equity_tracker/core/logging/domain/i_api_logger.dart';

abstract class BaseAgent<TInput, TOutput> {
  final String name;
  final AIProvider provider;
  final ApiLogCategory category;
  final IApiLogger? logManager;

  BaseAgent(
    this.name,
    this.provider, {
    required this.category,
    this.logManager,
  });

  Future<TOutput> execute(TInput input, {void Function(String)? onChunk});

  /// 統一執行結構化 JSON Object 請求的範本方法（集中管理串流收集、中繼資料、解析與完整日誌）
  Future<Map<String, dynamic>> executeJsonObject(
    String prompt,
    String? systemPrompt, {
    void Function(String)? onChunk,
  }) {
    return _executeLogged<Map<String, dynamic>>(
      prompt: prompt,
      systemPrompt: systemPrompt,
      onChunk: onChunk,
      parse: (rawText) => extractJson<Map<String, dynamic>>(rawText, 'object'),
    );
  }

  /// 統一執行結構化 JSON Array 請求的範本方法（集中管理串流收集、中繼資料、解析與完整日誌）
  Future<List<dynamic>> executeJsonArray(
    String prompt,
    String? systemPrompt, {
    void Function(String)? onChunk,
  }) {
    return _executeLogged<List<dynamic>>(
      prompt: prompt,
      systemPrompt: systemPrompt,
      onChunk: onChunk,
      parse: (rawText) => extractJson<List<dynamic>>(rawText, 'array'),
    );
  }

  /// 統一執行純文字回答請求的範本方法（集中管理串流收集、中繼資料與完整日誌）
  Future<String> executeText(
    String prompt,
    String? systemPrompt, {
    void Function(String)? onChunk,
  }) {
    return _executeLogged<String>(
      prompt: prompt,
      systemPrompt: systemPrompt,
      onChunk: onChunk,
      parse: (rawText) => rawText.trim(),
    );
  }

  Future<TResult> _executeLogged<TResult>({
    required String prompt,
    required String? systemPrompt,
    required TResult Function(String rawText) parse,
    void Function(String)? onChunk,
  }) async {
    final startTime = DateTime.now().millisecondsSinceEpoch;
    final isoTimestamp = DateTime.now().toIso8601String();
    final request = GenerateRequest(prompt: prompt, systemPrompt: systemPrompt);
    final stream = provider.generateStream(request);

    final buffer = StringBuffer();
    String? lastFinishReason;
    TokenUsage? lastUsage;
    String? errorDetail;
    dynamic loggedBody;

    try {
      await for (final chunk in stream) {
        if (chunk.text.isNotEmpty) {
          buffer.write(chunk.text);
          if (onChunk != null) onChunk(chunk.text);
        }
        if (chunk.finishReason != null && chunk.finishReason!.isNotEmpty) {
          lastFinishReason = chunk.finishReason;
        }
        if (chunk.usage != null && !chunk.usage!.isEmpty) {
          lastUsage = chunk.usage;
        }
      }

      final rawText = buffer.toString();
      loggedBody = rawText;
      final parsed = parse(rawText);
      if (parsed is Map || parsed is List) {
        loggedBody = parsed;
      }
      return parsed;
    } catch (e, st) {
      loggedBody ??= buffer.toString();
      errorDetail = e is AIParsingError ? e.toString() : '$e\n$st';
      rethrow;
    } finally {
      final durationMs = DateTime.now().millisecondsSinceEpoch - startTime;
      final metadata = <String, dynamic>{
        'provider': provider.name,
        if (provider.model.trim().isNotEmpty) 'model': provider.model.trim(),
        'finishReason': ?lastFinishReason,
        if (lastUsage != null && !lastUsage.isEmpty) 'usage': lastUsage.toMap(),
      };

      try {
        await logManager?.logInteraction(
          ApiLogRecord(
            timestamp: isoTimestamp,
            category: category,
            sourceName: name,
            durationMs: durationMs,
            isError: errorDetail != null,
            request: ApiLogRequest(
              prompt: prompt,
              systemPrompt: systemPrompt,
            ),
            response: ApiLogResponse(
              metadata: metadata,
              body: loggedBody,
              error: errorDetail,
            ),
          ),
        );
      } catch (_) {}
    }
  }

  T extractJson<T>(String rawText, String expectedType) {
    String cleaned = rawText
        .replaceAll(RegExp(r'```json\s*'), '')
        .replaceAll(RegExp(r'\s*```'), '')
        .trim();

    int startIdx =
        expectedType == 'array' ? cleaned.indexOf('[') : cleaned.indexOf('{');
    int endIdx = expectedType == 'array'
        ? cleaned.lastIndexOf(']')
        : cleaned.lastIndexOf('}');

    if (startIdx == -1 || endIdx == -1 || endIdx < startIdx) {
      throw AIParsingError(name, cleaned);
    }

    cleaned = cleaned.substring(startIdx, endIdx + 1);

    try {
      return jsonDecode(cleaned) as T;
    } catch (e) {
      throw AIParsingError(name, '$e: $cleaned');
    }
  }
}
