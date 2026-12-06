import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/widgets/currency_badge_button.dart';
import 'package:equity_tracker/core/widgets/header_action_button.dart';
import 'package:equity_tracker/core/widgets/ledger_header_bar.dart';
import 'package:equity_tracker/core/widgets/month_selector_title.dart';

void main() {
  group('LedgerHeaderBar', () {
    testWidgets('centers MonthSelectorTitle exactly when 2 compact actions are present',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: LedgerHeaderBar(
              leading: CurrencyBadgeButton(
                currencyCodes: const ['TWD', 'JPY'],
                selectedCurrencyCode: 'TWD',
                onSelected: (_) {},
              ),
              center: MonthSelectorTitle(
                selectedDate: DateTime(2026, 11),
                onPrevious: () {},
                onNext: () {},
              ),
              actions: [
                HeaderActionButton(
                  icon: Icons.pie_chart_outline_rounded,
                  onPressed: () {},
                ),
                HeaderActionButton(
                  icon: Icons.search,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      );

      final centerRect = tester.getRect(find.byType(MonthSelectorTitle));
      final screenCenterX = 390.0 / 2.0;
      expect(centerRect.center.dx, closeTo(screenCenterX, 0.5));

      final pieRect = tester.getRect(find.byIcon(Icons.pie_chart_outline_rounded));
      final searchRect = tester.getRect(find.byIcon(Icons.search));
      expect(searchRect.left - pieRect.right, lessThan(24.0));
      expect(centerRect.right, lessThanOrEqualTo(pieRect.left));
    });

    testWidgets('centers MonthSelectorTitle with 1 action and prevents overlap on narrow screens',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: LedgerHeaderBar(
              leading: CurrencyBadgeButton(
                currencyCodes: const ['TWD', 'JPY'],
                selectedCurrencyCode: 'JPY',
                onSelected: (_) {},
              ),
              center: MonthSelectorTitle(
                selectedDate: DateTime(2026, 11),
                onPrevious: () {},
                onNext: () {},
              ),
              actions: [
                HeaderActionButton(
                  icon: Icons.pie_chart_outline_rounded,
                  onPressed: () {},
                ),
                HeaderActionButton(
                  icon: Icons.search,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      );

      final badgeRect = tester.getRect(find.byType(CurrencyBadgeButton));
      final centerRect = tester.getRect(find.byType(MonthSelectorTitle));
      final pieRect = tester.getRect(find.byIcon(Icons.pie_chart_outline_rounded));

      expect(badgeRect.right, lessThanOrEqualTo(centerRect.left));
      expect(centerRect.right, lessThanOrEqualTo(pieRect.left));
      expect(tester.takeException(), isNull);
    });

    testWidgets('provides transparent SystemUiOverlayStyle without status bar scrim',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            appBar: LedgerHeaderBar(
              center: const Text('2026/12'),
            ),
          ),
        ),
      );

      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.descendant(
          of: find.byType(LedgerHeaderBar),
          matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        ),
      );

      expect(region.value.statusBarColor, Colors.transparent);
      expect(region.value.systemStatusBarContrastEnforced, isFalse);
      expect(region.value.statusBarIconBrightness, Brightness.dark);
    });
  });
}
