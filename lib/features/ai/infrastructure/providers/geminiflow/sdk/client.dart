import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:equity_tracker/features/ai/infrastructure/providers/geminiflow/sdk/types.dart';

class GeminiFlowClient {
  late final String _baseUrl;

  GeminiFlowClient({String baseUrl = 'http://127.0.0.1:8000'}) {
    _baseUrl = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
  }

  Future<GeminiFlowChatResponse> chat({
    required String prompt,
    String? systemPrompt,
    String model = 'gemini-3.6-flash',
    String language = 'zh-TW',
    List<String>? images,
    String? sessionId,
    bool saveImages = true,
  }) async {
    final payload = GeminiFlowChatPayload(
      prompt: prompt,
      model: model,
      language: language,
      saveImages: saveImages,
      systemPrompt: systemPrompt,
      images: images,
      sessionId: sessionId,
    );

    final url = Uri.parse('$_baseUrl/chat');
    final response = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(payload.toJson()),
    );

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(utf8.decode(response.bodyBytes));
    return GeminiFlowChatResponse.fromJson(data);
  }

  // Processes Server-Sent Events (SSE) stream using http.Request and Stream transformers
  Stream<GeminiFlowStreamData> stream({
    required String prompt,
    String? systemPrompt,
    String model = 'gemini-3.6-flash',
    String language = 'zh-TW',
    List<String>? images,
    String? sessionId,
    bool saveImages = true,
  }) async* {
    final payload = GeminiFlowChatPayload(
      prompt: prompt,
      model: model,
      language: language,
      saveImages: saveImages,
      systemPrompt: systemPrompt,
      images: images,
      sessionId: sessionId,
    );

    final url = Uri.parse('$_baseUrl/stream');
    final request = http.Request('POST', url);
    request.headers['Content-Type'] = 'application/json';
    request.body = jsonEncode(payload.toJson());

    final client = http.Client();
    try {
      final response = await client.send(request);

      if (response.statusCode != 200) {
        final errorText = await response.stream.bytesToString();
        throw Exception('Stream failed: ${response.statusCode} - $errorText');
      }

      final stream = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter());

      String? currentEvent;
      await for (final line in stream) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) {
          currentEvent = null;
          continue;
        }
        if (trimmed.startsWith('event:')) {
          currentEvent = trimmed.substring(6).trim().toLowerCase();
          continue;
        }

        if (trimmed.startsWith('data:')) {
          final dataStr = trimmed.substring(5).trim();
          if (currentEvent == 'error') {
            throw Exception('GeminiFlow SSE error: $dataStr');
          }
          if (dataStr.isEmpty || dataStr == '[DONE]') continue;

          try {
            final data = jsonDecode(dataStr);
            if (data is Map<String, dynamic>) {
              if (data['error'] != null) {
                throw Exception('GeminiFlow error: ${data['error']}');
              }
              final textContent = (data['text'] ??
                      data['chunk'] ??
                      data['response'] ??
                      data['content'] ??
                      '')
                  .toString();
              final finishReason =
                  (data['finish_reason'] ?? data['finishReason']) as String?;
              final usage = data['usage'] is Map<String, dynamic>
                  ? data['usage'] as Map<String, dynamic>
                  : null;

              if (textContent.isNotEmpty ||
                  finishReason != null ||
                  usage != null) {
                yield GeminiFlowStreamData(
                  text: textContent,
                  images: data['images'] != null
                      ? List<String>.from(data['images'])
                      : null,
                  finishReason: finishReason,
                  usage: usage,
                );
              }
            }
          } on FormatException catch (e) {
            final snippet = dataStr.length <= 500
                ? dataStr
                : '${dataStr.substring(0, 500)}...';
            throw FormatException(
              'Malformed GeminiFlow SSE JSON chunk ($e): $snippet',
            );
          }
        }
      }
    } finally {
      client.close();
    }
  }
}
