import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/widgets/calculator_pad.dart';
import 'package:equity_tracker/core/widgets/currency_sheet_icon_button.dart';
import 'package:equity_tracker/features/app/domain/creation_mode.dart';
import 'package:equity_tracker/features/app/widgets/center_action_dial_button.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_exchange/add_edit_exchange_screen.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_exchange/widgets/recent_exchange_reference_list.dart';
import 'package:equity_tracker/features/transaction/widgets/form/amount_currency_display.dart';
import 'package:equity_tracker/features/transaction/widgets/form/transaction_footer.dart';

void main() {
  group('Phase 3 Multi-Currency UI Widgets', () {
    testWidgets('CenterActionDialButton switches mode on vertical drag and activates current mode',
        (tester) async {
      CreationMode? activatedMode;
      var longPressed = false;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: CenterActionDialButton(
                  onActivate: (mode) => activatedMode = mode,
                  onLongPress: () => longPressed = true,
                ),
              ),
            ),
          ),
        ),
      );

      // 預設模式為 transaction，點擊觸發 transaction
      await tester.tap(find.byType(CenterActionDialButton));
      await tester.pump();
      expect(activatedMode, CreationMode.transaction);

      // 往上滑動切換為 exchange
      await tester.drag(
        find.byType(CenterActionDialButton),
        const Offset(0, -40),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(CenterActionDialButton));
      await tester.pump();
      expect(activatedMode, CreationMode.exchange);

      // 往下滑動切換回 transaction
      await tester.drag(
        find.byType(CenterActionDialButton),
        const Offset(0, 40),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(CenterActionDialButton));
      await tester.pump();
      expect(activatedMode, CreationMode.transaction);
      expect(longPressed, isFalse);
      expect(find.text('換匯'), findsNothing);
    });

    testWidgets('CurrencySheetIconButton opens CurrencyPickerSheet with only allowed ledger currencies',
        (tester) async {
      String? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              titleSpacing: 0,
              leadingWidth: 56,
              leading: Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Center(
                  child: CurrencySheetIconButton(
                    currencyCodes: const ['TWD', 'JPY'],
                    selectedCurrencyCode: 'TWD',
                    onSelected: (code) => selected = code,
                  ),
                ),
              ),
              centerTitle: true,
              title: const Text('2026/12'),
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.paid_outlined), findsOneWidget);
      await tester.tap(find.byIcon(Icons.paid_outlined));
      await tester.pumpAndSettle();

      // 嚴格只顯示帳本擁有的 TWD、JPY，不應出現未持有的 USD
      expect(find.text('VIEW CURRENCY'), findsOneWidget);
      expect(find.text('TWD'), findsOneWidget);
      expect(find.text('JPY'), findsOneWidget);
      expect(find.text('USD'), findsNothing);

      await tester.tap(find.text('JPY'));
      await tester.pumpAndSettle();
      expect(selected, 'JPY');
    });

    testWidgets('CalculatorPad enforces minorUnitDigits decimal precision',
        (tester) async {
      var val0 = '10';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CalculatorPad(
              value: val0,
              minorUnitDigits: 0,
              onChanged: (v) => val0 = v,
              onSubmit: () {},
            ),
          ),
        ),
      );

      // 0 位小數幣別點擊 '.' 不應改變數值
      await tester.tap(find.text('.'));
      await tester.pump();
      expect(val0, '10');

      var val2 = '12.3';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CalculatorPad(
              value: val2,
              minorUnitDigits: 2,
              onChanged: (v) => val2 = v,
              onSubmit: () {},
            ),
          ),
        ),
      );

      await tester.tap(find.text('4'));
      await tester.pump();
      expect(val2, '12.34');
    });

    testWidgets('AmountCurrencyDisplay renders plain tappable symbol without dropdown arrow',
        (tester) async {
      var currencyTapped = false;
      var amountTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AmountCurrencyDisplay(
                currencySymbol: 'NT\$',
                amountText: '675',
                accentColor: Colors.red,
                onCurrencyTap: () => currencyTapped = true,
                onAmountTap: () => amountTapped = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('NT\$'), findsOneWidget);
      expect(find.text('675'), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);

      await tester.tap(find.text('NT\$'));
      await tester.pump();
      expect(currencyTapped, isTrue);

      await tester.tap(find.text('675'));
      await tester.pump();
      expect(amountTapped, isTrue);
    });

    testWidgets('RecentExchangeReferenceList renders items with pure rate and emits selection',
        (tester) async {
      TransactionModel? selected;
      final sample = TransactionModel.exchange(
        id: 10,
        title: '台銀結匯',
        spent: Money(minorUnits: 20000, currencyCode: 'TWD'),
        received: Money(minorUnits: 95000, currencyCode: 'JPY'),
        date: DateTime(2026, 11, 18),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RecentExchangeReferenceList(
              exchanges: [sample],
              activeFromCurrencyCode: 'TWD',
              activeToCurrencyCode: 'JPY',
              onSelectReference: (tx) => selected = tx,
            ),
          ),
        ),
      );

      expect(find.text('近期換匯參考'), findsOneWidget);
      expect(find.text('11/18'), findsOneWidget);
      expect(find.text('台銀結匯'), findsOneWidget);
      expect(find.text('0.2105'), findsOneWidget);

      await tester.tap(find.text('台銀結匯'));
      await tester.pump();
      expect(selected, sample);
    });

    testWidgets('AddEditExchangeScreen renders centered swap, pure rate, and recent references',
        (tester) async {
      final existingExchange = TransactionModel.exchange(
        id: 1,
        title: '台銀結匯',
        spent: Money(minorUnits: 20000, currencyCode: 'TWD'),
        received: Money(minorUnits: 95000, currencyCode: 'JPY'),
        date: DateTime(2026, 12, 4),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: AddEditExchangeScreen(transaction: existingExchange),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('換匯紀錄'), findsNothing);
      expect(find.textContaining('FROM'), findsNothing);
      expect(find.textContaining('TO'), findsNothing);
      expect(find.byType(AmountCurrencyDisplay), findsNWidgets(2));
      expect(find.byIcon(Icons.swap_vert_rounded), findsOneWidget);
      expect(find.text('0.2105'), findsOneWidget);
      expect(find.textContaining('1 JPY ='), findsNothing);
      expect(find.byType(RecentExchangeReferenceList), findsOneWidget);
      expect(find.byType(TransactionFooter), findsOneWidget);
      expect(find.text('What is this for?'), findsOneWidget);

      // 點擊交換按鈕會反轉方向並同步反轉匯率 (95000 / 20000 = 4.7500)
      await tester.tap(find.byIcon(Icons.swap_vert_rounded));
      await tester.pumpAndSettle();
      expect(find.text('4.7500'), findsOneWidget);

      // 點擊匯率膠囊可開啟 4 位小數計算機編輯匯率
      await tester.tap(find.text('4.7500'));
      await tester.pumpAndSettle();
      expect(find.byType(CalculatorPad), findsOneWidget);
    });
  });
}
