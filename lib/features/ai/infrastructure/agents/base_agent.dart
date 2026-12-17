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
    final cleaned = rawText
        .replaceAll(RegExp(r'```json\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s*```'), '')
        .trim();

    if (cleaned.isEmpty) {
      throw AIParsingError(name, cleaned);
    }

    // 1. 快速路徑：回應本身已是合法 JSON 且符合預期型別
    try {
      final direct = jsonDecode(cleaned);
      if (direct is T) return direct;
    } catch (_) {
      // 外層可能夾雜說明文字，改以字串感知的括號深度掃描擷取
    }

    final openChar = expectedType == 'array' ? '[' : '{';
    final closeChar = expectedType == 'array' ? ']' : '}';
    final candidate = _extractBalancedJsonBlock(cleaned, openChar, closeChar);
    if (candidate == null) {
      throw AIParsingError(name, cleaned);
    }

    try {
      final decoded = jsonDecode(candidate);
      if (decoded is T) return decoded;
      throw AIParsingError(
        name,
        'Expected $expectedType but got ${decoded.runtimeType}: $candidate',
      );
    } catch (e) {
      if (e is AIParsingError) rethrow;
      throw AIParsingError(name, '$e: $candidate');
    }
  }

  /// 字串與跳脫字元感知之頂層平衡 JSON 區塊掃描器
  ///
  /// 忽略 JSON 字串字面值內部的 `[`/`]`/`{`/`}`，避免內容含括號時誤切邊界。
  String? _extractBalancedJsonBlock(
    String text,
    String openChar,
    String closeChar,
  ) {
    var searchFrom = 0;
    while (searchFrom < text.length) {
      final startIdx = text.indexOf(openChar, searchFrom);
      if (startIdx == -1) return null;

      var depth = 0;
      var inString = false;
      var escaped = false;

      for (var i = startIdx; i < text.length; i++) {
        final ch = text[i];
        if (inString) {
          if (escaped) {
            escaped = false;
          } else if (ch == r'\') {
            escaped = true;
          } else if (ch == '"') {
            inString = false;
          }
          continue;
        }

        if (ch == '"') {
          inString = true;
          continue;
        }
        if (ch == openChar) {
          depth++;
        } else if (ch == closeChar) {
          depth--;
          if (depth == 0) {
            final slice = text.substring(startIdx, i + 1);
            try {
              jsonDecode(slice);
              return slice;
            } catch (_) {
              // 例如說明文字中的 `[範例]` 不是合法 JSON，繼續往後找下一個起始括號
              break;
            }
          }
        }
      }

      searchFrom = startIdx + 1;
    }
    return null;
  }
}
