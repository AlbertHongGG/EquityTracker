import 'package:equity_tracker/features/payment_capture/domain/models/capture_rule.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/global_keyword_policy.dart';

class CaptureConfig {
  final bool isEnabled;
  final bool notifyOnSuccess;
  final String? defaultCategoryId;
  final GlobalKeywordPolicy globalKeywords;
  final List<CaptureRule> rules;

  const CaptureConfig({
    this.isEnabled = true,
    this.notifyOnSuccess = true,
    this.defaultCategoryId,
    this.globalKeywords = const GlobalKeywordPolicy(),
    this.rules = const [],
  });
}
