import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:equity_tracker/core/providers/repository_providers.dart';
import 'package:equity_tracker/core/providers/shared_prefs_provider.dart';
import 'package:equity_tracker/core/widgets/app_switch.dart';
import 'package:equity_tracker/core/widgets/premium_config_header.dart';
import 'package:equity_tracker/features/ai/presentation/screens/ai_settings_screen.dart';
import 'package:equity_tracker/features/notion_sync/domain/sync_state_repository.dart';
import 'package:equity_tracker/features/notion_sync/screens/notion_config_screen.dart';

class _StubSyncStateRepository implements ISyncStateRepository {
  @override
  Future<Map<String, dynamic>> exportState() async => {};
  @override
  Future<String> getDatabaseId() async => '';
  @override
  Future<bool> getIsEnabled() async => false;
  @override
  Future<List<String>?> getLastPullIds() async => null;
  @override
  Future<String?> getLastSyncTime() async => null;
  @override
  Future<int> getMarkedSchemaVersion() async => 0;
  @override
  Future<String?> getPrevSyncTime() async => null;
  @override
  Future<int> getSyncedSchemaVersion() async => 0;
  @override
  Future<String> getToken() async => '';
  @override
  Future<void> importState(Map<String, dynamic> state) async {}
  @override
  Future<void> resetCursors() async {}
  @override
  Future<void> setDatabaseId(String dbId) async {}
  @override
  Future<void> setIsEnabled(bool isEnabled) async {}
  @override
  Future<void> setLastPullIds(List<String> ids) async {}
  @override
  Future<void> setLastSyncTime(String isoTime) async {}
  @override
  Future<void> setMarkedSchemaVersion(int version) async {}
  @override
  Future<void> setPrevSyncTime(String isoTime) async {}
  @override
  Future<void> setSyncedSchemaVersion(int version) async {}
  @override
  Future<void> setToken(String token) async {}
}

void main() {
  group('Unified Settings UI Tests', () {
    testWidgets('AiSettingsScreen uses SettingsSection headers for all groups',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: const MaterialApp(home: AiSettingsScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(AppBar), findsNothing);
      expect(find.text('GOOGLE MAPS'), findsOneWidget);
      expect(find.text('AI ENGINE'), findsOneWidget);
      expect(find.text('Place API'), findsOneWidget);
      expect(find.text('Enrich merchant names & locations'), findsNothing);
      expect(find.text('AI Agent'), findsOneWidget);
      expect(find.text('Smart categorization & insights'), findsNothing);
    });

    testWidgets(
        'NotionConfigScreen places master switch in GENERAL section and keeps header clean',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            syncStateRepositoryProvider
                .overrideWithValue(_StubSyncStateRepository()),
          ],
          child: const MaterialApp(home: NotionConfigScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(AppBar), findsNothing);
      expect(find.text('GENERAL'), findsOneWidget);
      expect(find.text('CREDENTIALS'), findsOneWidget);
      expect(find.text('Notion Sync'), findsOneWidget);
      expect(find.text('Auto-sync transactions to Notion'), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);

      // Header must not contain any AppSwitch.
      expect(
        find.descendant(
          of: find.byType(PremiumConfigHeader),
          matching: find.byType(AppSwitch),
        ),
        findsNothing,
      );
    });
  });
}
