import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_match_group.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';

/// 帳本命中交易分群器與消歧義閘門 (Pure Domain Service)
///
/// 將檢索到的交易依正規化品項／店家標籤分群，並決定是否需要啟動
/// [LedgerDisambiguationAgent] 審查異質歧義。
class LedgerMatchGrouper {
  const LedgerMatchGrouper();

  /// 建立單筆交易的正規化分群鍵與顯示名稱
  static String resolveDisplayLabel(AITransactionSummary tx) {
    final title = tx.title.trim();
    final note = tx.note?.trim() ?? '';

    if (title.isEmpty && note.isEmpty) {
      return '未命名項目';
    }
    if (title.isEmpty) {
      return note;
    }
    if (note.isEmpty || note.toLowerCase() == title.toLowerCase()) {
      return title;
    }
    // 若備註與標題不同，合併呈現（例如「清心 - 翡翠紅茶」與「清心 - 紅茶拿鐵」能分開）
    return '$title（$note）';
  }

  /// 依分群結果建立不可變 [LedgerMatchGroup] 清單（按筆數降冪、最新日期降冪）
  List<LedgerMatchGroup> group(
    List<AITransactionSummary> transactions, {
    List<AICategoryRef> categories = const [],
  }) {
    if (transactions.isEmpty) return const [];

    final categoryNameById = {
      for (final c in categories) c.id: c.name,
    };

    final buckets = <String, _GroupBucket>{};
    for (final tx in transactions) {
      final display = resolveDisplayLabel(tx);
      final key = display.toLowerCase();
      final bucket = buckets.putIfAbsent(
        key,
        () => _GroupBucket(displayLabel: display, latestDate: tx.date),
      );
      bucket.transactionIds.add(tx.id);
      if (tx.date.isAfter(bucket.latestDate)) {
        bucket.latestDate = tx.date;
      }
      final catName = categoryNameById[tx.categoryId];
      if (catName != null && catName.isNotEmpty) {
        bucket.categoryNames.add(catName);
      }
    }

    final sortedBuckets = buckets.values.toList()
      ..sort((a, b) {
        final countCmp = b.transactionIds.length.compareTo(a.transactionIds.length);
        if (countCmp != 0) return countCmp;
        return b.latestDate.compareTo(a.latestDate);
      });

    return List<LedgerMatchGroup>.generate(sortedBuckets.length, (index) {
      final b = sortedBuckets[index];
      return LedgerMatchGroup(
        groupId: 'g$index',
        displayLabel: b.displayLabel,
        categoryNames: b.categoryNames.toList(growable: false),
        count: b.transactionIds.length,
        latestDate: b.latestDate,
        transactionIds: List<int>.unmodifiable(b.transactionIds),
      );
    }, growable: false);
  }

  /// 確定性閘門：僅在「包含關鍵字查詢」且「命中至少 2 組不同品項」時觸發查後消歧義。
  bool shouldDisambiguate(
    LedgerQueryPlan plan,
    List<LedgerMatchGroup> groups,
  ) {
    return plan.hasKeyword && groups.length >= 2;
  }
}

class _GroupBucket {
  final String displayLabel;
  DateTime latestDate;
  final Set<String> categoryNames = <String>{};
  final List<int> transactionIds = <int>[];

  _GroupBucket({
    required this.displayLabel,
    required this.latestDate,
  });
}
