import 'package:equity_tracker/features/ai/domain/entities/prompt_bookmark.dart';

/// AI 常用指令書籤儲存介面 (Port)
abstract interface class IPromptBookmarkRepository {
  List<PromptBookmark> loadBookmarks();

  Future<void> saveBookmarks(List<PromptBookmark> bookmarks);

  Future<List<PromptBookmark>> resetToDefaults();
}
