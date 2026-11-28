/// 支援常用推薦的交易欄位白名單 (SSOT)
///
/// 嚴格限定合法資料表欄位名稱，避免外部傳入任意字串造成 SQL Injection，
/// 並讓各輸入框（標題、營業人、備註等）共享同一套「出現天數」推薦引擎。
enum SuggestionField {
  title('title'),
  merchantName('merchantName'),
  note('note');

  final String columnName;

  const SuggestionField(this.columnName);
}

/// 常用項目推薦查詢規格 (Immutable Value Object)
class SuggestionQuery {
  final SuggestionField field;
  final String query;
  final int limit;

  SuggestionQuery({
    required this.field,
    String query = '',
    this.limit = 10,
  }) : query = query.trim();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SuggestionQuery &&
          field == other.field &&
          query == other.query &&
          limit == other.limit;

  @override
  int get hashCode => Object.hash(field, query, limit);

  @override
  String toString() =>
      'SuggestionQuery(field: ${field.name}, query: "$query", limit: $limit)';
}

/// 常用項目推薦結果 (Immutable Value Object)
class FrequentSuggestion {
  final String value;
  final int activeDays;
  final DateTime lastUsedDate;

  const FrequentSuggestion({
    required this.value,
    required this.activeDays,
    required this.lastUsedDate,
  });

  factory FrequentSuggestion.fromRow(Map<String, dynamic> row) {
    final rawDate = row['lastUsedDate'] as String?;
    return FrequentSuggestion(
      value: (row['value'] as String).trim(),
      activeDays: (row['activeDays'] as num).toInt(),
      lastUsedDate: rawDate != null
          ? (DateTime.tryParse(rawDate) ?? DateTime.fromMillisecondsSinceEpoch(0))
          : DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrequentSuggestion &&
          value == other.value &&
          activeDays == other.activeDays &&
          lastUsedDate == other.lastUsedDate;

  @override
  int get hashCode => Object.hash(value, activeDays, lastUsedDate);

  @override
  String toString() =>
      'FrequentSuggestion(value: "$value", activeDays: $activeDays, lastUsedDate: $lastUsedDate)';
}
