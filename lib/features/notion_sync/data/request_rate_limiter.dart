import 'dart:async';

/// 輕量級非同步速率限制器：確保相鄰請求啟動間隔不小於 [minInterval]，
/// 並支援 429 限流冷卻（所有併發 worker 同步退避）。
class RequestRateLimiter {
  final Duration minInterval;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _wait;

  Future<void> _chain = Future.value();
  DateTime _nextAvailableAt = DateTime.fromMillisecondsSinceEpoch(0);

  RequestRateLimiter({
    this.minInterval = const Duration(milliseconds: 340),
    DateTime Function()? nowProvider,
    Future<void> Function(Duration)? wait,
  })  : _now = nowProvider ?? DateTime.now,
        _wait = wait ?? Future<void>.delayed;

  /// 取得一個發送槽位；同一時刻僅序列化排隊計算下一次可發送時間。
  Future<void> acquire() {
    final slot = _chain.then((_) async {
      final now = _now();
      if (_nextAvailableAt.isAfter(now)) {
        await _wait(_nextAvailableAt.difference(now));
      }
      _nextAvailableAt = _now().add(minInterval);
    });
    _chain = slot.catchError((_) {});
    return slot;
  }

  /// 遇到 HTTP 429 時推遲共用冷卻時間，避免其他 worker 接力撞限流。
  void penalize(Duration cooldown) {
    final until = _now().add(cooldown);
    if (until.isAfter(_nextAvailableAt)) {
      _nextAvailableAt = until;
    }
  }
}
