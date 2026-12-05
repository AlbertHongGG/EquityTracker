import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';

/// 帳本問答的查詢面向（可多選組合，支援複合提問）
enum LedgerQueryAspect {
  firstOccurrence('first_occurrence'),
  lastOccurrence('last_occurrence'),
  frequency('frequency'),
  spending('spending'),
  overview('overview');

  final String wireName;

  const LedgerQueryAspect(this.wireName);

  static LedgerQueryAspect? tryFromString(String? raw) {
    if (raw == null) return null;
    final normalized = raw.trim().toLowerCase();
    for (final value in LedgerQueryAspect.values) {
      if (value.wireName == normalized) return value;
    }
    return null;
  }

  static Set<LedgerQueryAspect> parseSet(dynamic raw) {
    if (raw is! List) return const {LedgerQueryAspect.overview};
    final result = <LedgerQueryAspect>{};
    for (final item in raw) {
      if (item is String) {
        final parsed = tryFromString(item);
        if (parsed != null) result.add(parsed);
      }
    }
    if (result.isEmpty) return const {LedgerQueryAspect.overview};
    // 若同時包含具體面向與 overview，移除冗餘的 overview
    if (result.length > 1 && result.contains(LedgerQueryAspect.overview)) {
      result.remove(LedgerQueryAspect.overview);
    }
    return Set<LedgerQueryAspect>.unmodifiable(result);
  }
}

/// 帳本問答結構化查詢計畫 (Value Object)
///
/// 由 [LedgerQueryPlannerAgent] 產出，經 [LedgerQueryPlanValidator] 驗證後
/// 交由 [ILedgerGateway] 執行精確資料檢索。
class LedgerQueryPlan {
  final Set<LedgerQueryAspect> aspects;
  final String subjectLabel;
  final String? keyword;
  final List<String> categoryIds;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool? isExpense;

  const LedgerQueryPlan({
    required this.aspects,
    required this.subjectLabel,
    this.keyword,
    this.categoryIds = const [],
    this.startDate,
    this.endDate,
    this.isExpense,
  });

  bool get hasKeyword => keyword != null && keyword!.trim().isNotEmpty;

  /// 是否至少包含一項實質篩選條件（關鍵字、分類或時間範圍），避免無條件撈取全帳本。
  bool get hasSubstantiveFilter =>
      hasKeyword ||
      categoryIds.isNotEmpty ||
      startDate != null ||
      endDate != null;

  LedgerQueryPlan copyWith({
    Set<LedgerQueryAspect>? aspects,
    String? subjectLabel,
    String? keyword,
    bool clearKeyword = false,
    List<String>? categoryIds,
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? endDate,
    bool clearEndDate = false,
    bool? isExpense,
  }) {
    return LedgerQueryPlan(
      aspects: aspects ?? this.aspects,
      subjectLabel: subjectLabel ?? this.subjectLabel,
      keyword: clearKeyword ? null : (keyword ?? this.keyword),
      categoryIds: categoryIds ?? this.categoryIds,
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      isExpense: isExpense ?? this.isExpense,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'aspects': aspects.map((a) => a.wireName).toList(growable: false),
      'subject_label': subjectLabel,
      if (hasKeyword) 'keyword': keyword!.trim(),
      if (categoryIds.isNotEmpty) 'category_ids': categoryIds,
      if (startDate != null) 'start_date': startDate!.toIso8601String(),
      if (endDate != null) 'end_date': endDate!.toIso8601String(),
      if (isExpense != null) 'is_expense': isExpense,
    };
  }

  factory LedgerQueryPlan.fromJson(Map<String, dynamic> json) {
    final base = TransactionQueryCriteria.fromJson(json);
    final rawSubject = json['subject_label'];
    final subject = rawSubject is String && rawSubject.trim().isNotEmpty
        ? rawSubject.trim()
        : (base.keyword ?? '消費紀錄');

    return LedgerQueryPlan(
      aspects: LedgerQueryAspect.parseSet(json['aspects']),
      subjectLabel: subject,
      keyword: base.keyword,
      categoryIds: base.categoryIds,
      startDate: base.startDate,
      endDate: base.endDate,
      isExpense: base.isExpense,
    );
  }
}
