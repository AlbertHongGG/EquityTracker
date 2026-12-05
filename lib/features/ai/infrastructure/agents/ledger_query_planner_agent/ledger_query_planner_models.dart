import 'package:equity_tracker/features/ai/domain/entities/ai_category_ref.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_query_plan.dart';

class LedgerQueryPlanInput {
  final String userInput;
  final DateTime currentDate;
  final List<AICategoryRef> categories;

  const LedgerQueryPlanInput({
    required this.userInput,
    required this.currentDate,
    required this.categories,
  });
}

sealed class LedgerQueryPlanResult {
  const LedgerQueryPlanResult();
}

final class LedgerQueryPlanned extends LedgerQueryPlanResult {
  final LedgerQueryPlan plan;

  const LedgerQueryPlanned(this.plan);
}

final class LedgerQueryNeedsClarification extends LedgerQueryPlanResult {
  final String question;

  const LedgerQueryNeedsClarification(this.question);
}
