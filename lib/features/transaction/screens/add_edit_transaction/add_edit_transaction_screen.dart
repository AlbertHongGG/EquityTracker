import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/currency/currency_usage_scope.dart';
import 'package:equity_tracker/core/notifications/providers/notification_providers.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/widgets/calculator_pad.dart';
import 'package:equity_tracker/core/widgets/currency_picker_sheet.dart';
import 'package:equity_tracker/core/widgets/inline_delete_button.dart';
import 'package:equity_tracker/core/widgets/pickers/premium_calendar_picker.dart';
import 'package:equity_tracker/core/widgets/segmented_type_tab.dart';
import 'package:equity_tracker/features/category/providers/category_notifier.dart';
import 'package:equity_tracker/features/category/widgets/common/category_grid.dart';
import 'package:equity_tracker/features/transaction/controllers/add_edit_transaction_controller.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/transaction_date_selector.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/transaction_header.dart';
import 'package:equity_tracker/features/transaction/widgets/form/save_button_status.dart';
import 'package:equity_tracker/features/transaction/widgets/form/transaction_details_bottom_sheet.dart';
import 'package:equity_tracker/features/transaction/widgets/form/transaction_footer.dart';

class AddEditTransactionScreen extends ConsumerStatefulWidget {
  final TransactionModel? transaction;
  final DateTime? initialDate;

  const AddEditTransactionScreen({
    super.key,
    this.transaction,
    this.initialDate,
  });

  @override
  ConsumerState<AddEditTransactionScreen> createState() =>
      _AddEditTransactionScreenState();
}

