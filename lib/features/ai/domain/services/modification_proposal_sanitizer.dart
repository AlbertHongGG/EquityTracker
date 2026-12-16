import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/currency/money_input_parser.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_update.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';

/// 修改提案確定論淨化與局部更新護欄 (Domain Service)
///
/// 100% 純 Dart 安全防線：
/// 1. 強制 ID 白名單（僅接受本次查詢快照中的交易 ID）。
/// 2. 強制分類 ID 白名單（拒收不存在的幻覺分類）。
/// 3. 嚴格局部更新護欄（Untouched Field Guard）：未授權欄位強制丟棄。
/// 4. 過濾與原值相同之 No-op 異動，確保每筆提案皆具實質變更。
/// 5. 支援 Cycle B（預覽修訂循環）之剔除、覆寫、順序互換操作，零 DB 重查。
class ModificationProposalSanitizer {
  const ModificationProposalSanitizer();

  List<TransactionModificationProposal> sanitize({
    required List<RawProposalPatch> rawPatches,
    required Map<int, AITransactionSummary> matchedById,
    required Map<int, Set<ModificationField>> allowedFieldsByTxId,
    required Map<String, String> validCategoryIdToName,
  }) {
    final proposals = <TransactionModificationProposal>[];
    final seenIds = <int>{};

    for (final raw in rawPatches) {
      if (!seenIds.add(raw.transactionId)) continue;
      final before = matchedById[raw.transactionId];
      if (before == null) continue;

      final allowed = allowedFieldsByTxId[raw.transactionId] ?? const {};
      if (allowed.isEmpty) continue;

      final proposal = _buildProposal(
        before: before,
        raw: raw,
        allowed: allowed,
        validCategoryIdToName: validCategoryIdToName,
      );
      if (proposal != null) {
        proposals.add(proposal);
      }
    }

    return List<TransactionModificationProposal>.unmodifiable(proposals);
  }

  /// Cycle B：從當前鎖定提案中剔除指定交易 IDs
  List<TransactionModificationProposal> excludeByIds(
    List<TransactionModificationProposal> current,
    Set<int> excludeIds,
  ) {
    if (excludeIds.isEmpty) return current;
    return List<TransactionModificationProposal>.unmodifiable(
      current.where((p) => !excludeIds.contains(p.transactionId)),
    );
  }

  /// Cycle B：在當前鎖定提案上套用使用者微調覆寫（使用者於 Cycle B 明確要求之欄位全部開放）
  List<TransactionModificationProposal> applyOverrides({
    required List<TransactionModificationProposal> current,
    required List<RawProposalPatch> overrides,
    required Map<String, String> validCategoryIdToName,
  }) {
    if (overrides.isEmpty) return current;
    final overrideById = {for (final o in overrides) o.transactionId: o};
    final allFields = ModificationField.values.toSet();
    final updated = <TransactionModificationProposal>[];

    for (final existing in current) {
      final ov = overrideById[existing.transactionId];
      if (ov == null) {
        updated.add(existing);
        continue;
      }

      // 將現有提案與新覆寫合併，再重新對比 before 產生乾淨 Diff
      final mergedRaw = RawProposalPatch(
        transactionId: existing.transactionId,
        title: ov.title ?? existing.update.title,
        note: ov.clearNote ? null : (ov.note ?? existing.update.note),
        clearNote: ov.clearNote || (ov.note == null && existing.update.clearNote),
        amount: ov.amount ??
            (existing.update.money != null
                ? _moneyToMajorNum(existing.update.money!)
                : null),
        currencyCode: ov.currencyCode ?? existing.update.money?.currencyCode,
        categoryId: ov.categoryId ?? existing.update.categoryId,
        date: ov.date ?? existing.update.date,
      );

      final rebuilt = _buildProposal(
        before: existing.before,
        raw: mergedRaw,
        allowed: allFields,
        validCategoryIdToName: validCategoryIdToName,
      );
      if (rebuilt != null) {
        updated.add(rebuilt);
      }
    }

    return List<TransactionModificationProposal>.unmodifiable(updated);
  }

