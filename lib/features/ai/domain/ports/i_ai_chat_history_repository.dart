import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';

/// AI 對話歷史本地持久化介面 (Port)
///
/// 僅保存已提交之訊息流（含結構化附件），刻意不持久化掛起中的互動快照
/// （`WorkflowSuspendedState`），避免跨重開後誤觸過時確認狀態。
abstract interface class IAiChatHistoryRepository {
  Future<List<ChatMessage>> loadMessages();

  Future<void> saveMessages(List<ChatMessage> messages);

  Future<void> clearMessages();
}
