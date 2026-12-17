import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';

/// 決定論重複交易偵測結果 (Immutable Value Object)
class DuplicateDetectionResult {
  /// 每個重複群組被保留之正本（依 id 最小者優先保留）
  final List<AITransactionSummary> keptOriginals;

  /// 所有重複群組中應被刪除之多餘副本（依原輸入順序排列，便於預覽閱讀）
  final List<AITransactionSummary> duplicatesToDelete;

  /// 偵測到包含 2 筆以上重複的群組數量
  final int duplicateGroupCount;

  const DuplicateDetectionResult({
    required this.keptOriginals,
    required this.duplicatesToDelete,
    required this.duplicateGroupCount,
  });

  bool get hasDuplicates => duplicatesToDelete.isNotEmpty;
}

/// 純 Dart 決定論重複交易偵測引擎 (Domain Service)
///
/// 零 LLM 參與、零幻覺：
/// 1. 以「日曆日 + 金額與幣別 + 規範化標題 + 規範化備註」作為複合指紋分組。
///    納入備註可防止同店同日購買「不同品項但剛好同價」的紀錄被誤判重複。
/// 2. 每一重複群組依 `id ASC` 保留最早寫入的 1 筆正本，僅將其餘副本列入待刪除清單。
class DuplicateTransactionDetector {
  static final RegExp _multiWhitespace = RegExp(r'\s+');

  const DuplicateTransactionDetector();

  DuplicateDetectionResult detect(List<AITransactionSummary> items) {
    if (items.length < 2) {
      return const DuplicateDetectionResult(
        keptOriginals: [],
        duplicatesToDelete: [],
        duplicateGroupCount: 0,
      );
    }

    final groups = <String, List<AITransactionSummary>>{};
    for (final item in items) {
      final key = _fingerprint(item);
      groups.putIfAbsent(key, () => <AITransactionSummary>[]).add(item);
    }

    final keptOriginals = <AITransactionSummary>[];
    final duplicateIds = <int>{};
    var duplicateGroupCount = 0;

    for (final group in groups.values) {
      if (group.length < 2) continue;
      duplicateGroupCount++;

      // 依 id ASC 排序：保留最早建立之正本，其餘皆視為多餘副本
      final sortedById = List<AITransactionSummary>.from(group)
        ..sort((a, b) => a.id.compareTo(b.id));
      keptOriginals.add(sortedById.first);
      for (var i = 1; i < sortedById.length; i++) {
        duplicateIds.add(sortedById[i].id);
      }
    }

    // 依原始清單順序輸出待刪副本（維持時間降冪與可預測預覽順序）
    final duplicatesToDelete = items
        .where((item) => duplicateIds.contains(item.id))
        .toList(growable: false);

    return DuplicateDetectionResult(
      keptOriginals: List<AITransactionSummary>.unmodifiable(keptOriginals),
      duplicatesToDelete:
          List<AITransactionSummary>.unmodifiable(duplicatesToDelete),
      duplicateGroupCount: duplicateGroupCount,
    );
  }

  static String _fingerprint(AITransactionSummary item) {
    final day =
        '${item.date.year.toString().padLeft(4, '0')}-${item.date.month.toString().padLeft(2, '0')}-${item.date.day.toString().padLeft(2, '0')}';
    final normalizedTitle = _normalizeText(item.title);
    final normalizedNote = _normalizeText(item.note ?? '');
    return '$day|${item.money.currencyCode}|${item.money.minorUnits}|$normalizedTitle|$normalizedNote';
  }

  static String _normalizeText(String raw) {
    return raw.trim().toLowerCase().replaceAll(_multiWhitespace, ' ');
  }
}
