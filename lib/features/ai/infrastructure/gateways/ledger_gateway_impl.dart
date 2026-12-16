import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/money_input_parser.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_merchant_info.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_update.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_query_criteria.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ledger_gateway.dart';
import 'package:equity_tracker/features/category/data/category_repository.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_patch.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';

/// 領域帳本防腐閘道實作 (LedgerGatewayImpl)
class LedgerGatewayImpl implements ILedgerGateway {
  final CategoryRepository _categoryRepo;
  final TransactionRepository _transactionRepo;
  final bool Function() _isNotionSyncEnabled;
  final void Function() _scheduleNotionPush;
  final void Function() _onTransactionsChanged;
  final String Function() _defaultCurrencyCode;

  LedgerGatewayImpl({
    required CategoryRepository categoryRepo,
    required TransactionRepository transactionRepo,
    required bool Function() isNotionSyncEnabled,
    required void Function() scheduleNotionPush,
    required void Function() onTransactionsChanged,
    String Function()? defaultCurrencyCode,
  })  : _categoryRepo = categoryRepo,
        _transactionRepo = transactionRepo,
        _isNotionSyncEnabled = isNotionSyncEnabled,
        _scheduleNotionPush = scheduleNotionPush,
        _onTransactionsChanged = onTransactionsChanged,
        _defaultCurrencyCode =
            defaultCurrencyCode ?? (() => CurrencyRegistry.defaultPrimaryCode);

  @override
  Future<List<AICategoryRef>> getActiveCategories({bool? isExpense}) async {
    final categories = await _categoryRepo.getCategories();
    return categories
        .where((c) => c.isEnabled)
        .where(
          (c) =>
              isExpense == null ||
              (isExpense
                  ? c.type == TransactionType.expense
                  : c.type == TransactionType.income),
        )
        .map(
          (c) => AICategoryRef(
            id: c.id,
            name: c.name,
            isExpense: c.type == TransactionType.expense,
          ),
        )
        .toList();
  }

