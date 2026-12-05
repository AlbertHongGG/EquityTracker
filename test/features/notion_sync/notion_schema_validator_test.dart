import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_schema.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_schema_validator.dart';

void main() {
  Map<String, dynamic> fullValidProperties() {
    return {
      for (final entry in NotionSchema.requiredProperties.entries)
        entry.key: {'type': entry.value.apiType},
    };
  }

  group('NotionSchemaValidator', () {
    test('passes when all required columns and types match', () {
      final result = NotionSchemaValidator.validate(fullValidProperties());
      expect(result.isValid, isTrue);
      expect(result.missingColumns, isEmpty);
      expect(result.mismatchedTypes, isEmpty);
    });

    test('reports missing columns with expected display types', () {
      final props = fullValidProperties()
        ..remove(NotionSchema.note)
        ..remove(NotionSchema.counterAmount);

      final result = NotionSchemaValidator.validate(props);
      expect(result.isValid, isFalse);
      expect(result.missingColumns, [NotionSchema.counterAmount, NotionSchema.note]);
      expect(result.buildErrorMessage(), contains('備註 (Text)'));
      expect(result.buildErrorMessage(), contains('換入金額 (Number)'));
    });

    test('reports mismatched column types', () {
      final props = fullValidProperties();
      props[NotionSchema.note] = {'type': 'select'};
      props[NotionSchema.amount] = {'type': 'rich_text'};

      final result = NotionSchemaValidator.validate(props);
      expect(result.isValid, isFalse);
      expect(result.mismatchedTypes.length, 2);
      expect(result.buildErrorMessage(), contains('備註 (expected Text, got select)'));
      expect(result.buildErrorMessage(), contains('金額 (expected Number, got rich_text)'));
    });
  });
}
