import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/core/logging/presentation/screens/api_log_viewer_screen.dart';
import 'package:equity_tracker/core/logging/presentation/screens/system_notification_log_screen.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/core/router/global_navigator.dart';
import 'package:equity_tracker/features/ai/presentation/screens/ai_assistant_screen.dart';
import 'package:equity_tracker/features/app/screens/home_screen.dart';
import 'package:equity_tracker/features/app/screens/splash_screen.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/category/screens/add_category_screen.dart';
import 'package:equity_tracker/features/category/screens/category_management_screen.dart';
import 'package:equity_tracker/features/settings/screens/currency_settings_screen.dart';
import 'package:equity_tracker/features/settings/screens/settings_screen.dart';
import 'package:equity_tracker/features/transaction/data/recurring_transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_exchange/add_edit_exchange_screen.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_recurring_transaction/add_edit_recurring_transaction_screen.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/add_edit_transaction_screen.dart';
import 'package:equity_tracker/features/transaction/screens/recurring_transactions/recurring_transactions_screen.dart';

/// 統一交易編輯導航入口（自動依一般收支或換匯跳轉對應頁面）。
Future<void> openTransactionEditor(
  BuildContext context,
  TransactionModel transaction,
) {
  final route = transaction.isExchange ? '/add-exchange' : '/add-transaction';
  return context.push(route, extra: {'transaction': transaction});
}

/// 依交易 ID 由 SQLite 載入完整權威紀錄後開啟編輯頁
///
/// 避免由外部摘要卡片拼湊殘缺模型，防止覆寫 `notionId`、`type`、`merchantInfo`、`syncVersion` 等中繼欄位。
/// 若 [popCurrentFirst] 為 true，將於載入成功後先關閉目前所在的 Modal/Sheet 再跳轉。
Future<bool> openTransactionEditorById(
  BuildContext context,
  WidgetRef ref,
  int transactionId, {
  bool popCurrentFirst = false,
}) async {
  final navigator = Navigator.of(context);
  final router = GoRouter.of(context);
  final tx = await ref
      .read(transactionRepositoryProvider)
      .getTransactionById(transactionId);
  if (tx == null) return false;

  if (popCurrentFirst && navigator.canPop()) {
    navigator.pop();
  }
  final route = tx.isExchange ? '/add-exchange' : '/add-transaction';
  unawaited(router.push(route, extra: {'transaction': tx}));
  return true;
}

final goRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: globalNavigatorKey,
    initialLocation: '/',
    errorBuilder: (context, state) => const HomeScreen(),
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/ai-assistant',
        builder: (context, state) => const AiAssistantScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/settings/currencies',
        builder: (context, state) => const CurrencySettingsScreen(),
      ),
      GoRoute(
        path: '/add-transaction',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          final transaction = extra?['transaction'] as TransactionModel?;
          final initialDate = extra?['initialDate'] as DateTime?;
          return AddEditTransactionScreen(
            transaction: transaction,
            initialDate: initialDate,
          );
        },
      ),
      GoRoute(
        path: '/add-exchange',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          final transaction = extra?['transaction'] as TransactionModel?;
          return AddEditExchangeScreen(transaction: transaction);
        },
      ),
      GoRoute(
        path: '/recurring-transactions',
        builder: (context, state) => const RecurringTransactionModelsScreen(),
      ),
      GoRoute(
        path: '/add-recurring-transaction',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          final transaction =
              extra?['transaction'] as RecurringTransactionModel?;
          return AddEditRecurringTransactionModelScreen(
            transaction: transaction,
          );
        },
      ),
      GoRoute(
        path: '/manage-categories',
        builder: (context, state) => const CategoryManagementScreen(),
      ),
      GoRoute(
        path: '/add-category',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          final categoryToEdit = extra?['categoryToEdit'] as CategoryModel?;
          final initialType = extra?['initialType'] as TransactionType?;
          return AddCategoryScreen(
            categoryToEdit: categoryToEdit,
            initialType: initialType,
          );
        },
      ),
      GoRoute(
        path: '/logs/notifications',
        builder: (context, state) => const SystemNotificationLogScreen(),
      ),
      GoRoute(
        path: '/logs/api',
        builder: (context, state) => const ApiLogViewerScreen(),
      ),
    ],
  );
});
