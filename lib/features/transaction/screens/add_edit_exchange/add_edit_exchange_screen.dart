import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:equity_tracker/core/currency/currency_usage_scope.dart';
import 'package:equity_tracker/core/notifications/providers/notification_providers.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/widgets/calculator_pad.dart';
import 'package:equity_tracker/core/widgets/currency_picker_sheet.dart';
import 'package:equity_tracker/core/widgets/inline_delete_button.dart';
import 'package:equity_tracker/core/widgets/pickers/premium_calendar_picker.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_handle.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_header.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_text_field.dart';
import 'package:equity_tracker/features/transaction/controllers/add_edit_exchange_controller.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/domain/exchange_triad_solver.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_exchange/widgets/recent_exchange_reference_list.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/transaction_date_selector.dart';
import 'package:equity_tracker/features/transaction/widgets/form/amount_currency_display.dart';
import 'package:equity_tracker/features/transaction/widgets/form/save_button_status.dart';
import 'package:equity_tracker/features/transaction/widgets/form/transaction_footer.dart';

/// 獨立換匯頁面（支援 From / To / 匯率 任填兩項自動推算第三項）。
class AddEditExchangeScreen extends ConsumerStatefulWidget {
  final TransactionModel? transaction;

  const AddEditExchangeScreen({
    super.key,
    this.transaction,
  });

  @override
  ConsumerState<AddEditExchangeScreen> createState() =>
      _AddEditExchangeScreenState();
}

class _AddEditExchangeScreenState extends ConsumerState<AddEditExchangeScreen> {
  late final TextEditingController _titleController;
  final FocusNode _titleFocusNode = FocusNode();

