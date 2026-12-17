import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:equity_tracker/features/ai/infrastructure/providers/ai_provider.dart';
import 'package:equity_tracker/features/ai/domain/exceptions/ai_connection_error.dart';

class OllamaProvider implements AIProvider {
  @override
  final String name = 'ollama';
  
  final String _model;
  final String _baseUrl;

  @override
  String get model => _model;

  OllamaProvider({
    required String modelName,
    required String baseUrl,
  })  : _model = modelName,
        _baseUrl = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;

  @override
  Future<GenerateResponse> generate(GenerateRequest request) async {
    try {
      final url = Uri.parse('$_baseUrl/api/generate');
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'model': _model,
          'prompt': request.prompt,
          'system': request.systemPrompt,
          'stream': false,
        }),
      );

      if (response.statusCode != 200) {
        throw Exception('Ollama API error: ${response.statusCode}');
      }

      final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      return GenerateResponse(
        text: (data['response'] as String?) ?? '',
        finishReason: _extractDoneReason(data),
        usage: _extractUsage(data),
      );
    } catch (e) {
      throw AIConnectionError(name, e.toString());
    }
  }

  @override
  Stream<GenerateResponse> generateStream(GenerateRequest request) async* {
    final url = Uri.parse('$_baseUrl/api/generate');
    final client = http.Client();
    try {
      final httpRequest = http.Request('POST', url);
      httpRequest.headers['Content-Type'] = 'application/json';
      httpRequest.body = jsonEncode({
        'model': _model,
        'prompt': request.prompt,
        'system': request.systemPrompt,
        'stream': true,
      });

      final response = await client.send(httpRequest);

      if (response.statusCode != 200) {
        throw Exception('Ollama API error: ${response.statusCode}');
      }

      var receivedDone = false;
      await for (final line in response.stream.transform(utf8.decoder).transform(const LineSplitter())) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        final dynamic decoded;
        try {
          decoded = jsonDecode(trimmed);
        } catch (e) {
          throw FormatException('Malformed Ollama stream JSON ($e): $trimmed');
        }
        if (decoded is! Map<String, dynamic>) continue;
        if (decoded['error'] != null) {
          throw Exception('Ollama stream error: ${decoded['error']}');
        }
        if (decoded['done'] == true) {
          receivedDone = true;
        }
        final text = (decoded['response'] as String?) ?? '';
        final finishReason = _extractDoneReason(decoded);
        final usage = _extractUsage(decoded);
        if (text.isNotEmpty || finishReason != null || usage != null) {
          yield GenerateResponse(
            text: text,
            finishReason: finishReason,
            usage: usage,
          );
        }
      }
      if (!receivedDone) {
        throw const FormatException('Ollama stream ended unexpectedly without done=true');
      }
    } catch (e) {
      throw AIConnectionError(name, e.toString());
    } finally {
      client.close();
    }
  }

  String? _extractDoneReason(Map<String, dynamic> data) {
    final raw = data['done_reason'] as String?;
    return (raw != null && raw.trim().isNotEmpty) ? raw.trim() : null;
  }

  TokenUsage? _extractUsage(Map<String, dynamic> data) {
    final promptTokens = (data['prompt_eval_count'] as num?)?.toInt();
    final outputTokens = (data['eval_count'] as num?)?.toInt();
    if (promptTokens == null && outputTokens == null) return null;
    return TokenUsage(
      promptTokens: promptTokens,
      outputTokens: outputTokens,
      totalTokens: (promptTokens != null && outputTokens != null)
          ? promptTokens + outputTokens
          : null,
    );
  }
}
