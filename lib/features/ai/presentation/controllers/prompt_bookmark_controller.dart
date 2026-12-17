import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/features/ai/di/ai_providers.dart';
import 'package:equity_tracker/features/ai/domain/entities/prompt_bookmark.dart';

/// 新增書籤之語意化結果
enum BookmarkAddResult {
  /// 成功建立新書籤並置頂
  added,

  /// 相同內容已存在，已自動移至清單頂部
  movedToTop,

  /// 內容為空白，略過不存
  emptyRejected,
}

class PromptBookmarkController extends Notifier<List<PromptBookmark>> {
  int _idSeq = 0;

  @override
  List<PromptBookmark> build() {
    return ref.watch(promptBookmarkRepositoryProvider).loadBookmarks();
  }

  Future<BookmarkAddResult> addBookmark(String rawContent) async {
    final normalized = rawContent.trim();
    if (normalized.isEmpty) return BookmarkAddResult.emptyRejected;

    final existingIdx = state.indexWhere((b) => b.content == normalized);
    final List<PromptBookmark> next;
    final BookmarkAddResult result;

    if (existingIdx >= 0) {
      final existing = state[existingIdx];
      next = [
        existing,
        ...state.where((b) => b.id != existing.id),
      ];
      result = BookmarkAddResult.movedToTop;
    } else {
      final now = DateTime.now();
      _idSeq++;
      final created = PromptBookmark(
        id: 'bm_${now.microsecondsSinceEpoch}_$_idSeq',
        content: normalized,
        createdAt: now,
      );
      next = [created, ...state];
      result = BookmarkAddResult.added;
    }

    state = List<PromptBookmark>.unmodifiable(next);
    await ref.read(promptBookmarkRepositoryProvider).saveBookmarks(state);
    return result;
  }

  Future<void> deleteBookmark(String id) async {
    final next = state.where((b) => b.id != id).toList(growable: false);
    if (next.length == state.length) return;
    state = List<PromptBookmark>.unmodifiable(next);
    await ref.read(promptBookmarkRepositoryProvider).saveBookmarks(state);
  }

  Future<void> resetToDefaults() async {
    final fresh =
        await ref.read(promptBookmarkRepositoryProvider).resetToDefaults();
    state = fresh;
  }
}

final promptBookmarkControllerProvider =
    NotifierProvider<PromptBookmarkController, List<PromptBookmark>>(
  PromptBookmarkController.new,
);
