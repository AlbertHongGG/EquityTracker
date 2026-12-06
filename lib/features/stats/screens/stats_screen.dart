import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:equity_tracker/core/widgets/header_action_button.dart';
import 'package:equity_tracker/features/app/widgets/ledger_page_header.dart';
import 'package:equity_tracker/features/stats/screens/stats_screen/monthly_trend_tab.dart';
import 'package:equity_tracker/features/stats/screens/stats_screen/category_analysis_tab.dart';
import 'package:equity_tracker/features/stats/providers/stats_tab_provider.dart';

class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final currentTab = ref.watch(statsTabProvider);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: isDark ? const Color(0xFF0F111A) : const Color(0xFFF5F7FA),
      appBar: LedgerPageHeader(
        leadingActions: [
          HeaderActionButton(
            icon: currentTab == StatsTab.trend
                ? Icons.pie_chart_outline_rounded
                : Icons.show_chart_rounded,
            tooltip: currentTab == StatsTab.trend
                ? 'Category Analysis'
                : 'Monthly Trend',
            onPressed: () {
              ref.read(statsTabProvider.notifier).toggle();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (Widget child, Animation<double> animation) {
                return FadeTransition(
                  opacity: animation,
                  child: child,
                );
              },
              child: currentTab == StatsTab.trend
                  ? const MonthlyTrendTab(key: ValueKey('trend'))
                  : const CategoryAnalysisTab(key: ValueKey('category')),
            ),
          ),
        ],
      ),
    );
  }
}
