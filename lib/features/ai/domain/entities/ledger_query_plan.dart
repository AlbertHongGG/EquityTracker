import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';

/// 帳本問答的問題類型
enum LedgerQuestionType {
  firstOccurrence('first_occurrence'),
  lastOccurrence('last_occurrence'),
  frequency('frequency'),
  spendingSummary('spending_summary'),
  ranking('ranking'),
  generalLookup('general_lookup');

  final String wireName;

  const LedgerQuestionType(this.wireName);

  static LedgerQuestionType fromString(String? raw) {
    if (raw == null) return LedgerQuestionType.generalLookup;
    final normalized = raw.trim().toLowerCase();
    for (final value in LedgerQuestionType.values) {
      if (value.wireName == normalized) return value;
    }
    return LedgerQuestionType.generalLookup;
  }
}

/// 帳本問答結構化查詢計畫 (Value Object)
///
/// 由 [LedgerQueryPlannerAgent] 產出，經 [LedgerQueryPlanValidator] 驗證後
/// 交由 [ILedgerGateway] 執行精確資料檢索。
class LedgerQueryPlan {
  final LedgerQuestionType questionType;
  final String subjectLabel;
  final String? keyword;
  final List<String> categoryIds;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool? isExpense;

  const LedgerQueryPlan({
    required this.questionType,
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
    LedgerQuestionType? questionType,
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
      questionType: questionType ?? this.questionType,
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
      'question_type': questionType.wireName,
      'subject_label': subjectLabel,
      if (hasKeyword) 'keyword': keyword!.trim(),
      if (categoryIds.isNotEmpty) 'category_ids': categoryIds,
      if (startDate != null) 'start_date': startDate!.toIso8601String(),
      if (endDate != null) 'end_date': endDate!.toIso8601String(),
      if (isExpense != null) 'is_expense': isExpense,
    };
  }

  factory LedgerQueryPlan.fromJson(Map<String, dynamic> json) {
    // 借用 TransactionQueryCriteria 的標準日期、分類與布林解析邏輯
    final base = TransactionQueryCriteria.fromJson(json);
    final rawSubject = json['subject_label'];
    final subject = rawSubject is String && rawSubject.trim().isNotEmpty
        ? rawSubject.trim()
        : (base.keyword ?? '消費紀錄');

    return LedgerQueryPlan(
      questionType: LedgerQuestionType.fromString(
        json['question_type'] as String?,
      ),
      subjectLabel: subject,
      keyword: base.keyword,
      categoryIds: base.categoryIds,
      startDate: base.startDate,
      endDate: base.endDate,
      isExpense: base.isExpense,
    );
  }
}
