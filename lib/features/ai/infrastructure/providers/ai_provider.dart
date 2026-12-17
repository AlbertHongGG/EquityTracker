/// 跨供應商通用 Token 用量值物件（皆為可選，未提供之供應商保持 null）
class TokenUsage {
  final int? promptTokens;
  final int? outputTokens;
  final int? thoughtTokens;
  final int? totalTokens;

  const TokenUsage({
    this.promptTokens,
    this.outputTokens,
    this.thoughtTokens,
    this.totalTokens,
  });

  bool get isEmpty =>
      promptTokens == null &&
      outputTokens == null &&
      thoughtTokens == null &&
      totalTokens == null;

  Map<String, dynamic> toMap() {
    return {
      if (promptTokens != null) 'promptTokens': promptTokens,
      if (outputTokens != null) 'outputTokens': outputTokens,
      if (thoughtTokens != null) 'thoughtTokens': thoughtTokens,
      if (totalTokens != null) 'totalTokens': totalTokens,
    };
  }
}

class GenerateRequest {
  final String prompt;
  final String? systemPrompt;

  GenerateRequest({
    required this.prompt,
    this.systemPrompt,
  });
}

class GenerateResponse {
  final String text;
  final String? finishReason;
  final TokenUsage? usage;

  GenerateResponse({
    required this.text,
    this.finishReason,
    this.usage,
  });
}

abstract class AIProvider {
  String get name;
  String get model;
  Future<GenerateResponse> generate(GenerateRequest request);
  Stream<GenerateResponse> generateStream(GenerateRequest request);
}
