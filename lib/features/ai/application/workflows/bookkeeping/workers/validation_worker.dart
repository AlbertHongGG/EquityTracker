import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/bookkeeping_state.dart';
import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/workers/i_bookkeeping_worker.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/validation_agent/validation_agent.dart';

class ValidationWorker implements IBookkeepingWorker {
  final ValidationAgent validationAgent;

  ValidationWorker(this.validationAgent);

  @override
  Future<bool> requiresProcessing(BookkeepingRecord record) async {
    if (record.isResolved || record.pendingCorrection != null) return false;
    return record.currentValidationSignature != record.lastValidatedSignature;
  }

  @override
  Future<BookkeepingWorkerOutcome> process(
    BookkeepingRecord record,
    BookkeepingContext context, {
    void Function(String)? onProgress,
  }) async {
    onProgress?.call('驗證商品資訊...');
    final validationResponse = await validationAgent.execute(
      ValidationInput(record: record.data),
    );

    final signature = record.currentValidationSignature;

    if (validationResponse.isValid) {
      onProgress?.call('資訊確認無誤。');
      return WorkerRecordUpdated(
        record.copyWith(
          clearValidationQuestion: true,
          lastValidatedSignature: signature,
        ),
      );
    }

    final question = validationResponse.question ?? '請補充缺失的資訊。';
    final updatedRecord = record.copyWith(
      validationQuestion: question,
      lastValidatedSignature: signature,
    );
    final updatedRecords = List<BookkeepingRecord>.from(context.allRecords);
    updatedRecords[context.recordIndex] = updatedRecord;

    return WorkerSuspended(
      WorkflowRequiresInput(
        CorrectionSuspendedState(
          recordIndex: context.recordIndex,
          records: List<BookkeepingRecord>.unmodifiable(updatedRecords),
          originalText: context.originalText,
          question: question,
        ),
        promptMessage: question,
      ),
    );
  }
}
