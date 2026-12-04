import 'package:equity_tracker/core/enums/sync_status.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/domain/frequent_suggestion.dart';

/// 參數化 SQL 查詢規格
class FrequentSuggestionSqlSpec {
  final String sql;
  final List<Object?> args;

  const FrequentSuggestionSqlSpec({
    required this.sql,
    required this.args,
  });
}

/// 常用項目推薦 SQL 組裝器（以「出現天數」為核心排序）
///
/// 規則：
/// 1. 同一日曆天（`SUBSTR(date, 1, 10)`）即使有多筆品項交易，僅計為 1 天。
/// 2. 排除軟刪除紀錄（`syncStatus != 'pendingDelete'`）與換匯交易（`type != 'exchange'`）。
/// 3. 以 `TRIM(col)` 正規化空白並依序排列：
///    `activeDays DESC`（出現天數）→ `lastUsedDate DESC`（最近消費日）→ `value ASC`。
class FrequentSuggestionQueryBuilder {
  const FrequentSuggestionQueryBuilder();

  /// 轉義 SQLite LIKE 萬用字元（`\`、`%`、`_`），確保使用者輸入字面比對
  static String escapeLikePattern(String raw) {
    return raw
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }

  FrequentSuggestionSqlSpec build(SuggestionQuery query) {
    final col = query.field.columnName;
    final whereClauses = <String>[
      '$col IS NOT NULL',
      "TRIM($col) != ''",
      'syncStatus != ?',
      'type != ?',
    ];
    final args = <Object?>[
      SyncStatus.pendingDelete.name,
      TransactionType.exchange.name,
    ];

    if (query.query.isNotEmpty) {
      whereClauses.add("TRIM($col) LIKE ? ESCAPE '\\'");
      args.add('%${escapeLikePattern(query.query)}%');
    }

    args.add(query.limit);

    final sql = '''
SELECT TRIM($col) AS value,
       COUNT(DISTINCT SUBSTR(date, 1, 10)) AS activeDays,
       MAX(date) AS lastUsedDate
FROM transactions
WHERE ${whereClauses.join(' AND ')}
GROUP BY TRIM($col)
ORDER BY activeDays DESC, lastUsedDate DESC, value ASC
LIMIT ?''';

    return FrequentSuggestionSqlSpec(sql: sql, args: args);
  }
}