  SaveButtonStatus _saveStatus = SaveButtonStatus.idle;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: widget.transaction?.title ?? '',
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(addEditExchangeControllerProvider.notifier)
          .init(widget.transaction);
      if (widget.transaction == null) {
        Future.delayed(const Duration(milliseconds: 350), () {
          if (mounted) _showCalculator(ExchangeInputField.spent);
        });
      }
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _titleFocusNode.dispose();
    super.dispose();
  }

  int _digitsForField(AddEditExchangeState state, ExchangeInputField field) {
    switch (field) {
      case ExchangeInputField.spent:
        return state.fromCurrency.minorUnitDigits;
      case ExchangeInputField.received:
        return state.toCurrency.minorUnitDigits;
      case ExchangeInputField.rate:
        return 4;
    }
  }

  void _showCalculator(ExchangeInputField field) {
    FocusScope.of(context).unfocus();
    final state = ref.read(addEditExchangeControllerProvider);
    final digits = _digitsForField(state, field);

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
            final currentValue = ref
                .read(addEditExchangeControllerProvider)
                .triad
                .textFor(field);
            return CalculatorPad(
              value: currentValue,
              minorUnitDigits: digits,
              onChanged: (val) {
                ref
                    .read(addEditExchangeControllerProvider.notifier)
                    .updateInput(field, val);
                setSheetState(() {});
              },
              onSubmit: () => Navigator.pop(context),
            );
          },
        );
      },
    );
  }

  Future<void> _pickCurrency({required bool isSpentSide}) async {
    FocusScope.of(context).unfocus();
    final state = ref.read(addEditExchangeControllerProvider);
    final selectedCode =
        isSpentSide ? state.fromCurrencyCode : state.toCurrencyCode;
    final currencies = await loadRankedCurrencies(
      ref,
      isSpentSide
          ? CurrencyUsageScope.exchangeFrom
          : CurrencyUsageScope.exchangeTo,
      ensureCode: selectedCode,
    );
    if (!mounted) return;
    final picked = await CurrencyPickerSheet.show(
      context,
      currencies: currencies,
      selectedCode: selectedCode,
      disabledCodes: {
        isSpentSide ? state.toCurrencyCode : state.fromCurrencyCode,
      },
      title: isSpentSide ? 'FROM CURRENCY' : 'TO CURRENCY',
    );

    if (picked != null && mounted) {
      final ctrl = ref.read(addEditExchangeControllerProvider.notifier);
      if (isSpentSide) {
        ctrl.updateFromCurrency(picked.code);
      } else {
        ctrl.updateToCurrency(picked.code);
      }
    }
  }

  void _applyReference(TransactionModel reference) {
    ref
        .read(addEditExchangeControllerProvider.notifier)
        .applyReference(reference);
    if (_titleController.text.trim().isEmpty &&
        (reference.title?.trim().isNotEmpty ?? false)) {
      _titleController.text = reference.title!.trim();
    }
  }

  void _swapCurrencies() {
    HapticFeedback.selectionClick();
    ref.read(addEditExchangeControllerProvider.notifier).swapCurrencies();
  }

  Future<void> _openNoteSheet() async {
    FocusScope.of(context).unfocus();
    final currentNote = ref.read(addEditExchangeControllerProvider).note;
    final noteCtrl = TextEditingController(text: currentNote);

    final updatedNote = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final containerColor = isDark ? const Color(0xFF1E1E1E) : Colors.white;
        return Container(
          decoration: BoxDecoration(
            color: containerColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LensWiseSheetHandle(isDark: isDark),
                  LensWiseSheetHeader(
                    title: '換匯備註',
                    isDark: isDark,
                    onConfirm: () => Navigator.of(ctx).pop(noteCtrl.text.trim()),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24)
                        .copyWith(bottom: 32),
                    child: LensWiseTextField(
                      controller: noteCtrl,
                      label: '備註',
                      hint: '選填，例：手續費、匯款銀行...',
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.newline,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    noteCtrl.dispose();
    if (updatedNote != null && mounted) {
      ref.read(addEditExchangeControllerProvider.notifier).updateNote(
            updatedNote,
          );
    }
  }

  Future<void> _saveExchange() async {
    if (_saveStatus == SaveButtonStatus.saving ||
        _saveStatus == SaveButtonStatus.success) {
      return;
    }
    setState(() => _saveStatus = SaveButtonStatus.saving);

    final controller = ref.read(addEditExchangeControllerProvider.notifier);
    final success = await controller.saveExchange(
      titleText: _titleController.text,
    );

    if (!mounted) return;

    if (success) {
      setState(() => _saveStatus = SaveButtonStatus.success);
      await Future.delayed(const Duration(milliseconds: 360));
      if (!mounted) return;
      ref.read(inAppNotificationServiceProvider).showSuccess('Exchange saved');
      Navigator.pop(context);
    } else {
      setState(() => _saveStatus = SaveButtonStatus.error);
      final error = ref.read(addEditExchangeControllerProvider).error;
      if (error != null) {
        ref.read(inAppNotificationServiceProvider).showError(error);
      }
      await Future.delayed(const Duration(milliseconds: 350));
      if (mounted) {
        setState(() => _saveStatus = SaveButtonStatus.idle);
      }
    }
  }

  Future<void> _deleteExchange() async {
    await ref
        .read(addEditExchangeControllerProvider.notifier)
        .deleteExchange();
    if (mounted) {
      ref
          .read(inAppNotificationServiceProvider)
          .showSuccess('Exchange deleted');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(addEditExchangeControllerProvider);
    final controller = ref.read(addEditExchangeControllerProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgColor =
        isDark ? AppColors.backgroundDark : AppColors.backgroundLight;
    final surfaceColor = isDark ? AppColors.surfaceDark : Colors.white;
    final txtColor = isDark ? Colors.white : Colors.black;
    final primaryColor = Theme.of(context).primaryColor;

    final triad = state.triad;
    final hasRate = triad.rateText.isNotEmpty;
    final isRateAnchored = triad.isAnchored(ExchangeInputField.rate);

    return Scaffold(
      backgroundColor: bgColor,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Column(
            children: [
              // 頂部留白（僅編輯模式右上顯示 InlineDeleteButton，與記帳頁 1:1 一致）
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (widget.transaction != null)
                      InlineDeleteButton(onDelete: _deleteExchange)
                    else
                      const SizedBox(height: 40),
                  ],
                ),
              ),

              // 上方金額區：換出金額 → 置中互換鈕 + 右側可編輯純匯率膠囊 → 換入金額
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: Column(
                  children: [
                    AmountCurrencyDisplay(
                      currencySymbol: state.fromCurrency.symbol,
                      amountText: triad.spentText,
                      accentColor: AppColors.expense,
                      amountFontSize: 44,
                      symbolFontSize: 24,
                      onAmountTap: () =>
                          _showCalculator(ExchangeInputField.spent),
                      onCurrencyTap: () => _pickCurrency(isSpentSide: true),
                    ),
                    // 視覺對稱補償：下方 44sp 數字自帶約 12px 頂部行高留白
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 32,
                      child: Row(
                        children: [
                          const Expanded(child: SizedBox()),
                          IconButton(
                            onPressed: _swapCurrencies,
                            tooltip: '互換幣別',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 32,
                            ),
                            icon: Icon(
                              Icons.swap_vert_rounded,
                              size: 22,
                              color: isDark ? Colors.white54 : Colors.black45,
                            ),
                          ),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  _showCalculator(ExchangeInputField.rate);
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  margin: const EdgeInsets.only(left: 4),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: hasRate
                                        ? primaryColor.withValues(alpha: 0.1)
                                        : (isDark
                                            ? Colors.white
                                                .withValues(alpha: 0.06)
                                            : Colors.black
                                                .withValues(alpha: 0.045)),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isRateAnchored
                                          ? primaryColor.withValues(alpha: 0.45)
                                          : Colors.transparent,
                                      width: 1,
                                    ),
                                  ),
                                  child: Text(
                                    hasRate ? triad.rateText : '匯率',
                                    style: TextStyle(
                                      fontFamily: 'Outfit',
                                      fontSize: 13,
                                      fontWeight: hasRate
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: hasRate
                                          ? primaryColor
                                          : (isDark
                                              ? Colors.white38
                                              : Colors.black38),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AmountCurrencyDisplay(
                      currencySymbol: state.toCurrency.symbol,
                      amountText: triad.receivedText,
                      accentColor: AppColors.income,
                      amountFontSize: 44,
                      symbolFontSize: 24,
                      onAmountTap: () =>
                          _showCalculator(ExchangeInputField.received),
                      onCurrencyTap: () => _pickCurrency(isSpentSide: false),
                    ),
                    const SizedBox(height: 12),

                    // 無邊框置中標題輸入框（與 TransactionHeader 完全同款）
                    TextField(
                      controller: _titleController,
                      focusNode: _titleFocusNode,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 24,
                        color: txtColor,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'What is this for?',
                        hintStyle: TextStyle(
                          color: Colors.grey.withValues(alpha: 0.5),
                        ),
                        border: InputBorder.none,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // 下方白色圓角 Sheet（日期 + 近期換匯參考 + TransactionFooter）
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
                          final picked = await showPremiumCalendarPicker(
                            context: context,
                            initialDate: state.date,
                          );
                          if (picked != null) {
                            controller.updateDate(DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              state.date.hour,
                              state.date.minute,
                              state.date.second,
                            ));
                          }
                        },
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  24,
                                  14,
                                  24,
                                  96,
                                ),
                                child: Column(
                                  children: [
                                    RecentExchangeReferenceList(
                                      exchanges: state.recentExchanges,
                                      activeFromCurrencyCode:
                                          state.fromCurrencyCode,
                                      activeToCurrencyCode:
                                          state.toCurrencyCode,
                                      onSelectReference: _applyReference,
                                    ),
                                    if (state.note.isNotEmpty) ...[
                                      const SizedBox(height: 14),
                                      GestureDetector(
                                        onTap: _openNoteSheet,
                                        child: Text(
                                          state.note,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: isDark
                                                ? Colors.white54
                                                : Colors.black54,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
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
                                onDetailsTap: _openNoteSheet,
                                onSave: _saveExchange,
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
