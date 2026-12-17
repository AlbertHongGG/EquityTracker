import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_ai_chat_history_repository.dart';
import 'package:equity_tracker/features/ai/infrastructure/persistence/chat_message_codec.dart';

/// 基於應用程式文件目錄的 AI 對話歷史檔案儲存實作
///
/// 存放路徑：`${baseDir}/.runtime/ai/chat_history.json`
/// - 透過序列寫入鏈 (`_writeQueue`) 防止快速連發訊息之並發競態。
/// - 寫入時先落盤 `.tmp` 再原子 `rename`，杜絕寫到一半閃退導致歷史檔截斷。
class FileAiChatHistoryRepository implements IAiChatHistoryRepository {
  static const String _relativeDir = '.runtime/ai';
  static const String _fileName = 'chat_history.json';

  final Future<Directory> Function() _baseDirectoryProvider;
  Future<void> _writeQueue = Future.value();

  FileAiChatHistoryRepository({
    Future<Directory> Function()? baseDirectoryProvider,
  }) : _baseDirectoryProvider =
            baseDirectoryProvider ?? getApplicationDocumentsDirectory;

  Future<File> _resolveFile() async {
    final baseDir = await _baseDirectoryProvider();
    final dir = Directory('${baseDir.path}/$_relativeDir');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}/$_fileName');
  }

  @override
  Future<List<ChatMessage>> loadMessages() async {
    await _writeQueue;
    try {
      final file = await _resolveFile();
      if (!await file.exists()) return const [];
      final raw = await file.readAsString();
      return ChatMessageCodec.decodeList(raw);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveMessages(List<ChatMessage> messages) {
    final snapshot = List<ChatMessage>.unmodifiable(messages);
    return _enqueue(() async {
      final file = await _resolveFile();
      final tmpFile = File('${file.path}.tmp');
      final encoded = ChatMessageCodec.encodeList(snapshot);
      await tmpFile.writeAsString(encoded, mode: FileMode.write, flush: true);
      if (await file.exists()) {
        await file.delete();
      }
      await tmpFile.rename(file.path);
    });
  }

  @override
  Future<void> clearMessages() {
    return _enqueue(() async {
      final file = await _resolveFile();
      if (await file.exists()) {
        await file.delete();
      }
      final tmpFile = File('${file.path}.tmp');
      if (await tmpFile.exists()) {
        await tmpFile.delete();
      }
    });
  }

  Future<void> _enqueue(Future<void> Function() task) {
    final next = _writeQueue.catchError((_) {}).then((_) => task());
    _writeQueue = next.catchError((_) {});
    return next;
  }
}
