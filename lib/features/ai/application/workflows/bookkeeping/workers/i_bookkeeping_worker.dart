import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/bookkeeping_state.dart';

abstract interface class IBookkeepingWorker {
  Future<bool> requiresProcessing(BookkeepingRecord record);

  Future<BookkeepingWorkerOutcome> process(
    BookkeepingRecord record,
    BookkeepingContext context, {
    void Function(String)? onProgress,
  });
}
