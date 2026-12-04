import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 底部中央新增按鈕所支援的操作模式（具開放封閉性，未來可直接擴充新模式）。
enum CreationMode {
  transaction(routePath: '/add-transaction', label: '記帳'),
  exchange(routePath: '/add-exchange', label: '換匯');

  final String routePath;
  final String label;

  const CreationMode({
    required this.routePath,
    required this.label,
  });

  /// 依滑動方向循環切換模式（direction > 0 為下一個，direction < 0 為上一個）。
  CreationMode step(int direction) {
    final total = CreationMode.values.length;
    final nextIndex = (index + (direction >= 0 ? 1 : -1) + total) % total;
    return CreationMode.values[nextIndex];
  }
}

class CreationModeNotifier extends Notifier<CreationMode> {
  @override
  CreationMode build() => CreationMode.transaction;

  void cycle(int direction) {
    state = state.step(direction);
  }

  void setMode(CreationMode mode) {
    state = mode;
  }
}

final creationModeProvider =
    NotifierProvider<CreationModeNotifier, CreationMode>(
  CreationModeNotifier.new,
);
