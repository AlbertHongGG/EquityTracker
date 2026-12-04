import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:equity_tracker/core/currency/currency_formatter.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/notifications/providers/notification_providers.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';
import 'package:equity_tracker/core/widgets/calculator_pad.dart';
import 'package:equity_tracker/core/widgets/currency_picker_sheet.dart';
import 'package:equity_tracker/core/widgets/inline_delete_button.dart';
import 'package:equity_tracker/core/widgets/pickers/premium_calendar_picker.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_handle.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_header.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_text_field.dart';
import 'package:equity_tracker/features/settings/providers/settings_notifier.dart';
import 'package:equity_tracker/features/transaction/controllers/add_edit_exchange_controller.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/transaction_date_selector.dart';
import 'package:equity_tracker/features/transaction/widgets/form/amount_currency_display.dart';
import 'package:equity_tracker/features/transaction/widgets/form/save_button_status.dart';
import 'package:equity_tracker/features/transaction/widgets/form/transaction_footer.dart';

/// 獨立換匯頁面（1:1 延續 [AddEditTransactionScreen] 極簡設計語言）。
///
/// - 換出金額與換入金額皆必填，即時自動計算匯率。
/// - 底部沿用懸浮膠囊島 [TransactionFooter]（左側開備註抽屜、右側動態儲存鈕）。
class AddEditExchangeScreen extends ConsumerStatefulWidget {
  final TransactionModel? transaction;

  const AddEditExchangeScreen({super.key, this.transaction});

  @override
  ConsumerState<AddEditExchangeScreen> createState() =>
      _AddEditExchangeScreenState();
}

class _AddEditExchangeScreenState extends ConsumerState<AddEditExchangeScreen> {
  late final TextEditingController _spentController;
  late final TextEditingController _receivedController;
  late final TextEditingController _titleController;
  final FocusNode _titleFocusNode = FocusNode();

  SaveButtonStatus _saveStatus = SaveButtonStatus.idle;

