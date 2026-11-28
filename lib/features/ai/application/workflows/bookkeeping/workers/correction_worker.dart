import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/bookkeeping_state.dart';
import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/workers/i_bookkeeping_worker.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/correction_agent/correction_agent.dart';

class CorrectionWorker implements IBookkeepingWorker {
  final CorrectionAgent correctionAgent;

  CorrectionWorker(this.correctionAgent);

  @override
  Future<bool> requiresProcessing(BookkeepingRecord record) async {
    return record.pendingCorrection != null;
  }

  @override
  Future<BookkeepingWorkerOutcome> process(
    BookkeepingRecord record,
    BookkeepingContext context, {
    void Function(String)? onProgress,
  }) async {
    final pending = record.pendingCorrection!;
    onProgress?.call('處理您的補充資訊...');

    final correctionResponse = await correctionAgent.execute(
      CorrectionInput(
        record: record.data,
        answer: pending.userInput,
        question: pending.question ?? record.validationQuestion,
        categories: context.categories,
        currentDate: context.currentDate,
      ),
    );

    final corrected = correctionResponse.record;
    final sanitizedCategoryId = _sanitizeCategoryId(
      corrected.categoryId ?? record.data.categoryId,
      isExpense: corrected.isExpense,
      categories: context.categories,
    );

    final mergedData = corrected.copyWith(
      categoryId: sanitizedCategoryId,
      date: corrected.date ?? record.data.date,
    );

    return WorkerRecordUpdated(
      record.copyWith(
        data: mergedData,
        clearPendingCorrection: true,
        clearValidationQuestion: true,
      ),
    );
  }

  String? _sanitizeCategoryId(
    String? candidateId, {
    required bool isExpense,
    required List<AICategoryRef> categories,
  }) {
    final matchingPool =
        categories.where((c) => c.isExpense == isExpense).toList();
    final pool = matchingPool.isNotEmpty ? matchingPool : categories;
    if (pool.isEmpty) return candidateId;

    final validIds = pool.map((c) => c.id).toSet();
    if (candidateId != null && validIds.contains(candidateId)) {
      return candidateId;
    }

    return pool
        .firstWhere(
          (c) => c.name == '其他',
          orElse: () => pool.first,
        )
        .id;
  }
}
