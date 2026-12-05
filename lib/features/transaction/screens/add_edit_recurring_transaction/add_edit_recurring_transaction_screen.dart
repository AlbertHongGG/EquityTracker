import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/currency/currency_usage_scope.dart';
import 'package:equity_tracker/core/enums/frequency.dart';
import 'package:equity_tracker/core/notifications/providers/notification_providers.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/widgets/calculator_pad.dart';
import 'package:equity_tracker/core/widgets/currency_picker_sheet.dart';
import 'package:equity_tracker/core/widgets/inline_delete_button.dart';
import 'package:equity_tracker/core/widgets/pickers/date_time_wheel_picker.dart';
import 'package:equity_tracker/core/widgets/pickers/premium_calendar_picker.dart';
import 'package:equity_tracker/core/widgets/pickers/string_wheel_picker.dart';
import 'package:equity_tracker/core/widgets/segmented_type_tab.dart';
import 'package:equity_tracker/features/category/providers/category_notifier.dart';
import 'package:equity_tracker/features/category/widgets/common/category_grid.dart';
import 'package:equity_tracker/features/transaction/controllers/add_edit_recurring_transaction_controller.dart';
import 'package:equity_tracker/features/transaction/data/recurring_transaction_model.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_recurring_transaction/frequency_selector.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_recurring_transaction/recurring_transaction_header.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_recurring_transaction/trigger_date_time_selector.dart';
import 'package:equity_tracker/features/transaction/widgets/form/save_button_status.dart';
import 'package:equity_tracker/features/transaction/widgets/form/transaction_details_bottom_sheet.dart';
import 'package:equity_tracker/features/transaction/widgets/form/transaction_footer.dart';

class AddEditRecurringTransactionModelScreen extends ConsumerStatefulWidget {
  final RecurringTransactionModel? transaction;

  const AddEditRecurringTransactionModelScreen({super.key, this.transaction});

  @override
  ConsumerState<AddEditRecurringTransactionModelScreen> createState() =>
      _AddEditRecurringTransactionModelScreenState();
}

