/// AI 常用指令書籤值物件 (Value Object)
///
/// 採單欄位設計：AI 指令本身即為自然語言短句，避免強迫填寫額外標題造成操作摩擦。
class PromptBookmark {
  final String id;
  final String content;
  final DateTime createdAt;

  const PromptBookmark({
    required this.id,
    required this.content,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
      };

  static PromptBookmark? tryFromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?)?.trim();
    final content = (json['content'] as String?)?.trim();
    if (id == null || id.isEmpty || content == null || content.isEmpty) {
      return null;
    }
    final rawCreated = json['createdAt'] as String?;
    final createdAt = (rawCreated != null ? DateTime.tryParse(rawCreated) : null) ??
        DateTime.fromMillisecondsSinceEpoch(0);
    return PromptBookmark(
      id: id,
      content: content,
      createdAt: createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PromptBookmark &&
        other.id == id &&
        other.content == content &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(id, content, createdAt);
}
