import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/transaction/data/merchant_info.dart';
import 'package:equity_tracker/features/transaction/data/transaction_details_draft.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/animated_save_button.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/save_button_status.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/transaction_details_bottom_sheet.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/transaction_footer.dart';

void main() {
  group('TransactionFooter (Floating Action Island)', () {
    testWidgets('renders icon-only details button and icon-only save button without text',
        (tester) async {
      bool detailsTapped = false;
      bool saved = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TransactionFooter(
              hasDetails: false,
              onDetailsTap: () => detailsTapped = true,
              onSave: () => saved = true,
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.receipt_long_outlined), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.text('Save'), findsNothing);
      expect(find.text('明細'), findsNothing);

      await tester.tap(find.byIcon(Icons.receipt_long_outlined));
      await tester.pumpAndSettle();
      expect(detailsTapped, isTrue);

      await tester.tap(find.byIcon(Icons.check_rounded));
      await tester.pumpAndSettle();
      expect(saved, isTrue);
    });

    testWidgets('animates indicator dot scale based on hasDetails', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TransactionFooter(
              hasDetails: false,
              onDetailsTap: () {},
              onSave: () {},
            ),
          ),
        ),
      );

      final dotFinder = find.byType(AnimatedScale);
      expect(dotFinder, findsOneWidget);
      expect(tester.widget<AnimatedScale>(dotFinder).scale, 0.0);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TransactionFooter(
              hasDetails: true,
              detailsVersion: 1,
              onDetailsTap: () {},
              onSave: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.widget<AnimatedScale>(dotFinder).scale, 1.0);
    });
  });

  group('AnimatedSaveButton', () {
    testWidgets('handles idle, saving (blocks taps), success (CustomPaint), and error states',
        (tester) async {
      int tapCount = 0;

      Widget buildSubject(SaveButtonStatus status) {
        return MaterialApp(
          home: Scaffold(
            body: AnimatedSaveButton(
              status: status,
              onPressed: () => tapCount++,
            ),
          ),
        );
      }

      // 1. idle
      await tester.pumpWidget(buildSubject(SaveButtonStatus.idle));
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.tap(find.byType(AnimatedSaveButton));
      await tester.pump();
      expect(tapCount, 1);

      // 2. saving: blocks duplicate taps and shows progress indicator
      await tester.pumpWidget(buildSubject(SaveButtonStatus.saving));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(AnimatedSaveButton));
      await tester.pump();
      expect(tapCount, 1);

      // 3. success: renders CustomPaint checkmark path
      await tester.pumpWidget(buildSubject(SaveButtonStatus.success));
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.descendant(
          of: find.byType(AnimatedSaveButton),
          matching: find.byType(CustomPaint),
        ),
        findsAtLeastNWidgets(1),
      );

      // 4. error: triggers shake animation cleanly and allows retry
      await tester.pumpWidget(buildSubject(SaveButtonStatus.error));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.tap(find.byType(AnimatedSaveButton));
      await tester.pump();
      expect(tapCount, 2);
    });
  });

  group('TransactionDetailsBottomSheet', () {
    testWidgets('edits all 4 fields, enforces 8-digit taxId, and returns normalized draft',
        (tester) async {
      TransactionDetailsDraft? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await TransactionDetailsBottomSheet.show(
                    context: context,
                    initialDraft: const TransactionDetailsDraft(
                      note: '舊註解',
                      merchantInfo: MerchantInfo(name: '舊營業人'),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(4));

      await tester.enterText(fields.at(0), '  停車費 x1  ');
      await tester.enterText(fields.at(1), '京站實業股份有限公司');
      await tester.enterText(fields.at(2), '1234567890abc');
      await tester.enterText(fields.at(3), '台北市大同區承德路一段1號');

      await tester.tap(find.byIcon(Icons.check_rounded));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.note, '停車費 x1');
      expect(result!.merchantInfo.name, '京站實業股份有限公司');
      expect(result!.merchantInfo.taxId, '12345678');
      expect(result!.merchantInfo.address, '台北市大同區承德路一段1號');
    });
  });
}
