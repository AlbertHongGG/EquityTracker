import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_draft.dart';
import 'package:equity_tracker/features/ai/domain/enums/ai_intent.dart';
import 'package:equity_tracker/features/ai/domain/models/workflow_interaction_spec.dart';
import 'package:equity_tracker/features/ai/domain/models/workflow_step_result.dart';

/// 待修正的使用者補充回答（強型別取代魔法字串字典）
class PendingCorrection {
  final String userInput;
  final String? question;

  const PendingCorrection({
    required this.userInput,
    this.question,
  });
}

/// 不可變記帳草稿狀態節點 (Immutable Value Object)
///
/// 確保任何 `BookkeepingSuspendedState` 保存的快照絕不會因後續 `resume` 原地修改而受污染。
class BookkeepingRecord {
  final AITransactionDraft data;
  final String? validationQuestion;
  final bool isResolved;
  final PendingCorrection? pendingCorrection;
  final bool storeResolvedByUser;
  final String? lastStoreLookupKey;
  final String? lastValidatedSignature;

  const BookkeepingRecord(
    this.data, {
    this.validationQuestion,
    this.isResolved = false,
    this.pendingCorrection,
    this.storeResolvedByUser = false,
    this.lastStoreLookupKey,
    this.lastValidatedSignature,
  });

  String get currentStoreLookupKey => '${data.locationClue}|${data.store}';

  String get currentValidationSignature => data.toMap().toString();

  BookkeepingRecord copyWith({
    AITransactionDraft? data,
    String? validationQuestion,
    bool clearValidationQuestion = false,
    bool? isResolved,
    PendingCorrection? pendingCorrection,
    bool clearPendingCorrection = false,
    bool? storeResolvedByUser,
    String? lastStoreLookupKey,
    String? lastValidatedSignature,
  }) {
    return BookkeepingRecord(
      data ?? this.data,
      validationQuestion: clearValidationQuestion
          ? null
          : (validationQuestion ?? this.validationQuestion),
      isResolved: isResolved ?? this.isResolved,
      pendingCorrection: clearPendingCorrection
          ? null
          : (pendingCorrection ?? this.pendingCorrection),
      storeResolvedByUser: storeResolvedByUser ?? this.storeResolvedByUser,
      lastStoreLookupKey: lastStoreLookupKey ?? this.lastStoreLookupKey,
      lastValidatedSignature:
          lastValidatedSignature ?? this.lastValidatedSignature,
    );
  }
}

/// 單步 Worker 執行上下文（不可變環境物件）
class BookkeepingContext {
  final int recordIndex;
  final List<BookkeepingRecord> allRecords;
  final String originalText;
  final List<AICategoryRef> categories;
  final DateTime currentDate;

  const BookkeepingContext({
    required this.recordIndex,
    required this.allRecords,
    required this.originalText,
    required this.categories,
    required this.currentDate,
  });
}

/// Worker 執行結果 (Sealed class)
sealed class BookkeepingWorkerOutcome {
  const BookkeepingWorkerOutcome();
}

/// Worker 完成轉換並回傳新的不可變 Record
final class WorkerRecordUpdated extends BookkeepingWorkerOutcome {
  final BookkeepingRecord updatedRecord;

  const WorkerRecordUpdated(this.updatedRecord);
}

/// Worker 需要使用者介入，掛起當前工作流
final class WorkerSuspended extends BookkeepingWorkerOutcome {
  final WorkflowStepResult stepResult;

  const WorkerSuspended(this.stepResult);
}

sealed class BookkeepingSuspendedState extends WorkflowSuspendedState {
  final int recordIndex;
  final List<BookkeepingRecord> records;
  final String originalText;

  const BookkeepingSuspendedState({
    required this.recordIndex,
    required this.records,
    required this.originalText,
  }) : super(intent: AIIntent.addTransaction);
}

final class StoreSelectionSuspendedState extends BookkeepingSuspendedState {
  final List<String> options;
  final String message;

  const StoreSelectionSuspendedState({
    required super.recordIndex,
    required super.records,
    required super.originalText,
    required this.options,
    required this.message,
  });

  @override
  WorkflowInteractionSpec get interactionSpec => OptionSelectionSpec(
        message: message,
        options: options,
      );
}

final class CorrectionSuspendedState extends BookkeepingSuspendedState {
  final String question;

  const CorrectionSuspendedState({
    required super.recordIndex,
    required super.records,
    required super.originalText,
    required this.question,
  });

  @override
  WorkflowInteractionSpec get interactionSpec => TextClarificationSpec(
        question: question,
      );
}
