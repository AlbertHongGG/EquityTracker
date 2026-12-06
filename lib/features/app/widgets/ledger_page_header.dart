import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/currency/currency_registry.dart';
import 'package:equity_tracker/core/widgets/currency_badge_button.dart';
import 'package:equity_tracker/core/widgets/header_action_button.dart';
import 'package:equity_tracker/core/widgets/ledger_header_bar.dart';
import 'package:equity_tracker/core/widgets/month_selector_title.dart';
import 'package:equity_tracker/core/widgets/pickers/date_time_wheel_picker.dart';
import 'package:equity_tracker/core/widgets/search_dialog.dart';
import 'package:equity_tracker/features/settings/providers/settings_notifier.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';

/// 帳本主頁面共用的頂部導覽列（整合幣別切換、月份選擇與交易搜尋）。
///
/// 供一般 `Scaffold.appBar` 使用；若頁面為 `CustomScrollView`，請使用 [SliverLedgerPageHeader]。
class LedgerPageHeader extends ConsumerWidget implements PreferredSizeWidget {
  final List<Widget> leadingActions;
  final Color? backgroundColor;
  final double height;

  const LedgerPageHeader({
    super.key,
    this.leadingActions = const [],
    this.backgroundColor,
    this.height = kToolbarHeight,
  });

  @override
  Size get preferredSize => Size.fromHeight(height);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = _LedgerHeaderConfig.resolve(context, ref, leadingActions);
    return SafeArea(
      bottom: false,
      child: LedgerHeaderBar(
        height: height,
        backgroundColor: backgroundColor,
        leading: config.leading,
        center: config.center,
        actions: config.actions,
      ),
    );
  }
}

/// 供 `CustomScrollView` 使用的共用頂部導覽列 Sliver 版本。
class SliverLedgerPageHeader extends ConsumerWidget {
  final List<Widget> leadingActions;
  final Color? backgroundColor;
  final double height;

  const SliverLedgerPageHeader({
    super.key,
    this.leadingActions = const [],
    this.backgroundColor,
    this.height = kToolbarHeight,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = _LedgerHeaderConfig.resolve(context, ref, leadingActions);
    return SliverLedgerHeaderBar(
      height: height,
      backgroundColor: backgroundColor,
      leading: config.leading,
      center: config.center,
      actions: config.actions,
    );
  }
}

class _LedgerHeaderConfig {
  final Widget leading;
  final Widget center;
  final List<Widget> actions;

  const _LedgerHeaderConfig({
    required this.leading,
    required this.center,
    required this.actions,
  });

  static _LedgerHeaderConfig resolve(
    BuildContext context,
    WidgetRef ref,
    List<Widget> leadingActions,
  ) {
    final selectedMonth = ref.watch(selectedMonthProvider);
    final selectedCurrency = ref.watch(selectedCurrencyProvider);
    final activeCurrencies = ref.watch(activeCurrencyCodesProvider).value;
    final settingsCurrencies =
        ref.watch(settingsNotifierProvider).value?.enabledCurrencyCodes;
    final currencyCodes = activeCurrencies ??
        settingsCurrencies ??
        CurrencyRegistry.defaultEnabledCodes;

    final searchQuery = ref.watch(transactionFilterProvider).searchQuery;
    final isSearching = searchQuery != null && searchQuery.isNotEmpty;

    final leading = CurrencyBadgeButton(
      currencyCodes: currencyCodes,
      selectedCurrencyCode: selectedCurrency,
      onSelected: (code) {
        ref.read(selectedCurrencyProvider.notifier).select(code);
      },
    );

    final center = MonthSelectorTitle(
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
    );

    final searchAction = HeaderActionButton(
      icon: isSearching ? Icons.close : Icons.search,
      iconSize: 22,
      tooltip: isSearching ? 'Clear search' : 'Search transactions',
      isActive: isSearching,
      onPressed: () {
        if (isSearching) {
          ref.read(transactionFilterProvider.notifier).update(
                ref.read(transactionFilterProvider).copyWith(searchQuery: ''),
              );
          return;
        }
        showDialog(
          context: context,
          builder: (dialogContext) => SearchDialog(
            subtitle: 'Find transactions by title or note',
            initialQuery:
                ref.read(transactionFilterProvider).searchQuery ?? '',
            onChanged: (value) {
              ref.read(transactionFilterProvider.notifier).update(
                    ref
                        .read(transactionFilterProvider)
                        .copyWith(searchQuery: value),
                  );
            },
            onClear: () {
              ref.read(transactionFilterProvider.notifier).update(
                    ref
                        .read(transactionFilterProvider)
                        .copyWith(searchQuery: ''),
                  );
              Navigator.pop(dialogContext);
            },
          ),
        );
      },
    );

    return _LedgerHeaderConfig(
      leading: leading,
      center: center,
      actions: [
        ...leadingActions,
        searchAction,
      ],
    );
  }
}
