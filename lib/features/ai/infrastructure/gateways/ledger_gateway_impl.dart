import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/category/data/category_repository.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_merchant_info.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';

/// 領域帳本防腐閘道實作 (LedgerGatewayImpl)
///
/// 遵循 Clean Architecture 與依賴注入 (DI) 原則：
/// 1. 不持有任何狀態管理框架內部的 Ref 或 UI Notifier，為純粹的領域適配器。
/// 2. 所有批次寫入皆走 Repository 單一 ACID 事務，完成後統一觸發一次 Notion 排程推播與 UI 刷新。
class LedgerGatewayImpl implements ILedgerGateway {
  final CategoryRepository _categoryRepo;
  final TransactionRepository _transactionRepo;
  final bool Function() _isNotionSyncEnabled;
  final void Function() _scheduleNotionPush;
  final void Function() _onTransactionsChanged;

  LedgerGatewayImpl({
    required CategoryRepository categoryRepo,
    required TransactionRepository transactionRepo,
    required bool Function() isNotionSyncEnabled,
    required void Function() scheduleNotionPush,
    required void Function() onTransactionsChanged,
  })  : _categoryRepo = categoryRepo,
        _transactionRepo = transactionRepo,
        _isNotionSyncEnabled = isNotionSyncEnabled,
        _scheduleNotionPush = scheduleNotionPush,
        _onTransactionsChanged = onTransactionsChanged;

  @override
  Future<List<AICategoryRef>> getActiveCategories({bool? isExpense}) async {
    final categories = await _categoryRepo.getCategories();
    return categories
        .where((c) => c.isEnabled)
        .where((c) => isExpense == null || (isExpense ? c.type == TransactionType.expense : c.type == TransactionType.income))
        .map((c) => AICategoryRef(
              id: c.id,
              name: c.name,
              isExpense: c.type == TransactionType.expense,
            ))
        .toList();
  }

  @override
  Future<AICategoryRef?> findCategoryByName(String name, {bool? isExpense}) async {
    final categories = await getActiveCategories(isExpense: isExpense);
    final target = name.trim().toLowerCase();
    for (final c in categories) {
      if (c.name.trim().toLowerCase() == target) {
        return c;
      }
    }
    return null;
  }

  AITransactionSummary _toSummary(TransactionModel t) {
    return AITransactionSummary(
      id: t.id!,
      title: t.title ?? '',
      note: t.note,
      amount: t.amount,
      categoryId: t.categoryId,
      date: t.date,
      merchantInfo: AIMerchantInfo(
        name: t.merchantInfo.name,
        taxId: t.merchantInfo.taxId,
        address: t.merchantInfo.address,
      ),
    );
  }

  @override
  Future<List<AITransactionSummary>> getTransactionsByCategoryId(String categoryId) async {
    final txs = await _transactionRepo.getTransactionsByCategoryId(categoryId);
    return txs.where((t) => t.id != null).map(_toSummary).toList();
  }

  @override
  Future<List<AITransactionSummary>> queryTransactions(
    TransactionQueryCriteria criteria,
  ) async {
    // 結構防呆：拒絕無實質範圍條件（或僅有 isExpense 單一布林）的全表查詢
    if (!criteria.hasSubstantiveFilter) {
      return const [];
    }

    final TransactionType? type = criteria.isExpense == null
        ? null
        : (criteria.isExpense! ? TransactionType.expense : TransactionType.income);

    final txs = await _transactionRepo.queryTransactions(
      startDate: criteria.startDate,
      endDate: criteria.endDate,
      categoryIds: criteria.categoryIds,
      minAmount: criteria.minAmount,
      maxAmount: criteria.maxAmount,
      keyword: criteria.keyword,
      type: type,
    );

    return txs.where((t) => t.id != null).map(_toSummary).toList();
  }

