import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/widgets/sheet/permission_request_sheet.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/capture_rule.dart';
import 'package:equity_tracker/features/payment_capture/presentation/widgets/capture_rule_tile.dart';
import 'package:equity_tracker/features/payment_capture/presentation/widgets/global_keywords_sheet.dart';

void main() {
  group('Payment Capture UI Tests', () {
    testWidgets('CaptureRuleTile renders provider name and English Title prefix', (tester) async {
      bool toggledTo = true;
      const rule = CaptureRule(
        id: 'preset_esun',
        name: '玉山銀行',
        packageNames: ['com.esunbank'],
        titleKeywords: ['玉山'],
        transactionTitle: '玉山銀行刷卡',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CaptureRuleTile(
              rule: rule,
              onToggle: (val) => toggledTo = val,
            ),
          ),
        ),
      );

      expect(find.text('玉山銀行'), findsOneWidget);
      expect(find.text('Title: 玉山銀行刷卡'), findsOneWidget);
      expect(toggledTo, isTrue);
    });

    testWidgets('PermissionRequestSheet renders unified English copy and triggers confirm', (tester) async {
      bool confirmed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    PermissionRequestSheet.show(
                      context: context,
                      headerTitle: 'PAYMENT CAPTURE',
                      icon: Icons.notifications_active_rounded,
                      title: 'Enable Notification Access',
                      subtitle: 'Allow reading payment alerts to auto-log expenses',
                      buttonText: 'Grant Access',
                      onConfirm: () => confirmed = true,
                    );
                  },
                  child: const Text('Open'),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('PAYMENT CAPTURE'), findsOneWidget);
      expect(find.text('Enable Notification Access'), findsOneWidget);
      expect(find.text('Grant Access'), findsOneWidget);

      await tester.tap(find.text('Grant Access'));
      await tester.pumpAndSettle();

      expect(confirmed, isTrue);
    });

    testWidgets(
        'GlobalKeywordsSheet renders symmetric header reset button without helper text and saves defaults',
        (tester) async {
      List<String>? saved;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    GlobalKeywordsSheet.show(
                      context: context,
                      title: 'EXCLUDE KEYWORDS',
                      fieldLabel: 'Exclude Keywords',
                      hint: 'e.g. 驗證碼, OTP',
                      initialKeywords: const ['自訂字'],
                      defaultKeywords: const ['驗證碼', 'OTP'],
                      onSave: (val) => saved = val,
                    );
                  },
                  child: const Text('Open'),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('EXCLUDE KEYWORDS'), findsOneWidget);
      expect(find.byIcon(Icons.restore_rounded), findsOneWidget);
      expect(find.text('Reset to Defaults'), findsNothing);

      await tester.tap(find.byIcon(Icons.restore_rounded));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.check_rounded));
      await tester.pumpAndSettle();

      expect(saved, ['驗證碼', 'OTP']);
    });
  });
}
