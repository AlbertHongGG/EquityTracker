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

  /// 統一執行結構化 JSON Object 請求的範本方法（集中管理串流收集、日誌與解析）
  Future<Map<String, dynamic>> executeJsonObject(
    String prompt,
    String? systemPrompt, {
    void Function(String)? onChunk,
  }) async {
    final resultText = await _collectStreamText(
      prompt,
      systemPrompt,
      onChunk: onChunk,
    );
    return extractJson<Map<String, dynamic>>(resultText, 'object');
  }

  /// 統一執行結構化 JSON Array 請求的範本方法（集中管理串流收集、日誌與解析）
  Future<List<dynamic>> executeJsonArray(
    String prompt,
    String? systemPrompt, {
    void Function(String)? onChunk,
  }) async {
    final resultText = await _collectStreamText(
      prompt,
      systemPrompt,
      onChunk: onChunk,
    );
    return extractJson<List<dynamic>>(resultText, 'array');
  }

  /// 統一執行純文字回答請求的範本方法（集中管理串流收集與日誌）
  Future<String> executeText(
    String prompt,
    String? systemPrompt, {
    void Function(String)? onChunk,
  }) async {
    final resultText = await _collectStreamText(
      prompt,
      systemPrompt,
      onChunk: onChunk,
    );
    return resultText.trim();
  }

  Future<String> _collectStreamText(
    String prompt,
    String? systemPrompt, {
    void Function(String)? onChunk,
  }) async {
    final buffer = StringBuffer();
    await for (final chunk in executeStreamPrompt(prompt, systemPrompt)) {
      buffer.write(chunk);
      if (onChunk != null) onChunk(chunk);
    }
    return buffer.toString();
  }

  Stream<String> executeStreamPrompt(String prompt, String? systemPrompt) async* {
    final startTime = DateTime.now().millisecondsSinceEpoch;
    final isoTimestamp = DateTime.now().toIso8601String();
    final request = GenerateRequest(prompt: prompt, systemPrompt: systemPrompt);
    final stream = provider.generateStream(request);

    String fullResponse = '';
    String? streamError;

    try {
      await for (final chunk in stream) {
        fullResponse += chunk.text;
        yield chunk.text;
      }
    } catch (e, st) {
      streamError = '$e\n$st';
      rethrow;
    } finally {
      final durationMs = DateTime.now().millisecondsSinceEpoch - startTime;
      dynamic parsedResponse = fullResponse;
      try {
        String cleaned = fullResponse
            .replaceAll(RegExp(r'```json\s*'), '')
            .replaceAll(RegExp(r'\s*```'), '')
            .trim();
        int startIdx = cleaned.indexOf('{');
        if (startIdx == -1) startIdx = cleaned.indexOf('[');
        if (startIdx != -1) {
          int endIdx = cleaned.lastIndexOf('}');
          if (endIdx == -1 || cleaned.lastIndexOf(']') > endIdx) {
            endIdx = cleaned.lastIndexOf(']');
          }
          if (endIdx != -1 && endIdx >= startIdx) {
            parsedResponse = jsonDecode(cleaned.substring(startIdx, endIdx + 1));
          }
        }
      } catch (_) {}

      final isError = streamError != null;

      try {
        await logManager?.logInteraction(
          ApiLogRecord(
            timestamp: isoTimestamp,
            category: category,
            sourceName: name,
            durationMs: durationMs,
            isError: isError,
            request: ApiLogRequest(
              prompt: prompt,
              systemPrompt: systemPrompt,
            ),
            response: ApiLogResponse(
              body: parsedResponse,
              error: streamError,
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

    int startIdx = expectedType == 'array' ? cleaned.indexOf('[') : cleaned.indexOf('{');
    int endIdx = expectedType == 'array' ? cleaned.lastIndexOf(']') : cleaned.lastIndexOf('}');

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
