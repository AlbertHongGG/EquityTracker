DateTime? _parseCriteriaDate(dynamic raw, {required bool isEndOfDay}) {
  if (raw is! String || raw.trim().isEmpty) return null;
  final trimmed = raw.trim();
  final parsed = DateTime.tryParse(trimmed);
  if (parsed == null) return null;
  final isDateOnly = !trimmed.contains('T') && !trimmed.contains(' ');
  if (isDateOnly) {
    return isEndOfDay
        ? DateTime(parsed.year, parsed.month, parsed.day, 23, 59, 59, 999)
        : DateTime(parsed.year, parsed.month, parsed.day, 0, 0, 0);
  }
  return parsed;
}

int? _parseCriteriaInt(dynamic raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}

List<String>? _parseNullableStringList(dynamic raw) {
  if (raw is! List) return null;
  return raw
      .whereType<String>()
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList(growable: false);
}

/// 查詢條件局部修訂補丁 (Value Object)
///
/// 用於多輪「更正範圍」時表達增量疊加、局部覆蓋或顯式清除特定欄位，
/// 由純 Dart 的 [TransactionQueryCriteria.applyPatch] 執行合併，
/// 從結構上杜絕 LLM 漏帶未變動舊欄位的狀態漂移問題。
class TransactionQueryPatch {
  final DateTime? startDate;
  final DateTime? endDate;
  final bool clearDateRange;

  final List<String>? categoryIds;
  final bool clearCategories;

  final int? minAmount;
  final bool clearMinAmount;

  final int? maxAmount;
  final bool clearMaxAmount;

  final String? keyword;
  final bool clearKeyword;

  final bool? isExpense;
  final bool clearIsExpense;

  const TransactionQueryPatch({
    this.startDate,
    this.endDate,
    this.clearDateRange = false,
    this.categoryIds,
    this.clearCategories = false,
    this.minAmount,
    this.clearMinAmount = false,
    this.maxAmount,
    this.clearMaxAmount = false,
    this.keyword,
    this.clearKeyword = false,
    this.isExpense,
    this.clearIsExpense = false,
  });

  bool get isEmpty {
    final hasKeyword = keyword != null && keyword!.trim().isNotEmpty;
    return startDate == null &&
        endDate == null &&
        !clearDateRange &&
        categoryIds == null &&
        !clearCategories &&
        minAmount == null &&
        !clearMinAmount &&
        maxAmount == null &&
        !clearMaxAmount &&
        !hasKeyword &&
        !clearKeyword &&
        isExpense == null &&
        !clearIsExpense;
  }

  factory TransactionQueryPatch.fromJson(Map<String, dynamic> json) {
    final rawKeyword = json['keyword'];
    final parsedKeyword =
        rawKeyword is String && rawKeyword.trim().isNotEmpty
            ? rawKeyword.trim()
            : null;

    final rawIsExpense = json['is_expense'];
    final bool? parsedIsExpense = rawIsExpense is bool ? rawIsExpense : null;

    return TransactionQueryPatch(
      startDate: _parseCriteriaDate(json['start_date'], isEndOfDay: false),
      endDate: _parseCriteriaDate(json['end_date'], isEndOfDay: true),
      clearDateRange: json['clear_date_range'] == true,
      categoryIds: _parseNullableStringList(json['category_ids']),
      clearCategories: json['clear_categories'] == true,
      minAmount: _parseCriteriaInt(json['min_amount']),
      clearMinAmount: json['clear_min_amount'] == true,
      maxAmount: _parseCriteriaInt(json['max_amount']),
      clearMaxAmount: json['clear_max_amount'] == true,
      keyword: parsedKeyword,
      clearKeyword: json['clear_keyword'] == true,
      isExpense: parsedIsExpense,
      clearIsExpense: json['clear_is_expense'] == true,
    );
  }
}

/// 領域交易查詢條件值物件 (Value Object)
///
/// 不可變且型別安全的範圍篩選規格，用於範圍刪除、查詢或批次操作等 AI 工作流。
class TransactionQueryCriteria {
  final DateTime? startDate;
  final DateTime? endDate;
  final List<String> categoryIds;
  final int? minAmount;
  final int? maxAmount;
  final String? keyword;
  final bool? isExpense;

  const TransactionQueryCriteria({
    this.startDate,
    this.endDate,
    this.categoryIds = const [],
    this.minAmount,
    this.maxAmount,
    this.keyword,
    this.isExpense,
  });