  @override
  Future<List<AITransactionViewItem>> createTransactions(List<AITransactionDraft> drafts) async {
    final modelsToInsert = <TransactionModel>[];
    final now = DateTime.now();

    for (final draft in drafts) {
      if (draft.price == null || draft.item == null) continue;

      final title = (draft.store != null && draft.store!.isNotEmpty)
          ? draft.store!
          : draft.item!;
      final note = draft.item!;

      DateTime txDate = now;
      if (draft.date != null && draft.date!.isNotEmpty) {
        txDate = DateTime.tryParse(draft.date!) ?? now;
      }

      modelsToInsert.add(TransactionModel(
        title: title,
        amount: draft.price!,
        categoryId: draft.categoryId ?? 'other',
        type: draft.isExpense ? TransactionType.expense : TransactionType.income,
        date: txDate,
        createdAt: now,
        note: note,
      ));
    }

    if (modelsToInsert.isEmpty) return const [];

    final isNotionEnabled = _isNotionSyncEnabled();

    // 1. 單一 ACID 事務批次寫入全部帳務
    final savedTransactions = await _transactionRepo.batchInsertTransactions(
      modelsToInsert,
      isNotionSyncEnabled: isNotionEnabled,
    );

    // 2. 若有開啟 Notion 同步，統一排程一次序列化推播
    if (isNotionEnabled) {
      _scheduleNotionPush();
    }

    // 3. 統一刷新一次 UI 快取
    _onTransactionsChanged();

    return savedTransactions
        .map((saved) => AITransactionViewItem(
              id: saved.id,
              title: saved.title ?? '',
              note: saved.note,
              amount: saved.amount,
              categoryId: saved.categoryId,
              date: saved.date,
              isExpense: saved.type == TransactionType.expense,
            ))
        .toList();
  }

  @override
  Future<void> batchUpdateCategories(Map<int, String> txIdToNewCategoryId) async {
    if (txIdToNewCategoryId.isEmpty) return;

    final isNotionEnabled = _isNotionSyncEnabled();

    // 1. 執行 SQLite 原子批次更新
    await _transactionRepo.batchUpdateTransactionsCategory(
      txIdToNewCategoryId,
      markPendingSync: isNotionEnabled,
    );

    // 2. 若有開啟 Notion 同步，統一排程一次序列化推播
    if (isNotionEnabled) {
      _scheduleNotionPush();
    }

    // 3. 刷新交易列表快取，確保所有 UI (如首頁/趨勢/清單) 同步呈現最新分類
    _onTransactionsChanged();
  }

  @override
  Future<void> batchUpdateTitles(Map<int, String> txIdToNewTitle) async {
    if (txIdToNewTitle.isEmpty) return;

    final isNotionEnabled = _isNotionSyncEnabled();

    // 1. 執行 SQLite Batch 批次更新標題
    await _transactionRepo.batchUpdateTransactionsTitle(
      txIdToNewTitle,
      markPendingSync: isNotionEnabled,
    );

    // 2. 若有開啟 Notion 同步，統一排程一次序列化推播
    if (isNotionEnabled) {
      _scheduleNotionPush();
    }

    // 3. 刷新交易列表快取，確保所有 UI 同步呈現最新店名
    _onTransactionsChanged();
  }

  @override
  Future<void> batchDeleteTransactions(List<int> transactionIds) async {
    if (transactionIds.isEmpty) return;

    final isNotionEnabled = _isNotionSyncEnabled();

    // 1. 執行原子性批次刪除（依 Notion 同步設定自動分流軟刪除與硬刪除）
    await _transactionRepo.batchDeleteTransactions(
      transactionIds,
      isNotionSyncEnabled: isNotionEnabled,
    );

    // 2. 若有開啟 Notion 同步，統一排程一次序列化推播
    if (isNotionEnabled) {
      _scheduleNotionPush();
    }

    // 3. 刷新交易列表快取，確保所有 UI 同步移除已刪除項目
    _onTransactionsChanged();
  }
}
