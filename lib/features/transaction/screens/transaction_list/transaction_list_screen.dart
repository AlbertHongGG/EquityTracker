import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/widgets/pickers/date_time_wheel_picker.dart';
import 'package:equity_tracker/features/app/widgets/ledger_page_header.dart';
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
    final settingsAsync = ref.watch(settingsNotifierProvider);
    final isPrivacyMode = settingsAsync.value?.isPrivacyModeEnabled ?? false;

    final stateAsync = ref.watch(transactionListControllerProvider);
    final state =
        stateAsync.value ?? TransactionListState.initial(selectedCurrency);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: CustomScrollView(
        slivers: [
          // 1. Scrollable Month Selector（共用對稱置中頂部列）
          const SliverLedgerPageHeader(),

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