  @override
  void initState() {
    super.initState();
    final t = widget.transaction;
    _spentController = TextEditingController(
      text: t != null ? CurrencyFormatter.toEditableText(t.money) : '',
    );
    _receivedController = TextEditingController(
      text: t?.exchangeDetail != null
          ? CurrencyFormatter.toEditableText(t!.exchangeDetail!.received)
          : '',
    );
    _titleController = TextEditingController(text: t?.title ?? '');

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(addEditExchangeControllerProvider.notifier)
          .init(widget.transaction);
      if (widget.transaction == null) {
        Future.delayed(const Duration(milliseconds: 350), () {
          if (mounted) _showCalculator(isSpentSide: true);
        });
      }
    });
  }

  @override
  void dispose() {
    _spentController.dispose();
    _receivedController.dispose();
    _titleController.dispose();
    _titleFocusNode.dispose();
    super.dispose();
  }

  void _showCalculator({required bool isSpentSide}) {
    FocusScope.of(context).unfocus();
    final state = ref.read(addEditExchangeControllerProvider);
    final controller = isSpentSide ? _spentController : _receivedController;
    final digits = isSpentSide
        ? state.fromCurrency.minorUnitDigits
        : state.toCurrency.minorUnitDigits;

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
              value: controller.text,
              minorUnitDigits: digits,
              onChanged: (val) {
                setState(() {
                  controller.text = val;
                });
                setSheetState(() {});
              },
              onSubmit: () {
                Navigator.pop(context);
                if (isSpentSide && _receivedController.text.isEmpty) {
                  _showCalculator(isSpentSide: false);
                }
              },
            );
          },
        );
      },
    );
  }

  Future<void> _pickCurrency({required bool isSpentSide}) async {
    FocusScope.of(context).unfocus();
    final state = ref.read(addEditExchangeControllerProvider);
    final enabledCodes =
        ref.read(settingsNotifierProvider).value?.enabledCurrencyCodes ??
        const [];
    final picked = await CurrencyPickerSheet.show(
      context,
      selectedCode: isSpentSide ? state.fromCurrencyCode : state.toCurrencyCode,
      disabledCodes: {
        isSpentSide ? state.toCurrencyCode : state.fromCurrencyCode,
      },
      prioritizedCodes: enabledCodes,
      title: isSpentSide ? '換出幣別' : '換入幣別',
    );

    if (picked != null && mounted) {
      final ctrl = ref.read(addEditExchangeControllerProvider.notifier);
      if (isSpentSide) {
        ctrl.updateFromCurrency(picked.code);
      } else {
        ctrl.updateToCurrency(picked.code);
      }
      _normalizeAmountTextForDigits(
        isSpentSide ? _spentController : _receivedController,
        picked.minorUnitDigits,
      );
    }
  }

  void _normalizeAmountTextForDigits(
    TextEditingController textCtrl,
    int minorUnitDigits,
  ) {
    if (minorUnitDigits == 0 && textCtrl.text.contains('.')) {
      final parsed = double.tryParse(textCtrl.text);
      if (parsed != null) {
        setState(() {
          textCtrl.text = parsed.round().toString();
        });
      }
    }
  }

  void _swapCurrencies() {
    HapticFeedback.selectionClick();
    ref.read(addEditExchangeControllerProvider.notifier).swapCurrencies();
    setState(() {
      final tmp = _spentController.text;
      _spentController.text = _receivedController.text;
      _receivedController.text = tmp;
    });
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
                    onConfirm: () =>
                        Navigator.of(ctx).pop(noteCtrl.text.trim()),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                    ).copyWith(bottom: 32),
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
      ref
          .read(addEditExchangeControllerProvider.notifier)
          .updateNote(updatedNote);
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
      spentText: _spentController.text,
      receivedText: _receivedController.text,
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
    await ref.read(addEditExchangeControllerProvider.notifier).deleteExchange();
    if (mounted) {
      ref
          .read(inAppNotificationServiceProvider)
          .showSuccess('Exchange deleted');
      Navigator.pop(context);
    }
  }

  List<(String, String)> _buildQuickPairs(List<String> enabledCodes) {
    final codes = enabledCodes.length >= 2
        ? enabledCodes
        : CurrencyRegistry.defaultEnabledCodes;
    final primary = codes.first;
    final pairs = <(String, String)>[];
    for (final code in codes.skip(1)) {
      pairs.add((primary, code));
      if (pairs.length >= 3) break;
    }
    if (codes.length >= 2) {
      pairs.add((codes[1], primary));
    }
    return pairs;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(addEditExchangeControllerProvider);
    final controller = ref.read(addEditExchangeControllerProvider.notifier);
    final enabledCodes =
        ref.watch(settingsNotifierProvider).value?.enabledCurrencyCodes ??
        CurrencyRegistry.defaultEnabledCodes;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgColor = isDark
        ? AppColors.backgroundDark
        : AppColors.backgroundLight;
    final surfaceColor = isDark ? AppColors.surfaceDark : Colors.white;
    final txtColor = isDark ? Colors.white : Colors.black;
    final primaryColor = Theme.of(context).primaryColor;

    final liveQuote = controller.computeLiveQuote(
      spentText: _spentController.text,
      receivedText: _receivedController.text,
    );
    final quickPairs = _buildQuickPairs(enabledCodes);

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

              // 雙行極簡金額區（上紅換出、下綠換入）+ 右側無框反轉鍵
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: Column(
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 40),
                          child: Column(
                            children: [
                              AmountCurrencyDisplay(
                                currencySymbol: state.fromCurrency.symbol,
                                amountText: _spentController.text,
                                accentColor: AppColors.expense,
                                amountFontSize: 44,
                                symbolFontSize: 24,
                                onAmountTap: () =>
                                    _showCalculator(isSpentSide: true),
                                onCurrencyTap: () =>
                                    _pickCurrency(isSpentSide: true),
                              ),
                              const SizedBox(height: 6),
                              AmountCurrencyDisplay(
                                currencySymbol: state.toCurrency.symbol,
                                amountText: _receivedController.text,
                                accentColor: AppColors.income,
                                amountFontSize: 44,
                                symbolFontSize: 24,
                                onAmountTap: () =>
                                    _showCalculator(isSpentSide: false),
                                onCurrencyTap: () =>
                                    _pickCurrency(isSpentSide: false),
                              ),
                            ],
                          ),
                        ),
                        Positioned(
                          right: 0,
                          child: IconButton(
                            onPressed: _swapCurrencies,
                            tooltip: '互換幣別',
                            icon: Icon(
                              Icons.swap_vert_rounded,
                              size: 22,
                              color: isDark ? Colors.white54 : Colors.black45,
                            ),
                          ),
                        ),
                      ],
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

              // 下方白色圓角 Sheet（與 AddEditTransactionScreen 1:1 一致）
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
                            controller.updateDate(
                              DateTime(
                                picked.year,
                                picked.month,
                                picked.day,
                                state.date.hour,
                                state.date.minute,
                                state.date.second,
                              ),
                            );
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
                                  16,
                                  24,
                                  96,
                                ),
                                child: Column(
                                  children: [
                                    // 即時自動計算匯率資訊列
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: liveQuote == null
                                          ? null
                                          : () {
                                              HapticFeedback.selectionClick();
                                              controller.toggleQuoteDirection();
                                            },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? Colors.white.withValues(
                                                  alpha: 0.05,
                                                )
                                              : Colors.black.withValues(
                                                  alpha: 0.035,
                                                ),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.sync_alt_rounded,
                                              size: 15,
                                              color: liveQuote != null
                                                  ? primaryColor
                                                  : Colors.grey.withValues(
                                                      alpha: 0.6,
                                                    ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              liveQuote ?? '輸入雙方金額後自動計算匯率',
                                              style: TextStyle(
                                                fontFamily: 'Outfit',
                                                fontSize: 13,
                                                fontWeight: liveQuote != null
                                                    ? FontWeight.w600
                                                    : FontWeight.w400,
                                                color: liveQuote != null
                                                    ? (isDark
                                                          ? Colors.white70
                                                          : Colors.black87)
                                                    : Colors.grey.withValues(
                                                        alpha: 0.7,
                                                      ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 20),

                                    // 常用幣別配對快捷膠囊
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      alignment: WrapAlignment.center,
                                      children: quickPairs.map((pair) {
                                        final isSelected =
                                            state.fromCurrencyCode == pair.$1 &&
                                            state.toCurrencyCode == pair.$2;
                                        return GestureDetector(
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            controller.applyCurrencyPair(
                                              pair.$1,
                                              pair.$2,
                                            );
                                            _normalizeAmountTextForDigits(
                                              _spentController,
                                              CurrencyRegistry.of(
                                                pair.$1,
                                              ).minorUnitDigits,
                                            );
                                            _normalizeAmountTextForDigits(
                                              _receivedController,
                                              CurrencyRegistry.of(
                                                pair.$2,
                                              ).minorUnitDigits,
                                            );
                                          },
                                          child: AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 180,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isSelected
                                                  ? primaryColor.withValues(
                                                      alpha: 0.14,
                                                    )
                                                  : (isDark
                                                        ? Colors.white
                                                              .withValues(
                                                                alpha: 0.06,
                                                              )
                                                        : Colors.black
                                                              .withValues(
                                                                alpha: 0.04,
                                                              )),
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                            ),
                                            child: Text(
                                              '${pair.$1} → ${pair.$2}',
                                              style: TextStyle(
                                                fontFamily: 'Outfit',
                                                fontSize: 13,
                                                fontWeight: isSelected
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: isSelected
                                                    ? primaryColor
                                                    : (isDark
                                                          ? Colors.white70
                                                          : Colors.black54),
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),

                                    // 若已填寫備註則顯示輕量摘要（點擊可編輯）
                                    if (state.note.isNotEmpty) ...[
                                      const SizedBox(height: 18),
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

                            // 底部漸層過渡（與 AddEditTransactionScreen 一致）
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

                            // 懸浮膠囊島底部操作列（100% 複用 TransactionFooter）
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
