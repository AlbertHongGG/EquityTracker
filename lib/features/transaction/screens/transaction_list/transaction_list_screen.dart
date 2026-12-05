import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/widgets/currency_sheet_icon_button.dart';
import 'package:equity_tracker/core/widgets/month_selector_title.dart';
import 'package:equity_tracker/core/widgets/pickers/date_time_wheel_picker.dart';
import 'package:equity_tracker/core/widgets/search_dialog.dart';
import 'package:equity_tracker/features/settings/providers/settings_notifier.dart';
import 'package:equity_tracker/features/transaction/controllers/transaction_list_controller.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';
import 'package:equity_tracker/features/transaction/widgets/premium_dashboard_header/premium_header_delegate.dart';
import 'package:equity_tracker/features/transaction/widgets/transaction_list_screen/daily_transaction_card.dart';
import 'package:equity_tracker/features/transaction/widgets/transaction_list_screen/transaction_empty_state.dart';

class TransactionListScreen extends ConsumerStatefulWidget {
  const TransactionListScreen({super.key});

  @override
  ConsumerState<TransactionListScreen> createState() =>
      _TransactionListScreenState();
}

class _TransactionListScreenState extends ConsumerState<TransactionListScreen> {
  bool _isMonthlyView = false;

  @override
  Widget build(BuildContext context) {
    final selectedMonth = ref.watch(selectedMonthProvider);
    final selectedCurrency = ref.watch(selectedCurrencyProvider);
    final activeCurrenciesAsync = ref.watch(activeCurrencyCodesProvider);
    final currentFilter = ref.watch(transactionFilterProvider);
    final settingsAsync = ref.watch(settingsNotifierProvider);
    final isPrivacyMode = settingsAsync.value?.isPrivacyModeEnabled ?? false;
    final isSearching = currentFilter.searchQuery != null &&
        currentFilter.searchQuery!.isNotEmpty;

    final currencyCodes = activeCurrenciesAsync.value ??
        settingsAsync.value?.enabledCurrencyCodes ??
        CurrencyRegistry.defaultEnabledCodes;

    final stateAsync = ref.watch(transactionListControllerProvider);
    final state =
        stateAsync.value ?? TransactionListState.initial(selectedCurrency);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: CustomScrollView(
        slivers: [
          // 1. Scrollable Month Selector（右上角維持簡潔原貌）
          SliverAppBar(
            floating: false,
            pinned: false,
            automaticallyImplyLeading: false,
            titleSpacing: 0,
            leadingWidth: 56,
            leading: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Center(
                child: CurrencySheetIconButton(
                  currencyCodes: currencyCodes,
                  selectedCurrencyCode: selectedCurrency,
                  onSelected: (code) {
                    ref.read(selectedCurrencyProvider.notifier).select(code);
                  },
                ),
              ),
            ),
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: MonthSelectorTitle(
              selectedDate: selectedMonth,
              onPrevious: () {
                ref.read(selectedMonthProvider.notifier).update(
                      DateTime(selectedMonth.year, selectedMonth.month - 1),
                    );
              },
              onNext: () {
                ref.read(selectedMonthProvider.notifier).update(
                      DateTime(selectedMonth.year, selectedMonth.month + 1),
                    );
              },
              onTitleTap: () async {
                final newDate = await showCustomDateTimePicker(
                  context: context,
                  initialDate: ref.read(selectedMonthProvider),
                  showYear: true,
                  showMonth: true,
                );
                if (newDate != null) {
                  ref.read(selectedMonthProvider.notifier).update(newDate);
                }
              },
            ),
            centerTitle: true,
            actions: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: isSearching
                        ? () {
                            ref.read(transactionFilterProvider.notifier).update(
                                  ref
                                      .read(transactionFilterProvider)
                                      .copyWith(searchQuery: ''),
                                );
                          }
                        : () {
                            showDialog(
                              context: context,
                              builder: (context) {
                                return SearchDialog(
                                  subtitle:
                                      'Find transactions by title or note',
                                  initialQuery: ref
                                          .read(transactionFilterProvider)
                                          .searchQuery ??
                                      '',
                                  onChanged: (value) {
                                    ref
                                        .read(
                                          transactionFilterProvider.notifier,
                                        )
                                        .update(
                                          ref
                                              .read(transactionFilterProvider)
                                              .copyWith(searchQuery: value),
                                        );
                                  },
                                  onClear: () {
                                    ref
                                        .read(
                                          transactionFilterProvider.notifier,
                                        )
                                        .update(
                                          ref
                                              .read(transactionFilterProvider)
                                              .copyWith(searchQuery: ''),
                                        );
                                    Navigator.pop(context);
                                  },
                                );
                              },
                            );
                          },
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 36),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      isSearching ? Icons.close : Icons.search,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white70
                          : Colors.black54,
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
              ),
            ],
          ),

          // 2. Pinned Dashboard Card（100% 保留現有版面）
          SliverPersistentHeader(
            pinned: true,
            delegate: PremiumHeaderDelegate(
              totalBalance: state.totalBalance,
              totalIncome: state.totalIncome,
              totalExpense: state.totalExpense,
              monthlyBalance: state.monthlyBalance,
              monthlyIncome: state.monthlyIncome,
              monthlyExpense: state.monthlyExpense,
              isMonthlyView: _isMonthlyView,
              onToggleView: () {
                setState(() {
                  _isMonthlyView = !_isMonthlyView;
                });
              },
              topPadding: MediaQuery.paddingOf(context).top,
              selectedDate: selectedMonth,
              onPreviousMonth: () {
                ref.read(selectedMonthProvider.notifier).update(
                      DateTime(selectedMonth.year, selectedMonth.month - 1),
                    );
              },
              onNextMonth: () {
                ref.read(selectedMonthProvider.notifier).update(
                      DateTime(selectedMonth.year, selectedMonth.month + 1),
                    );
              },
              onDateTap: () async {
                final newDate = await showCustomDateTimePicker(
                  context: context,
                  initialDate: ref.read(selectedMonthProvider),
                  showYear: true,
                  showMonth: true,
                );
                if (newDate != null) {
                  ref.read(selectedMonthProvider.notifier).update(newDate);
                }
              },
              isPrivacyMode: isPrivacyMode,
            ),
          ),

          // 4. Filtered Daily Transaction List
          if (state.isLoading)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (state.errorMessage != null)
            SliverFillRemaining(
              child: Center(child: Text('Error: ${state.errorMessage}')),
            )
          else if (state.groupedTransactions.isEmpty)
            const TransactionEmptyState()
          else
            SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final dates = state.groupedTransactions.keys.toList();
                final date = dates[index];
                final transactions = state.groupedTransactions[date]!;
                return DailyTransactionCard(
                  date: date,
                  transactions: transactions,
                  index: index,
                  activeCurrencyCode: selectedCurrency,
                );
              }, childCount: state.groupedTransactions.length),
            ),

          const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
        ],
      ),
    );
  }
}
