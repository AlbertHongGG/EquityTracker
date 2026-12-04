import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/features/transaction/widgets/premium_dashboard_header/premium_header_delegate.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Money twd(int units) => Money(minorUnits: units, currencyCode: 'TWD');

  group('PremiumHeaderDelegate 緊湊化與像素級防抖測試', () {
    test('maxExtent 正確設定為緊湊高度 175.0', () {
      final delegate = PremiumHeaderDelegate(
        totalBalance: twd(12500),
        totalIncome: twd(20000),
        totalExpense: twd(7500),
        monthlyBalance: twd(12500),
        monthlyIncome: twd(20000),
        monthlyExpense: twd(7500),
        topPadding: 30,
        selectedDate: DateTime(2026, 11, 1),
        isMonthlyView: false,
        onToggleView: () {},
        onPreviousMonth: () {},
        onNextMonth: () {},
        isPrivacyMode: false,
      );

      expect(delegate.maxExtent, 175.0);
    });

    testWidgets('在明碼與隱蔽模式切換時，Total Balance 標題垂直座標像素級完全一致（零抖動）',
        (tester) async {
      Widget buildHeader(bool isPrivacy) {
        return MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                SliverPersistentHeader(
                  pinned: true,
                  delegate: PremiumHeaderDelegate(
                    totalBalance: twd(12500),
                    totalIncome: twd(20000),
                    totalExpense: twd(7500),
                    monthlyBalance: twd(12500),
                    monthlyIncome: twd(20000),
                    monthlyExpense: twd(7500),
                    topPadding: 0,
                    selectedDate: DateTime(2026, 11, 1),
                    isMonthlyView: false,
                    onToggleView: () {},
                    onPreviousMonth: () {},
                    onNextMonth: () {},
                    isPrivacyMode: isPrivacy,
                  ),
                ),
              ],
            ),
          ),
        );
      }

      await tester.pumpWidget(buildHeader(false));
      await tester.pumpAndSettle();

      final normalTitleFinder = find.text('Total Balance');
      expect(normalTitleFinder, findsOneWidget);
      final normalOffset = tester.getTopLeft(normalTitleFinder);

      await tester.pumpWidget(buildHeader(true));
      await tester.pumpAndSettle();

      final privacyTitleFinder = find.text('Total Balance');
      expect(privacyTitleFinder, findsOneWidget);
      final privacyOffset = tester.getTopLeft(privacyTitleFinder);

      expect(privacyOffset.dy, equals(normalOffset.dy));
      expect(privacyOffset.dx, equals(normalOffset.dx));
    });
  });
}
