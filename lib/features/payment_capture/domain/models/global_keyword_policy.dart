/// Payment Capture 全域關鍵字策略 (Value Object)
///
/// 作為所有 [CaptureRule] 共用的基礎收錄／排除字集；
/// 單一規則的局部設定具有較高優先級，可針對特定規則局部覆蓋全域關鍵字。
class GlobalKeywordPolicy {
  final List<String> bodyKeywords;
  final List<String> excludeKeywords;

  const GlobalKeywordPolicy({
    this.bodyKeywords = const [],
    this.excludeKeywords = const [],
  });

  GlobalKeywordPolicy copyWith({
    List<String>? bodyKeywords,
    List<String>? excludeKeywords,
  }) {
    return GlobalKeywordPolicy(
      bodyKeywords: bodyKeywords ?? this.bodyKeywords,
      excludeKeywords: excludeKeywords ?? this.excludeKeywords,
    );
  }

  /// 清理空白並以不分大小寫去重（保留首次出現之原始大小寫）
  static List<String> normalizeKeywords(Iterable<String> raw) {
    final seen = <String>{};
    final result = <String>[];
    for (final item in raw) {
      final trimmed = item.trim();
      if (trimmed.isEmpty) continue;
      if (seen.add(trimmed.toLowerCase())) {
        result.add(trimmed);
      }
    }
    return List<String>.unmodifiable(result);
  }

  /// 解析以逗號分隔（支援半形 `,` 與全形 `，`）之關鍵字輸入
  static List<String> parseCommaSeparated(String input) {
    return normalizeKeywords(input.split(RegExp(r'[,，]')));
  }
}
