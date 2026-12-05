import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:equity_tracker/core/providers/shared_prefs_provider.dart';
import 'package:equity_tracker/core/widgets/app_switch.dart';
import 'package:equity_tracker/core/widgets/currency_picker_sheet.dart';
import 'package:equity_tracker/features/settings/providers/settings_notifier.dart';
import 'package:equity_tracker/features/settings/screens/currency_settings_screen.dart';

void main() {
  group('CurrencySettingsScreen', () {
    Future<ProviderContainer> pumpScreen(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      await container.read(settingsNotifierProvider.future);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: CurrencySettingsScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      return container;
    }

    testWidgets(
      'renders immersive header without AppBar, back button, Checkbox, or decimal noise',
      (tester) async {
        await pumpScreen(tester);

        expect(find.byType(AppBar), findsNothing);
        expect(find.byIcon(Icons.arrow_back), findsNothing);
        expect(find.byType(Checkbox), findsNothing);
        expect(find.textContaining('位小數'), findsNothing);

        expect(find.text('Currencies'), findsOneWidget);
        expect(find.text('DEFAULT'), findsOneWidget);
        expect(find.text('ACTIVE CURRENCIES'), findsOneWidget);
        expect(find.text('Primary Currency'), findsOneWidget);
        expect(find.text('Primary'), findsOneWidget);
      },
    );

    testWidgets('selects new primary currency via CurrencyPickerSheet', (tester) async {
      final container = await pumpScreen(tester);

      await tester.tap(find.text('Primary Currency'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('PRIMARY CURRENCY'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(CurrencyPickerSheet),
          matching: find.text('日圓'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      final state = container.read(settingsNotifierProvider).value!;
      expect(state.primaryCurrencyCode, 'JPY');
      expect(state.enabledCurrencyCodes.first, 'JPY');

      // Drain the 3.5s InAppNotification auto-dismiss timer.
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('toggles secondary currency via AppSwitch', (tester) async {
      final container = await pumpScreen(tester);

      expect(
        container.read(settingsNotifierProvider).value!.enabledCurrencyCodes,
        isNot(contains('EUR')),
      );

      await tester.scrollUntilVisible(
        find.text('EUR'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();

      final eurRow = find.ancestor(
        of: find.text('EUR'),
        matching: find.byType(Row),
      );
      final eurSwitch = find.descendant(
        of: eurRow.first,
        matching: find.byType(AppSwitch),
      );

      await tester.tap(eurSwitch);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        container.read(settingsNotifierProvider).value!.enabledCurrencyCodes,
        contains('EUR'),
      );
    });
  });
}
