/// 範圍批次刪除之後處理選取策略 (Domain Value Enum)
///
/// 與資料庫查詢條件 [TransactionQueryCriteria] 解耦，專責表達從符合條件集合中
/// 選取待刪目標子集之語意策略。
enum DeleteSelectionMode {
  /// 刪除符合查詢條件的所有紀錄
  allMatched,

  /// 僅刪除重複群組中的多餘副本（每組由決定論引擎保留 1 筆正本）
  duplicatesOnly;

  String get wireValue => switch (this) {
        DeleteSelectionMode.allMatched => 'all_matched',
        DeleteSelectionMode.duplicatesOnly => 'duplicates_only',
      };

  static DeleteSelectionMode fromString(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    if (normalized == 'duplicates_only') {
      return DeleteSelectionMode.duplicatesOnly;
    }
    return DeleteSelectionMode.allMatched;
  }

  static DeleteSelectionMode? tryFromString(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    return switch (normalized) {
      'all_matched' => DeleteSelectionMode.allMatched,
      'duplicates_only' => DeleteSelectionMode.duplicatesOnly,
      _ => null,
    };
  }
}