  @override
  Future<AICategoryRef?> findCategoryByName(
    String name, {
    bool? isExpense,
  }) async {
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
      money: t.money,
      categoryId: t.categoryId ?? '',
      date: t.date,
      merchantInfo: AIMerchantInfo(
        name: t.merchantInfo.name,
        taxId: t.merchantInfo.taxId,
        address: t.merchantInfo.address,
      ),
    );
  }

  @override
  Future<List<AITransactionSummary>> queryTransactions(
    TransactionQueryCriteria criteria,
  ) async {
    if (!criteria.hasSubstantiveFilter) {
      return const [];
    }

    final TransactionType? type = criteria.isExpense == null
        ? null
        : (criteria.isExpense!
            ? TransactionType.expense
            : TransactionType.income);

    final effectiveCurrency = criteria.currencyCode ?? _defaultCurrencyCode();
    final int? minAmountMinor = criteria.minAmount != null
        ? MoneyInputParser.fromMajorNum(
            criteria.minAmount!,
            effectiveCurrency,
          ).minorUnits
        : null;
    final int? maxAmountMinor = criteria.maxAmount != null
        ? MoneyInputParser.fromMajorNum(
            criteria.maxAmount!,
            effectiveCurrency,
          ).minorUnits
        : null;

    final txs = await _transactionRepo.queryTransactions(
      startDate: criteria.startDate,
      endDate: criteria.endDate,
      categoryIds: criteria.categoryIds,
      currencyCode: criteria.currencyCode,
      minAmountMinor: minAmountMinor,
      maxAmountMinor: maxAmountMinor,
      keyword: criteria.keyword,
      type: type,
      excludeExchange: true,
      limit: criteria.limit,
    );

    return txs.where((t) => t.id != null).map(_toSummary).toList();
  }

  @override
  Future<List<AITransactionSummary>> queryTransactionsForAnalysis(
    LedgerQueryPlan plan, {
    int limit = 2000,
  }) async {
    if (!plan.hasSubstantiveFilter) {
      return const [];
    }

    final TransactionType? type = plan.isExpense == null
        ? null
        : (plan.isExpense!
            ? TransactionType.expense
            : TransactionType.income);

    final txs = await _transactionRepo.queryTransactions(
      startDate: plan.startDate,
      endDate: plan.endDate,
      categoryIds: plan.categoryIds,
      keyword: plan.keyword,
      type: type,
      excludeExchange: true,
      limit: limit,
    );

    return txs.where((t) => t.id != null).map(_toSummary).toList();
  }

  @override
  Future<List<AITransactionViewItem>> createTransactions(
    List<AITransactionDraft> drafts,
  ) async {
    final modelsToInsert = <TransactionModel>[];
    final now = DateTime.now();
    final fallbackCurrency = _defaultCurrencyCode();

    for (final draft in drafts) {
      DateTime txDate = now;
      if (draft.date != null && draft.date!.isNotEmpty) {
        txDate = DateTime.tryParse(draft.date!) ?? now;
      }

      if (draft.isExchange &&
          draft.fromAmount != null &&
          draft.toAmount != null &&
          draft.fromCurrency != null &&
          draft.toCurrency != null) {
        final fromCode = CurrencyRegistry.tryOf(draft.fromCurrency)?.code;
        final toCode = CurrencyRegistry.tryOf(draft.toCurrency)?.code;
        if (fromCode != null && toCode != null && fromCode != toCode) {
          final spent = MoneyInputParser.fromMajorNum(draft.fromAmount!, fromCode);
          final received = MoneyInputParser.fromMajorNum(draft.toAmount!, toCode);
          if (spent.isPositive && received.isPositive) {
            modelsToInsert.add(
              TransactionModel.exchange(
                title: draft.item,
                spent: spent,
                received: received,
                date: txDate,
                createdAt: now,
              ),
            );
          }
        }
        continue;
      }

      if (draft.price == null || draft.item == null) continue;

      final resolvedCode =
          CurrencyRegistry.tryOf(draft.currency)?.code ?? fallbackCurrency;
      final money = MoneyInputParser.fromMajorNum(draft.price!, resolvedCode);
      if (money.isNegative) continue;

      final title = (draft.store != null && draft.store!.isNotEmpty)
          ? draft.store!
          : draft.item!;
      final note = draft.item!;
      final catId = draft.categoryId ?? 'other';

      modelsToInsert.add(
        draft.isExpense
            ? TransactionModel.expense(
                title: title,
                money: money,
                categoryId: catId,
                date: txDate,
                createdAt: now,
                note: note,
              )
            : TransactionModel.income(
                title: title,
                money: money,
                categoryId: catId,
                date: txDate,
                createdAt: now,
                note: note,
              ),
      );
    }

    if (modelsToInsert.isEmpty) return const [];

    final isNotionEnabled = _isNotionSyncEnabled();
    final savedTransactions = await _transactionRepo.batchInsertTransactions(
      modelsToInsert,
      isNotionSyncEnabled: isNotionEnabled,
    );

    if (isNotionEnabled) {
      _scheduleNotionPush();
    }
    _onTransactionsChanged();

    return savedTransactions
        .map(
          (saved) => AITransactionViewItem(
            id: saved.id,
            title: saved.title ?? '',
            note: saved.note,
            money: saved.money,
            exchangeReceivedMoney: saved.exchangeDetail?.received,
            categoryId: saved.categoryId,
            date: saved.date,
            type: saved.type,
          ),
        )
        .toList();
  }

  @override
  Future<void> batchUpdateCategories(
    Map<int, String> txIdToNewCategoryId,
  ) async {
    if (txIdToNewCategoryId.isEmpty) return;

    final isNotionEnabled = _isNotionSyncEnabled();
    await _transactionRepo.batchUpdateTransactionsCategory(
      txIdToNewCategoryId,
      markPendingSync: isNotionEnabled,
    );

    if (isNotionEnabled) {
      _scheduleNotionPush();
    }
    _onTransactionsChanged();
  }

  @override
  Future<void> batchUpdateTitles(Map<int, String> txIdToNewTitle) async {
    if (txIdToNewTitle.isEmpty) return;

    final isNotionEnabled = _isNotionSyncEnabled();
    await _transactionRepo.batchUpdateTransactionsTitle(
      txIdToNewTitle,
      markPendingSync: isNotionEnabled,
    );

    if (isNotionEnabled) {
      _scheduleNotionPush();
    }
    _onTransactionsChanged();
  }

  @override
  Future<void> batchUpdateTransactions(
    List<AITransactionUpdate> updates,
  ) async {
    final patches = updates
        .where((u) => u.hasChanges)
        .map(
          (u) => TransactionPatch(
            transactionId: u.transactionId,
            title: u.title,
            note: u.note,
            clearNote: u.clearNote,
            money: u.money,
            categoryId: u.categoryId,
            date: u.date,
          ),
        )
        .toList(growable: false);

    if (patches.isEmpty) return;

    final isNotionEnabled = _isNotionSyncEnabled();
    await _transactionRepo.batchUpdateTransactions(
      patches,
      markPendingSync: isNotionEnabled,
    );

    if (isNotionEnabled) {
      _scheduleNotionPush();
    }
    _onTransactionsChanged();
  }

  @override
  Future<void> batchDeleteTransactions(List<int> transactionIds) async {
    if (transactionIds.isEmpty) return;

    final isNotionEnabled = _isNotionSyncEnabled();
    await _transactionRepo.batchDeleteTransactions(
      transactionIds,
      isNotionSyncEnabled: isNotionEnabled,
    );

    if (isNotionEnabled) {
      _scheduleNotionPush();
    }
    _onTransactionsChanged();
  }
}