class _AddEditRecurringTransactionModelScreenState
    extends ConsumerState<AddEditRecurringTransactionModelScreen> {
  late final TextEditingController _amountController;
  late final TextEditingController _titleController;
  final FocusNode _titleFocusNode = FocusNode();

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
          .read(addEditRecurringTransactionControllerProvider.notifier)
          .init(widget.transaction);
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
    super.dispose();
  }

  DateTime _calculateNextDate({
    required Frequency freq,
    int? dayOfWeek,
    int? dayOfMonth,
    DateTime? specificDate,
    required TimeOfDay time,
  }) {
    final now = DateTime.now();
    DateTime candidate = DateTime(
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );

    switch (freq) {
      case Frequency.daily:
        if (candidate.isBefore(now)) {
          candidate = candidate.add(const Duration(days: 1));
        }
      case Frequency.weekly:
        if (dayOfWeek != null) {
          while (candidate.weekday != dayOfWeek || candidate.isBefore(now)) {
            candidate = candidate.add(const Duration(days: 1));
          }
        }
      case Frequency.monthly:
        if (dayOfMonth != null) {
          DateTime targetForMonth(int year, int month) {
            final maxDays = DateUtils.getDaysInMonth(year, month);
            final d = dayOfMonth > maxDays ? maxDays : dayOfMonth;
            return DateTime(year, month, d, time.hour, time.minute);
          }

          candidate = targetForMonth(now.year, now.month);
          if (candidate.isBefore(now)) {
            var nextMonth = now.month + 1;
            var nextYear = now.year;
            if (nextMonth > 12) {
              nextMonth = 1;
              nextYear++;
            }
            candidate = targetForMonth(nextYear, nextMonth);
          }
        }
      case Frequency.yearly:
        if (specificDate != null) {
          candidate = DateTime(
            now.year,
            specificDate.month,
            specificDate.day,
            time.hour,
            time.minute,
          );
          if (candidate.isBefore(now)) {
            candidate = DateTime(
              now.year + 1,
              specificDate.month,
              specificDate.day,
              time.hour,
              time.minute,
            );
          }
        }
    }
    return candidate;
  }

  String _getFrequencyLabel(Frequency frequency, DateTime date) {
    final timeStr = DateFormat('HH:mm').format(date);

    switch (frequency) {
      case Frequency.daily:
        return 'Daily at $timeStr';
      case Frequency.weekly:
        final dayName = DateFormat('EEEE').format(date);
        return 'Weekly on $dayName at $timeStr';
      case Frequency.monthly:
        return 'Monthly on day ${date.day} at $timeStr';
      case Frequency.yearly:
        final monthDay = DateFormat('MMM dd').format(date);
        return 'Yearly on $monthDay at $timeStr';
    }
  }

  Future<void> _pickTrigger() async {
    FocusScope.of(context).unfocus();
    await Future.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;

    final currentState = ref.read(addEditRecurringTransactionControllerProvider);
    final controller =
        ref.read(addEditRecurringTransactionControllerProvider.notifier);
    final currentTime = TimeOfDay.fromDateTime(currentState.nextDueDate);

    Future<TimeOfDay?> pickTime() async {
      final dt = await showCustomDateTimePicker(
        context: context,
        initialDate: DateTime(
          DateTime.now().year,
          DateTime.now().month,
          DateTime.now().day,
          currentTime.hour,
          currentTime.minute,
        ),
        showTime: true,
      );
      return dt != null ? TimeOfDay(hour: dt.hour, minute: dt.minute) : null;
    }

    switch (currentState.frequency) {
      case Frequency.daily:
        final t = await pickTime();
        if (t != null) {
          controller.updateNextDueDate(
            _calculateNextDate(freq: Frequency.daily, time: t),
          );
        }
      case Frequency.weekly:
        final days = List.generate(7, (index) {
          final dayNum = index + 1;
          final now = DateTime.now();
          final diff = dayNum - now.weekday;
          return DateFormat('EEEE').format(now.add(Duration(days: diff)));
        });
        final selectedIndex = await showCustomWheelPicker(
          context: context,
          title: 'Select Day of Week',
          items: days,
          initialIndex: currentState.nextDueDate.weekday - 1,
        );
        if (selectedIndex != null && mounted) {
          final t = await pickTime();
          if (t != null) {
            controller.updateNextDueDate(
              _calculateNextDate(
                freq: Frequency.weekly,
                dayOfWeek: selectedIndex + 1,
                time: t,
              ),
            );
          }
        }
      case Frequency.monthly:
        final days = List.generate(31, (index) => '${index + 1}');
        final selectedIndex = await showCustomWheelPicker(
          context: context,
          title: 'Select Day of Month',
          items: days,
          initialIndex: (currentState.nextDueDate.day - 1).clamp(0, 30),
        );
        if (selectedIndex != null && mounted) {
          final t = await pickTime();
          if (t != null) {
            controller.updateNextDueDate(
              _calculateNextDate(
                freq: Frequency.monthly,
                dayOfMonth: selectedIndex + 1,
                time: t,
              ),
            );
          }
        }
      case Frequency.yearly:
        final pickedDate = await showPremiumCalendarPicker(
          context: context,
          initialDate: currentState.nextDueDate,
        );
        if (pickedDate != null && mounted) {
          final t = await pickTime();
          if (t != null) {
            controller.updateNextDueDate(
              _calculateNextDate(
                freq: Frequency.yearly,
                specificDate: pickedDate,
                time: t,
              ),
            );
          }
        }
    }
  }

  Future<void> _openDetailsSheet() async {
    FocusScope.of(context).unfocus();
    final currentDraft =
        ref.read(addEditRecurringTransactionControllerProvider).detailsDraft;
    final updatedDraft = await TransactionDetailsBottomSheet.show(
      context: context,
      initialDraft: currentDraft,
    );
    if (updatedDraft != null && mounted) {
      ref
          .read(addEditRecurringTransactionControllerProvider.notifier)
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
        .read(addEditRecurringTransactionControllerProvider.notifier)
        .saveTransaction(
          titleText: _titleController.text,
          amountText: _amountController.text,
        );

    if (!mounted) return;

    if (success) {
      setState(() => _saveStatus = SaveButtonStatus.success);
      await Future.delayed(const Duration(milliseconds: 360));
      if (!mounted) return;
      ref
          .read(inAppNotificationServiceProvider)
          .showSuccess('Recurring rule saved');
      Navigator.pop(context);
    } else {
      setState(() => _saveStatus = SaveButtonStatus.error);
      final error =
          ref.read(addEditRecurringTransactionControllerProvider).error;
      if (error != null) {
        ref.read(inAppNotificationServiceProvider).showError(error);
      }
      await Future.delayed(const Duration(milliseconds: 350));
      if (mounted) {
        setState(() => _saveStatus = SaveButtonStatus.idle);
      }
    }
  }

  void _showCalculatorSheet() {
    final digits = ref
        .read(addEditRecurringTransactionControllerProvider)
        .currency
        .minorUnitDigits;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      barrierColor: Colors.transparent,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (c, setStateSheet) {
            return CalculatorPad(
              value: _amountController.text,
              minorUnitDigits: digits,
              onChanged: (val) {
                setState(() {
                  _amountController.text = val;
                });
                setStateSheet(() {});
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
    final state = ref.read(addEditRecurringTransactionControllerProvider);
    final currencies = await loadRankedCurrencies(
      ref,
      CurrencyUsageScope.bookkeeping,
      ensureCode: state.currencyCode,
    );
    if (!mounted) return;
    final picked = await CurrencyPickerSheet.show(
      context,
      currencies: currencies,
      selectedCode: state.currencyCode,
    );
    if (picked != null && mounted) {
      ref
          .read(addEditRecurringTransactionControllerProvider.notifier)
          .updateCurrency(picked.code);
      if (picked.minorUnitDigits == 0 && _amountController.text.contains('.')) {
        final parsed = double.tryParse(_amountController.text);
        if (parsed != null) {
          setState(() {
            _amountController.text = parsed.round().toString();
          });
        }
      }
    }
  }

  Future<void> _deleteTransaction() async {
    await ref
        .read(addEditRecurringTransactionControllerProvider.notifier)
        .deleteTransaction();
    if (mounted) {
      ref
          .read(inAppNotificationServiceProvider)
          .showSuccess('Recurring rule deleted');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(addEditRecurringTransactionControllerProvider);
    final controller =
        ref.read(addEditRecurringTransactionControllerProvider.notifier);
    final categoriesAsync = ref.watch(categoryListProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgColor =
        isDark ? AppColors.backgroundDark : AppColors.backgroundLight;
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
              // 頂部列：移除左上角關閉按鈕，保留右側開關與刪除確認
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      icon: Icon(
                        state.isEnabled
                            ? Icons.alarm_on_rounded
                            : Icons.alarm_off_rounded,
                        color: state.isEnabled
                            ? Theme.of(context).primaryColor
                            : Colors.grey,
                        size: 24,
                      ),
                      onPressed: controller.toggleEnabled,
                    ),
                    if (widget.transaction != null)
                      InlineDeleteButton(
                        onDelete: _deleteTransaction,
                      ),
                  ],
                ),
              ),

              RecurringTransactionHeader(
                type: state.type,
                currency: state.currency,
                amountController: _amountController,
                titleController: _titleController,
                titleFocusNode: _titleFocusNode,
                onAmountTap: _showCalculatorSheet,
                onCurrencyTap: _pickCurrency,
              ),

              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(30),
                    ),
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
                      const SizedBox(height: 16),

                      FrequencySelector(
                        selectedFrequency: state.frequency,
                        onChanged: controller.updateFrequency,
                      ),

                      TriggerDateTimeSelector(
                        label: _getFrequencyLabel(
                          state.frequency,
                          state.nextDueDate,
                        ),
                        onTap: _pickTrigger,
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
                                color: isDark
                                    ? Colors.black26
                                    : Colors.grey[200],
                                shape: BoxShape.circle,
                              ),
                              child: IconButton(
                                icon: const Icon(
                                  Icons.settings_outlined,
                                  size: 20,
                                ),
                                color: txtColor,
                                onPressed: () =>
                                    context.push('/manage-categories'),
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
                                      if (mounted &&
                                          state.categoryId == null) {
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
                                        16, 0, 16, 96),
                                    child: CategoryGrid(
                                      categories: filtered,
                                      selectedCategoryId: state.categoryId,
                                      onSelected: controller.updateCategory,
                                    ),
                                  );
                                },
                                loading: () => const Center(
                                    child: CircularProgressIndicator()),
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
