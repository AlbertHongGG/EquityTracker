import 'package:equity_tracker/features/ai/domain/ports/i_ai_chat_history_repository.dart';
import 'package:equity_tracker/features/ai/domain/ports/i_prompt_bookmark_repository.dart';
import 'package:equity_tracker/features/notion_sync/domain/sync_state_repository.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';
import 'package:equity_tracker/features/payment_capture/data/payment_capture_repository.dart';
import 'package:equity_tracker/core/logging/data/log_file_storage.dart';

class WipeAllDataUseCase {
  final ISyncStateRepository _syncStateRepository;
  final TransactionRepository _transactionRepository;
  final PaymentCaptureRepository? _paymentCaptureRepository;
  final LogFileStorage _logFileStorage;
  final IAiChatHistoryRepository? _aiChatHistoryRepository;
  final IPromptBookmarkRepository? _promptBookmarkRepository;

  WipeAllDataUseCase(
    this._syncStateRepository,
    this._transactionRepository, [
    this._paymentCaptureRepository,
    LogFileStorage? logFileStorage,
    this._aiChatHistoryRepository,
    this._promptBookmarkRepository,
  ]) : _logFileStorage = logFileStorage ?? LogFileStorage();

  /// Wipes all local transactions and unlinks Notion sync state atomically.
  Future<void> execute() async {
    // 1. Unlink Notion and wipe cursors to prevent split-brain state
    await _syncStateRepository.resetCursors();

    // 2. Wipe all local data
    await _transactionRepository.clearAllTransactions();
    await _transactionRepository.clearAllRecurringTransactions();

    // 3. Reset payment capture rules & global keywords to defaults
    await _paymentCaptureRepository?.resetToDefaults();

    // 4. Wipe AI chat history & reset bookmarks
    await _aiChatHistoryRepository?.clearMessages();
    await _promptBookmarkRepository?.resetToDefaults();

    // 5. Wipe runtime logs
    await _logFileStorage.clearAllLogs();
  }
}
