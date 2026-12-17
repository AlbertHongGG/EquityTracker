import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:equity_tracker/core/providers/shared_prefs_provider.dart';
import 'package:equity_tracker/features/ai/infrastructure/persistence/prefs_prompt_bookmark_repository.dart';
import 'package:equity_tracker/features/ai/presentation/controllers/prompt_bookmark_controller.dart';

void main() {
  group('PromptBookmarkController & PrefsPromptBookmarkRepository', () {
    test('首次載入初始化預設書籤；使用者全數刪除後重啟維持空清單不復活', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container1 = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container1.dispose);

      final initial = container1.read(promptBookmarkControllerProvider);
      expect(
        initial.length,
        PrefsPromptBookmarkRepository.defaultBookmarks.length,
      );

      final notifier =
          container1.read(promptBookmarkControllerProvider.notifier);
      for (final bm in initial) {
        await notifier.deleteBookmark(bm.id);
      }
      expect(container1.read(promptBookmarkControllerProvider), isEmpty);

      // 模擬 App 重啟：以同一份 SharedPreferences 重建 Container
      final container2 = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container2.dispose);
      expect(container2.read(promptBookmarkControllerProvider), isEmpty);
    });

    test('新增書籤自動去重置頂、拒收空白並支援重置預設', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final notifier =
          container.read(promptBookmarkControllerProvider.notifier);

      expect(
        await notifier.addBookmark('   '),
        BookmarkAddResult.emptyRejected,
      );

      expect(
        await notifier.addBookmark('將近期 280 元信用卡改成高鐵'),
        BookmarkAddResult.added,
      );
      expect(
        container.read(promptBookmarkControllerProvider).first.content,
        '將近期 280 元信用卡改成高鐵',
      );

      expect(
        await notifier.addBookmark('查詢這個月喝了幾次飲料'),
        BookmarkAddResult.added,
      );
      expect(
        await notifier.addBookmark('  將近期 280 元信用卡改成高鐵  '),
        BookmarkAddResult.movedToTop,
      );

      final list = container.read(promptBookmarkControllerProvider);
      expect(list.first.content, '將近期 280 元信用卡改成高鐵');
      expect(
        list.where((b) => b.content == '將近期 280 元信用卡改成高鐵'),
        hasLength(1),
      );

      await notifier.resetToDefaults();
      expect(
        container.read(promptBookmarkControllerProvider).length,
        PrefsPromptBookmarkRepository.defaultBookmarks.length,
      );
    });
  });
}
