import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/notion_sync/data/request_rate_limiter.dart';

void main() {
  group('RequestRateLimiter', () {
    test('enforces minInterval across concurrent acquire calls', () async {
      var fakeNow = DateTime(2026, 12, 5, 12, 0, 0);
      final waited = <Duration>[];

      final limiter = RequestRateLimiter(
        minInterval: const Duration(milliseconds: 340),
        nowProvider: () => fakeNow,
        wait: (d) async {
          waited.add(d);
          fakeNow = fakeNow.add(d);
        },
      );

      await Future.wait([
        limiter.acquire(),
        limiter.acquire(),
        limiter.acquire(),
      ]);

      expect(waited, [
        const Duration(milliseconds: 340),
        const Duration(milliseconds: 340),
      ]);
    });

    test('penalize pushes next available slot by cooldown duration', () async {
      var fakeNow = DateTime(2026, 12, 5, 12, 0, 0);
      final waited = <Duration>[];

      final limiter = RequestRateLimiter(
        minInterval: const Duration(milliseconds: 340),
        nowProvider: () => fakeNow,
        wait: (d) async {
          waited.add(d);
          fakeNow = fakeNow.add(d);
        },
      );

      await limiter.acquire();
      limiter.penalize(const Duration(seconds: 2));
      await limiter.acquire();

      expect(waited.last, const Duration(seconds: 2));
    });
  });
}
