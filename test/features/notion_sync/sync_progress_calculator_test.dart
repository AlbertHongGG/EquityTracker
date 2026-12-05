import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/notion_sync/domain/sync_progress_calculator.dart';

void main() {
  group('SyncProgressCalculator', () {
    test('backfillOnly maps push progress across 0.0 to 1.0 accurately', () {
      const calc = SyncProgressCalculator(
        mode: SyncProgressMode.backfillOnly,
        hasPendingPush: true,
      );

      expect(calc.forPush(completed: 532, total: 647), closeTo(0.8222, 0.001));
      expect(calc.forPush(completed: 647, total: 647), 1.0);
    });

    test('fullSync with pending push is monotonically non-decreasing across phases', () {
      const calc = SyncProgressCalculator(
        mode: SyncProgressMode.fullSync,
        hasPendingPush: true,
      );

      final pushMid = calc.forPush(completed: 50, total: 100);
      final pushDone = calc.forPush(completed: 100, total: 100);
      final pullMid = calc.forPullFetch(500);
      final write = calc.forLocalWrite();
      final finalize = calc.forFinalizing();

      expect(pushMid, closeTo(0.40, 0.001));
      expect(pushDone, closeTo(0.80, 0.001));
      expect(pullMid, greaterThan(pushDone));
      expect(write, greaterThan(pullMid));
      expect(finalize, greaterThan(write));
    });
  });
}
