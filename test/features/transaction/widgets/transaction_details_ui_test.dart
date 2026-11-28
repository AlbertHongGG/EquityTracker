import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/transaction/data/merchant_info.dart';
import 'package:equity_tracker/features/transaction/data/transaction_details_draft.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/transaction_details_bottom_sheet.dart';
import 'package:equity_tracker/features/transaction/screens/add_edit_transaction/transaction_footer.dart';

void main() {
  group('TransactionFooter', () {
    testWidgets('renders icon-only details button and save button without text on icon button',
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
      expect(find.text('Save'), findsOneWidget);
      // 確認沒有任何明細文字標籤
      expect(find.text('明細'), findsNothing);

      await tester.tap(find.byIcon(Icons.receipt_long_outlined));
      await tester.pumpAndSettle();
      expect(detailsTapped, isTrue);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved, isTrue);
    });

    testWidgets('shows indicator dot only when hasDetails is true', (tester) async {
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

      expect(find.byType(Positioned), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TransactionFooter(
              hasDetails: true,
              onDetailsTap: () {},
              onSave: () {},
            ),
          ),
        ),
      );

      expect(find.byType(Positioned), findsOneWidget);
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
