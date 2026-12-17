import 'dart:convert';
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';

/// Google AI Studio 與 Vertex AI 共用之 Gemini 回應與 SSE 串流解析器 (DRY + Fail-Fast)
///
/// 嚴格守則：
/// 1. 不靜默吞掉任何解析失敗的 `data:` 行或 `event: error`，直接拋出 [FormatException] 附帶原文摘要。
/// 2. 串流結束時強制檢核是否已收到 `finishReason`，防止提前斷流（EOF）被偽裝成完整回應。
class GeminiSseParser {
  static const int _maxSnippetLength = 500;

  const GeminiSseParser._();

  /// 從單一 Gemini JSON 物件擷取文字（過濾 thought）、`finishReason` 與 `usageMetadata`
  static GenerateResponse parseResponsePayload(Map<String, dynamic> json) {
    return GenerateResponse(
      text: _extractText(json),
      finishReason: _extractFinishReason(json),
      usage: _extractUsage(json),
    );
  }

  /// 解析 Gemini SSE 行串流並驗證完整性（未收到 `finishReason` 則拋出 [FormatException]）
  static Stream<GenerateResponse> parseSseLines(Stream<String> lines) async* {
    String? currentEvent;
    var receivedFinishReason = false;

    await for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        currentEvent = null;
        continue;
      }
      if (trimmed.startsWith(':')) {
        // SSE comment / keep-alive heartbeat
        continue;
      }
      if (trimmed.startsWith('event:')) {
        currentEvent = trimmed.substring(6).trim().toLowerCase();
        continue;
      }
      if (!trimmed.startsWith('data:')) {
        continue;
      }

      final dataStr = trimmed.substring(5).trim();
      if (currentEvent == 'error') {
        throw FormatException('SSE error event: ${_snippet(dataStr)}');
      }
      if (dataStr.isEmpty || dataStr == '[DONE]') {
        continue;
      }

      final dynamic decoded;
      try {
        decoded = jsonDecode(dataStr);
      } catch (e) {
        throw FormatException(
          'Malformed SSE JSON chunk ($e): ${_snippet(dataStr)}',
        );
      }

      if (decoded is! Map<String, dynamic>) {
        throw FormatException(
          'Unexpected SSE JSON payload type: ${_snippet(dataStr)}',
        );
      }
      if (decoded['error'] != null) {
        throw FormatException(
          'Gemini SSE error payload: ${_snippet(jsonEncode(decoded['error']))}',
        );
      }

      final response = parseResponsePayload(decoded);
      if (response.finishReason != null) {
        receivedFinishReason = true;
      }

      if (response.text.isNotEmpty ||
          response.finishReason != null ||
          response.usage != null) {
        yield response;
      }
    }

    if (!receivedFinishReason) {
      throw const FormatException(
        'SSE stream ended unexpectedly without finishReason',
      );
    }
  }

  static String _extractText(Map<String, dynamic> json) {
    final candidates = json['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) return '';

    final candidate = candidates[0] as Map<String, dynamic>?;
    final content = candidate?['content'] as Map<String, dynamic>?;
    final parts = content?['parts'] as List<dynamic>?;
    if (parts == null || parts.isEmpty) return '';

    final buffer = StringBuffer();
    for (final part in parts) {
      if (part is Map<String, dynamic>) {
        if (part['thought'] == true) continue;
        final text = part['text'] as String?;
        if (text != null) {
          buffer.write(text);
        }
      }
    }
    return buffer.toString();
  }

  static String? _extractFinishReason(Map<String, dynamic> json) {
    final candidates = json['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) return null;
    final candidate = candidates[0] as Map<String, dynamic>?;
    final raw = candidate?['finishReason'] as String?;
    return (raw != null && raw.trim().isNotEmpty) ? raw.trim() : null;
  }

  static TokenUsage? _extractUsage(Map<String, dynamic> json) {
    final raw = json['usageMetadata'];
    if (raw is! Map<String, dynamic>) return null;
    final usage = TokenUsage(
      promptTokens: (raw['promptTokenCount'] as num?)?.toInt(),
      outputTokens: (raw['candidatesTokenCount'] as num?)?.toInt(),
      thoughtTokens: (raw['thoughtsTokenCount'] as num?)?.toInt(),
      totalTokens: (raw['totalTokenCount'] as num?)?.toInt(),
    );
    return usage.isEmpty ? null : usage;
  }

  static String _snippet(String text) {
    if (text.length <= _maxSnippetLength) return text;
    return '${text.substring(0, _maxSnippetLength)}... (len=${text.length})';
  }
}
