import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/notion_sync/domain/sync_progress_calculator.dart';

void main() {
  group('SyncProgressCalculator', () {
    test('reconcileAll allocates 0-15% to fetch and 15-100% to apply', () {
      const calc = SyncProgressCalculator(mode: SyncProgressMode.reconcileAll);

      expect(calc.forReconcileFetch(1000), closeTo(0.075, 0.001));
      expect(calc.forReconcileApply(completed: 5, total: 10), closeTo(0.575, 0.001));
      expect(calc.forReconcileApply(completed: 10, total: 10), 1.0);
    });

    test('incrementalSync with pending push is monotonically non-decreasing across phases', () {
      const calc = SyncProgressCalculator(
        mode: SyncProgressMode.incrementalSync,
        hasPendingPush: true,
      );

      final pushMid = calc.forPush(completed: 50, total: 100);
      final pushDone = calc.forPush(completed: 100, total: 100);
      final pullMid = calc.forPullFetch(500);
      final write = calc.forLocalWrite();
      final finalize = calc.forFinalizing();

      expect(pushMid, closeTo(0.30, 0.001));
      expect(pushDone, closeTo(0.60, 0.001));
      expect(pullMid, greaterThan(pushDone));
      expect(write, greaterThan(pullMid));
      expect(finalize, greaterThan(write));
    });
  });
}