  /// 是否包含至少一項「實質範圍條件」（日期、分類、金額或關鍵字）
  ///
  /// 刻意排除僅有 `isExpense` 單一布林值的情況，防範誤撈全帳本所有支出或收入。
  bool get hasSubstantiveFilter {
    final hasKeyword = keyword != null && keyword!.trim().isNotEmpty;
    return startDate != null ||
        endDate != null ||
        categoryIds.isNotEmpty ||
        minAmount != null ||
        maxAmount != null ||
        hasKeyword;
  }

  /// 是否至少包含任一欄位條件
  bool get hasAnyFilter => hasSubstantiveFilter || isExpense != null;

  /// 以確定性純函式套用局部修訂補丁，未提及欄位 100% 保留原值
  TransactionQueryCriteria applyPatch(TransactionQueryPatch patch) {
    final DateTime? nextStartDate =
        patch.clearDateRange ? null : (patch.startDate ?? startDate);
    final DateTime? nextEndDate =
        patch.clearDateRange ? null : (patch.endDate ?? endDate);

    final List<String> nextCategoryIds = patch.clearCategories
        ? const []
        : (patch.categoryIds != null
            ? List<String>.unmodifiable(patch.categoryIds!)
            : categoryIds);

    final int? nextMinAmount =
        patch.clearMinAmount ? null : (patch.minAmount ?? minAmount);
    final int? nextMaxAmount =
        patch.clearMaxAmount ? null : (patch.maxAmount ?? maxAmount);

    final String? nextKeyword =
        patch.clearKeyword ? null : (patch.keyword ?? keyword);
    final bool? nextIsExpense =
        patch.clearIsExpense ? null : (patch.isExpense ?? isExpense);

    return TransactionQueryCriteria(
      startDate: nextStartDate,
      endDate: nextEndDate,
      categoryIds: nextCategoryIds,
      minAmount: nextMinAmount,
      maxAmount: nextMaxAmount,
      keyword: nextKeyword,
      isExpense: nextIsExpense,
    );
  }

  TransactionQueryCriteria copyWith({
    DateTime? startDate,
    DateTime? endDate,
    List<String>? categoryIds,
    int? minAmount,
    int? maxAmount,
    String? keyword,
    bool? isExpense,
  }) {
    return TransactionQueryCriteria(
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      categoryIds: categoryIds ?? this.categoryIds,
      minAmount: minAmount ?? this.minAmount,
      maxAmount: maxAmount ?? this.maxAmount,
      keyword: keyword ?? this.keyword,
      isExpense: isExpense ?? this.isExpense,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (startDate != null) 'start_date': startDate!.toIso8601String(),
      if (endDate != null) 'end_date': endDate!.toIso8601String(),
      if (categoryIds.isNotEmpty) 'category_ids': categoryIds,
      if (minAmount != null) 'min_amount': minAmount,
      if (maxAmount != null) 'max_amount': maxAmount,
      if (keyword != null && keyword!.trim().isNotEmpty)
        'keyword': keyword!.trim(),
      if (isExpense != null) 'is_expense': isExpense,
    };
  }

  factory TransactionQueryCriteria.fromJson(Map<String, dynamic> json) {
    final rawKeyword = json['keyword'];
    final parsedKeyword =
        rawKeyword is String && rawKeyword.trim().isNotEmpty
            ? rawKeyword.trim()
            : null;

    final rawIsExpense = json['is_expense'];
    final bool? parsedIsExpense = rawIsExpense is bool ? rawIsExpense : null;

    return TransactionQueryCriteria(
      startDate: _parseCriteriaDate(json['start_date'], isEndOfDay: false),
      endDate: _parseCriteriaDate(json['end_date'], isEndOfDay: true),
      categoryIds: _parseNullableStringList(json['category_ids']) ?? const [],
      minAmount: _parseCriteriaInt(json['min_amount']),
      maxAmount: _parseCriteriaInt(json['max_amount']),
      keyword: parsedKeyword,
      isExpense: parsedIsExpense,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! TransactionQueryCriteria) return false;
    if (categoryIds.length != other.categoryIds.length) return false;
    for (var i = 0; i < categoryIds.length; i++) {
      if (categoryIds[i] != other.categoryIds[i]) return false;
    }
    return startDate == other.startDate &&
        endDate == other.endDate &&
        minAmount == other.minAmount &&
        maxAmount == other.maxAmount &&
        keyword == other.keyword &&
        isExpense == other.isExpense;
  }

  @override
  int get hashCode => Object.hash(
        startDate,
        endDate,
        Object.hashAll(categoryIds),
        minAmount,
        maxAmount,
        keyword,
        isExpense,
      );

  @override
  String toString() => 'TransactionQueryCriteria(${toJson()})';
}