class _AddEditTransactionScreenState
    extends ConsumerState<AddEditTransactionScreen> {
  late TextEditingController _amountController;
  late TextEditingController _titleController;

  final FocusNode _titleFocusNode = FocusNode();
  final ScrollController _suggestionsScrollController = ScrollController();

  SaveButtonStatus _saveStatus = SaveButtonStatus.idle;

  @override
  void initState() {
    super.initState();
    final t = widget.transaction;

    _amountController = TextEditingController(
      text: t != null ? CurrencyFormatter.toEditableText(t.money) : '',
    );
    _titleController = TextEditingController(text: t?.title ?? '');

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(addEditTransactionControllerProvider.notifier)
          .init(widget.transaction, widget.initialDate);
      if (widget.transaction == null) {
        Future.delayed(const Duration(milliseconds: 350), () {
          if (mounted) _showCalculatorSheet();
        });
      }
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _titleController.dispose();
    _titleFocusNode.dispose();
    _suggestionsScrollController.dispose();
    super.dispose();
  }

  void _showCalculatorSheet() {
    final currencyCode =
        ref.read(addEditTransactionControllerProvider).currencyCode;
    final digits = CurrencyRegistry.of(currencyCode).minorUnitDigits;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      clipBehavior: Clip.hardEdge,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return CalculatorPad(
              value: _amountController.text,
              minorUnitDigits: digits,
              onChanged: (val) {
                setState(() {
                  _amountController.text = val;
                });
                setSheetState(() {});
              },
              onSubmit: () {
                Navigator.pop(context);
                _titleFocusNode.requestFocus();
              },
            );
          },
        );
      },
    );
  }

  Future<void> _pickCurrency() async {
    FocusScope.of(context).unfocus();
    final currentCode =
        ref.read(addEditTransactionControllerProvider).currencyCode;
    final currencies = await loadRankedCurrencies(
      ref,
      CurrencyUsageScope.bookkeeping,
      ensureCode: currentCode,
    );
    if (!mounted) return;
    final picked = await CurrencyPickerSheet.show(
      context,
      currencies: currencies,
      selectedCode: currentCode,
    );
    if (picked != null && mounted) {
      if (picked.minorUnitDigits == 0 && _amountController.text.contains('.')) {
        _amountController.text = _amountController.text.split('.').first;
      }
      ref
          .read(addEditTransactionControllerProvider.notifier)
          .updateCurrency(picked.code);
      setState(() {});
    }
  }

  Future<void> _openDetailsSheet() async {
    FocusScope.of(context).unfocus();
    final currentDraft =
        ref.read(addEditTransactionControllerProvider).detailsDraft;
    final updatedDraft = await TransactionDetailsBottomSheet.show(
      context: context,
      initialDraft: currentDraft,
    );
    if (updatedDraft != null && mounted) {
      ref
          .read(addEditTransactionControllerProvider.notifier)
          .updateExtraDetails(updatedDraft);
    }
  }

  Future<void> _saveTransaction() async {
    if (_saveStatus == SaveButtonStatus.saving ||
        _saveStatus == SaveButtonStatus.success) {
      return;
    }
    setState(() => _saveStatus = SaveButtonStatus.saving);

    final success = await ref
        .read(addEditTransactionControllerProvider.notifier)
        .saveTransaction(
          titleText: _titleController.text,
          amountText: _amountController.text,
        );

    if (!mounted) return;

    if (success) {
      setState(() => _saveStatus = SaveButtonStatus.success);
      await Future.delayed(const Duration(milliseconds: 360));
      if (!mounted) return;
      ref.read(inAppNotificationServiceProvider).showSuccess('Transaction saved');
      Navigator.pop(context);
    } else {
      setState(() => _saveStatus = SaveButtonStatus.error);
      final error = ref.read(addEditTransactionControllerProvider).error;
      if (error != null) {
        ref.read(inAppNotificationServiceProvider).showError(error);
      }
      await Future.delayed(const Duration(milliseconds: 350));
      if (mounted) {
        setState(() => _saveStatus = SaveButtonStatus.idle);
      }
    }
  }

  void _deleteTransaction() async {
    await ref
        .read(addEditTransactionControllerProvider.notifier)
        .deleteTransaction();
    if (mounted) {
      ref
          .read(inAppNotificationServiceProvider)
          .showSuccess('Transaction deleted');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(addEditTransactionControllerProvider);
    final controller = ref.read(addEditTransactionControllerProvider.notifier);

    final categoriesAsync = ref.watch(categoryListProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgColor = isDark ? AppColors.backgroundDark : AppColors.backgroundLight;
    final surfaceColor = isDark ? AppColors.surfaceDark : Colors.white;
    final txtColor = isDark ? Colors.white : Colors.black;

    return Scaffold(
      backgroundColor: bgColor,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (widget.transaction != null)
                      InlineDeleteButton(onDelete: _deleteTransaction)
                    else
                      const SizedBox(height: 40),
                  ],
                ),
              ),
              TransactionHeader(
                type: state.type,
                currencyCode: state.currencyCode,
                amountController: _amountController,
                titleController: _titleController,
                titleFocusNode: _titleFocusNode,
                suggestionsScrollController: _suggestionsScrollController,
                onAmountTap: _showCalculatorSheet,
                onCurrencyTap: _pickCurrency,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(30)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, -5),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      TransactionDateSelector(
                        date: state.date,
                        onPreviousDay: () => controller.updateDate(
                          state.date.subtract(const Duration(days: 1)),
                        ),
                        onNextDay: () => controller.updateDate(
                          state.date.add(const Duration(days: 1)),
                        ),
                        onPickDate: () async {
                          final pickedDate = await showPremiumCalendarPicker(
                            context: context,
                            initialDate: state.date,
                          );
                          if (pickedDate != null) {
                            controller.updateDate(
                              DateTime(
                                pickedDate.year,
                                pickedDate.month,
                                pickedDate.day,
                                state.date.hour,
                                state.date.minute,
                                state.date.second,
                              ),
                            );
                          }
                        },
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Row(
                          children: [
                            Expanded(
                              child: SegmentedTypeTab(
                                selectedType: state.type,
                                onChanged: controller.updateType,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              decoration: BoxDecoration(
                                color:
                                    isDark ? Colors.black26 : Colors.grey[200],
                                shape: BoxShape.circle,
                              ),
                              child: IconButton(
                                onPressed: () =>
                                    context.push('/manage-categories'),
                                icon: const Icon(
                                  Icons.settings_outlined,
                                  size: 20,
                                ),
                                color: txtColor,
                                tooltip: 'Manage Categories',
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: categoriesAsync.when(
                                data: (categories) {
                                  final filtered = categories
                                      .where((c) =>
                                          c.type == state.type && c.isEnabled)
                                      .toList();

                                  if (state.categoryId == null &&
                                      filtered.isNotEmpty) {
                                    final defaultCat = filtered.firstWhere(
                                      (c) => c.name == '伙食',
                                      orElse: () => filtered.first,
                                    );
                                    Future.microtask(() {
                                      if (mounted && state.categoryId == null) {
                                        controller
                                            .updateCategory(defaultCat.id);
                                      }
                                    });
                                  }

                                  if (filtered.isEmpty) {
                                    return const Center(
                                      child: Text(
                                        'No Categories',
                                        style: TextStyle(color: Colors.grey),
                                      ),
                                    );
                                  }
                                  return SingleChildScrollView(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      16,
                                      96,
                                    ),
                                    child: CategoryGrid(
                                      categories: filtered,
                                      selectedCategoryId: state.categoryId,
                                      onSelected: controller.updateCategory,
                                    ),
                                  );
                                },
                                loading: () => const Center(
                                  child: CircularProgressIndicator(),
                                ),
                                error: (_, _) =>
                                    const Center(child: Text('Error')),
                              ),
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: 84,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        surfaceColor.withValues(alpha: 0.0),
                                        surfaceColor.withValues(alpha: 0.85),
                                        surfaceColor,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 24,
                              right: 24,
                              bottom: 16,
                              child: TransactionFooter(
                                saveStatus: _saveStatus,
                                onDetailsTap: _openDetailsSheet,
                                onSave: _saveTransaction,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