  /// Cycle B：互換兩筆提案的修改目標內容（例：「兩筆順序反過來」）
  List<TransactionModificationProposal> swapProposals({
    required List<TransactionModificationProposal> current,
    required int firstTxId,
    required int secondTxId,
    required Map<String, String> validCategoryIdToName,
  }) {
    final idxA = current.indexWhere((p) => p.transactionId == firstTxId);
    final idxB = current.indexWhere((p) => p.transactionId == secondTxId);
    if (idxA < 0 || idxB < 0 || idxA == idxB) return current;

    final propA = current[idxA];
    final propB = current[idxB];
    final allFields = ModificationField.values.toSet();

    final rawForA = _updateToRaw(propA.transactionId, propB.update);
    final rawForB = _updateToRaw(propB.transactionId, propA.update);

    final nextA = _buildProposal(
      before: propA.before,
      raw: rawForA,
      allowed: allFields,
      validCategoryIdToName: validCategoryIdToName,
    );
    final nextB = _buildProposal(
      before: propB.before,
      raw: rawForB,
      allowed: allFields,
      validCategoryIdToName: validCategoryIdToName,
    );

    final result = <TransactionModificationProposal>[];
    for (var i = 0; i < current.length; i++) {
      if (i == idxA) {
        if (nextA != null) result.add(nextA);
      } else if (i == idxB) {
        if (nextB != null) result.add(nextB);
      } else {
        result.add(current[i]);
      }
    }
    return List<TransactionModificationProposal>.unmodifiable(result);
  }

  TransactionModificationProposal? _buildProposal({
    required AITransactionSummary before,
    required RawProposalPatch raw,
    required Set<ModificationField> allowed,
    required Map<String, String> validCategoryIdToName,
  }) {
    final changed = <ModificationField>{};

    // 1. Title
    String? nextTitle;
    if (allowed.contains(ModificationField.title)) {
      final candidate = raw.title?.trim();
      if (candidate != null &&
          candidate.isNotEmpty &&
          candidate != before.title) {
        nextTitle = candidate;
        changed.add(ModificationField.title);
      }
    }

    // 2. Note
    String? nextNote;
    bool clearNote = false;
    if (allowed.contains(ModificationField.note)) {
      final beforeNote = before.note?.trim();
      if (raw.clearNote) {
        if (beforeNote != null && beforeNote.isNotEmpty) {
          clearNote = true;
          changed.add(ModificationField.note);
        }
      } else if (raw.note != null) {
        final candidate = raw.note!.trim();
        if (candidate.isNotEmpty && candidate != (beforeNote ?? '')) {
          nextNote = candidate;
          changed.add(ModificationField.note);
        }
      }
    }

    // 3. Amount / Money
    Money? nextMoney;
    if (allowed.contains(ModificationField.amount) &&
        raw.amount != null &&
        raw.amount! >= 0) {
      final rawCurrency = raw.currencyCode?.trim();
      final resolvedCurrency = (rawCurrency != null && rawCurrency.isNotEmpty)
          ? (CurrencyRegistry.tryOf(rawCurrency)?.code ??
              before.money.currencyCode)
          : before.money.currencyCode;
      final parsed = MoneyInputParser.fromMajorNum(
        raw.amount!,
        resolvedCurrency,
      );
      if (parsed != before.money) {
        nextMoney = parsed;
        changed.add(ModificationField.amount);
      }
    }

    // 4. Category
    String? nextCategoryId;
    if (allowed.contains(ModificationField.category)) {
      final candidate = raw.categoryId?.trim();
      if (candidate != null &&
          validCategoryIdToName.containsKey(candidate) &&
          candidate != before.categoryId) {
        nextCategoryId = candidate;
        changed.add(ModificationField.category);
      }
    }

    // 5. Date
    DateTime? nextDate;
    if (allowed.contains(ModificationField.date) && raw.date != null) {
      if (raw.date != before.date) {
        nextDate = raw.date;
        changed.add(ModificationField.date);
      }
    }

    if (changed.isEmpty) return null;

    final beforeCategoryName =
        validCategoryIdToName[before.categoryId] ?? before.categoryId;
    final afterCategoryName = nextCategoryId != null
        ? (validCategoryIdToName[nextCategoryId] ?? nextCategoryId)
        : beforeCategoryName;

    return TransactionModificationProposal(
      transactionId: before.id,
      before: before,
      beforeCategoryName: beforeCategoryName,
      afterCategoryName: afterCategoryName,
      update: AITransactionUpdate(
        transactionId: before.id,
        title: nextTitle,
        note: nextNote,
        clearNote: clearNote,
        money: nextMoney,
        categoryId: nextCategoryId,
        date: nextDate,
      ),
      changedFields: Set<ModificationField>.unmodifiable(changed),
    );
  }

  RawProposalPatch _updateToRaw(int targetTxId, AITransactionUpdate update) {
    return RawProposalPatch(
      transactionId: targetTxId,
      title: update.title,
      note: update.note,
      clearNote: update.clearNote,
      amount: update.money != null ? _moneyToMajorNum(update.money!) : null,
      currencyCode: update.money?.currencyCode,
      categoryId: update.categoryId,
      date: update.date,
    );
  }

  num _moneyToMajorNum(Money money) {
    final digits = CurrencyRegistry.of(money.currencyCode).minorUnitDigits;
    if (digits == 0) return money.minorUnits;
    num divisor = 1;
    for (var i = 0; i < digits; i++) {
      divisor *= 10;
    }
    return money.minorUnits / divisor;
  }
}
