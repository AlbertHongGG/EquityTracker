import 'package:equity_tracker/features/ai/domain/entities/ledger_analytics_report.dart';

class LedgerAnswerInput {
  final String originalUserQuery;
  final LedgerAnalyticsReport report;

  const LedgerAnswerInput({
    required this.originalUserQuery,
    required this.report,
  });
}
