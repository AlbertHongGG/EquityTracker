import 'package:equity_tracker/features/notion_sync/domain/notion_schema.dart';

class NotionTypeMismatch {
  final String columnName;
  final NotionPropertyType expected;
  final String actualApiType;

  const NotionTypeMismatch({
    required this.columnName,
    required this.expected,
    required this.actualApiType,
  });
}

class NotionSchemaValidationResult {
  final List<String> missingColumns;
  final List<NotionTypeMismatch> mismatchedTypes;

  const NotionSchemaValidationResult({
    this.missingColumns = const [],
    this.mismatchedTypes = const [],
  });

  bool get isValid => missingColumns.isEmpty && mismatchedTypes.isEmpty;

  String buildErrorMessage() {
    final parts = <String>[];
    if (missingColumns.isNotEmpty) {
      final formatted = missingColumns.map((name) {
        final expected = NotionSchema.requiredProperties[name];
        return expected != null ? '$name (${expected.displayName})' : name;
      }).join(', ');
      parts.add('Missing columns: $formatted');
    }
    if (mismatchedTypes.isNotEmpty) {
      final formatted = mismatchedTypes
          .map(
            (m) =>
                '${m.columnName} (expected ${m.expected.displayName}, got ${m.actualApiType})',
          )
          .join(', ');
      parts.add('Invalid column types: $formatted');
    }
    return parts.join('; ');
  }
}

class NotionVerificationResult {
  final bool isReachable;
  final NotionSchemaValidationResult? schemaResult;
  final String? errorMessage;

  const NotionVerificationResult._({
    required this.isReachable,
    this.schemaResult,
    this.errorMessage,
  });

  factory NotionVerificationResult.success() =>
      const NotionVerificationResult._(isReachable: true);

  factory NotionVerificationResult.unreachable([String? message]) =>
      NotionVerificationResult._(
        isReachable: false,
        errorMessage:
            message ?? 'Failed to connect to Notion. Check your Token and Database ID.',
      );

  factory NotionVerificationResult.invalidSchema(
    NotionSchemaValidationResult result,
  ) =>
      NotionVerificationResult._(
        isReachable: true,
        schemaResult: result,
        errorMessage: result.buildErrorMessage(),
      );

  bool get isSuccess => isReachable && (schemaResult?.isValid ?? true);
}

/// 純函式 Notion Database Schema 驗證器（零網路依賴）。
class NotionSchemaValidator {
  NotionSchemaValidator._();

  static NotionSchemaValidationResult validate(
    Map<String, dynamic> remoteProperties,
  ) {
    final missing = <String>[];
    final mismatched = <NotionTypeMismatch>[];

    for (final entry in NotionSchema.requiredProperties.entries) {
      final prop = remoteProperties[entry.key];
      if (prop is! Map) {
        missing.add(entry.key);
        continue;
      }
      final actualType = prop['type']?.toString() ?? 'unknown';
      if (actualType != entry.value.apiType) {
        mismatched.add(
          NotionTypeMismatch(
            columnName: entry.key,
            expected: entry.value,
            actualApiType: actualType,
          ),
        );
      }
    }

    return NotionSchemaValidationResult(
      missingColumns: missing,
      mismatchedTypes: mismatched,
    );
  }
}
