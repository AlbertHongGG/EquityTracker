import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_update.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';

/// 可被 AI 修改的交易欄位枚舉
enum ModificationField { title, note, amount, category, date }

/// 單組交易欄位修改規格值物件 (Value Object)
///
/// 集中封裝所有可修改欄位與語意衍生屬性，供 [UniformModificationSpec] 與
/// [OrderedModificationItem] 組合複用，避免欄位定義與驗證邏輯重複。
class ModificationFieldChanges {
  final String? title;
  final String? note;
  final bool clearNote;
  final num? amount;
  final String? currencyCode;
  final String? categoryId;
  final DateTime? date;
  final bool needsCategoryInference;
  final String? semanticHint;

  const ModificationFieldChanges({
    this.title,
    this.note,
    this.clearNote = false,
    this.amount,
    this.currencyCode,
    this.categoryId,
    this.date,
    this.needsCategoryInference = false,
    this.semanticHint,
  });

  bool get specifiesConcreteContent =>
      (title != null && title!.trim().isNotEmpty) ||
      (note != null && note!.trim().isNotEmpty);

  bool get hasSubstantiveChange =>
      specifiesConcreteContent ||
      clearNote ||
      amount != null ||
      (categoryId != null && categoryId!.trim().isNotEmpty) ||
      date != null ||
      needsCategoryInference;

  Set<ModificationField> get explicitlyRequestedFields {
    final fields = <ModificationField>{};
    if (title != null && title!.trim().isNotEmpty) {
      fields.add(ModificationField.title);
    }
    if ((note != null && note!.trim().isNotEmpty) || clearNote) {
      fields.add(ModificationField.note);
    }
    if (amount != null) {
      fields.add(ModificationField.amount);
    }
    if ((categoryId != null && categoryId!.trim().isNotEmpty) ||
        needsCategoryInference) {
      fields.add(ModificationField.category);
    }
    if (date != null) {
      fields.add(ModificationField.date);
    }
    return fields;
  }

  /// 轉換為對應特定交易的原始提案補丁（供 0ms 確定論快路徑使用）
  RawProposalPatch toRawProposalPatch(int transactionId) {
    return RawProposalPatch(
      transactionId: transactionId,
      title: title,
      note: note,
      clearNote: clearNote,
      amount: amount,
      currencyCode: currencyCode,
      categoryId: categoryId,
      date: date,
    );
  }

  Map<String, dynamic> toPromptJson() {
    return {
      if (title != null) 'title': title,
      if (note != null) 'note': note,
      if (clearNote) 'clear_note': true,
      if (amount != null) 'amount': amount,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (categoryId != null) 'category_id': categoryId,
      if (date != null) 'date': date!.toIso8601String(),
      'needs_category_inference': needsCategoryInference,
      if (semanticHint != null) 'semantic_hint': semanticHint,
    };
  }

  ModificationFieldChanges copyWith({
    String? title,
    String? note,
    bool? clearNote,
    num? amount,
    String? currencyCode,
    String? categoryId,
    bool clearCategoryId = false,
    DateTime? date,
    bool? needsCategoryInference,
    String? semanticHint,
  }) {
    return ModificationFieldChanges(
      title: title ?? this.title,
      note: note ?? this.note,
      clearNote: clearNote ?? this.clearNote,
      amount: amount ?? this.amount,
      currencyCode: currencyCode ?? this.currencyCode,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      date: date ?? this.date,
      needsCategoryInference:
          needsCategoryInference ?? this.needsCategoryInference,
      semanticHint: semanticHint ?? this.semanticHint,
    );
  }
}

/// 單筆位置對應修改規格（對應「近兩筆分別是 A 與 B」，index 0 = 最新一筆）
class OrderedModificationItem {
  final int orderIndex;
  final ModificationFieldChanges changes;

  const OrderedModificationItem({
    required this.orderIndex,
    required this.changes,
  });

  bool get hasSubstantiveChange => changes.hasSubstantiveChange;

  OrderedModificationItem copyWith({
    int? orderIndex,
    ModificationFieldChanges? changes,
  }) {
    return OrderedModificationItem(
      orderIndex: orderIndex ?? this.orderIndex,
      changes: changes ?? this.changes,
    );
  }
}

/// 修改規格抽象基底 (Sealed Class)
sealed class ModificationEditSpec {
  const ModificationEditSpec();

  bool get hasSubstantiveChange;
}

/// 模式 A：將單一局部變更套用至所有命中之交易（例：全部改成高鐵、29元改成33元）
final class UniformModificationSpec extends ModificationEditSpec {
  final ModificationFieldChanges changes;

  const UniformModificationSpec({required this.changes});

  @override
  bool get hasSubstantiveChange => changes.hasSubstantiveChange;

  UniformModificationSpec copyWith({ModificationFieldChanges? changes}) {
    return UniformModificationSpec(changes: changes ?? this.changes);
  }
}

/// 模式 B：依最新到最舊順序逐筆對應修改（例：近兩筆分別是全聯舒跑 25 元與 50 嵐四季春 45 元）
final class OrderedModificationSpec extends ModificationEditSpec {
  final List<OrderedModificationItem> items;

  const OrderedModificationSpec({required this.items});

  @override
  bool get hasSubstantiveChange =>
      items.isNotEmpty && items.any((i) => i.hasSubstantiveChange);
}

/// 查前解析出的完整修改計畫（篩選條件 + 修改規格）
class ModificationPlan {
  final TransactionQueryCriteria criteria;
  final ModificationEditSpec? editSpec;
  final bool needsClarification;
  final String? clarificationQuestion;

  const ModificationPlan({
    required this.criteria,
    this.editSpec,
    this.needsClarification = false,
    this.clarificationQuestion,
  });
}

/// 尚未經過 Sanitizer 淨化之原始單筆修改補丁（由 Agent 2、快路徑或 Cycle B 產生）
class RawProposalPatch {
  final int transactionId;
  final String? title;
  final String? note;
  final bool clearNote;
  final num? amount;
  final String? currencyCode;
  final String? categoryId;
  final DateTime? date;

  const RawProposalPatch({
    required this.transactionId,
    this.title,
    this.note,
    this.clearNote = false,
    this.amount,
    this.currencyCode,
    this.categoryId,
    this.date,
  });
}

/// 通過所有白名單與局部更新護欄驗證之不可變修改提案（供預覽確認與完成結果卡共用）
class TransactionModificationProposal {
  final int transactionId;
  final AITransactionSummary before;
  final String beforeCategoryName;
  final String afterCategoryName;
  final AITransactionUpdate update;
  final Set<ModificationField> changedFields;

  const TransactionModificationProposal({
    required this.transactionId,
    required this.before,
    required this.beforeCategoryName,
    required this.afterCategoryName,
    required this.update,
    required this.changedFields,
  });

  String get afterTitle => update.title ?? before.title;

  String? get afterNote =>
      update.clearNote ? null : (update.note ?? before.note);

  Money get afterMoney => update.money ?? before.money;

  String get afterCategoryId => update.categoryId ?? before.categoryId;

  DateTime get afterDate => update.date ?? before.date;
}
