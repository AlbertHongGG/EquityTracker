import 'dart:async';
import 'package:flutter/material.dart';
import 'package:equity_tracker/features/transaction/screens/transaction_list/transaction_list_screen.dart';
import 'package:equity_tracker/features/stats/screens/stats_screen.dart';
import 'package:equity_tracker/features/transaction/screens/recurring_transactions/recurring_transactions_screen.dart';
import 'package:equity_tracker/features/settings/screens/settings_screen.dart';
import 'package:equity_tracker/features/app/widgets/main_bottom_nav.dart';
import 'package:equity_tracker/core/theme/app_colors.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/features/updater/presentation/providers/updater_notifier.dart';
import 'package:equity_tracker/features/transaction/providers/recurring_transaction_notifier.dart';
import 'package:equity_tracker/features/transaction/providers/transaction_notifier.dart';
import 'package:equity_tracker/features/updater/presentation/widgets/github_updater_bottom_sheet.dart';

import 'package:equity_tracker/core/notifications/providers/notification_providers.dart';
import 'package:equity_tracker/features/auto_bookkeeping/presentation/providers/auto_bookkeeping_notifier.dart';
import 'package:equity_tracker/features/notion_sync/controllers/notion_config_controller.dart';
import 'package:equity_tracker/features/notion_sync/services/notion_sync_service.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;

  static final List<Widget> _pages = <Widget>[
    const TransactionListScreen(),
    const StatsScreen(),
    const RecurringTransactionModelsScreen(),
    const SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() async {
      ref.read(systemNotificationServiceProvider);
      ref.read(recurringTransactionListProvider.notifier).checkAndProcess();

      // 初始化自動記帳監聽服務 (設定監聽 Native Channel)
      await ref.read(notificationAutoBookkeepingServiceProvider).init();

      _checkUpdate();
    });
  }

  Future<void> _checkUpdate() async {
    // Check update in background, it won't block UI
    await ref.read(githubUpdaterNotifierProvider.notifier).checkForUpdate();
    
    final updateState = ref.read(githubUpdaterNotifierProvider);
    if (updateState.hasUpdate && updateState.releaseInfo != null) {
      showGithubUpdaterBottomSheet(context);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(recurringTransactionListProvider.notifier).checkAndProcess();
      // App 回到前景時，自動刷新帳務列表（以反映背景原生管線寫入的新交易）
      ref.invalidate(transactionListProvider);
      ref.read(autoBookkeepingNotifierProvider.notifier).checkPermission();

      // 若啟用 Notion 同步，檢查並推播背景寫入之帳務
      if (ref.read(notionConfigControllerProvider).isEnabled) {
        Future.microtask(() {
          ref.read(notionSyncServiceProvider).pushPendingChanges(silent: true);
        });
      }
    }
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      resizeToAvoidBottomInset: false, // Prevent the bottom nav bar from jumping up when keyboard appears
      extendBody: true, // Important for floating nav bar
      body: Container(
        decoration: BoxDecoration(
          gradient: isDark ? AppColors.backgroundGradientDark : null,
          color: isDark ? null : AppColors.backgroundLight,
        ),
        child: Stack(
          children: [
            _pages[_selectedIndex],
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: CustomBottomNavBar(
                selectedIndex: _selectedIndex,
                onItemTapped: _onItemTapped,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
