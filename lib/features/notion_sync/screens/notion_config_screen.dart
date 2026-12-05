import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/widgets/app_switch.dart';
import 'package:equity_tracker/core/widgets/immersive_scaffold.dart';
import 'package:equity_tracker/core/widgets/premium_config_header.dart';
import 'package:equity_tracker/features/notion_sync/controllers/notion_config_controller.dart';
import 'package:equity_tracker/features/notion_sync/controllers/sync_progress_controller.dart';
import 'package:equity_tracker/features/notion_sync/services/notion_sync_service.dart';
import 'package:equity_tracker/features/settings/widgets/common/settings_section.dart';
import 'package:equity_tracker/features/settings/widgets/common/settings_text_field_tile.dart';
import 'package:equity_tracker/features/settings/widgets/common/settings_tile.dart';

class NotionConfigScreen extends ConsumerStatefulWidget {
  const NotionConfigScreen({super.key});

  @override
  ConsumerState<NotionConfigScreen> createState() => _NotionConfigScreenState();
}

class _NotionConfigScreenState extends ConsumerState<NotionConfigScreen> {
  late final TextEditingController _tokenController;
  late final TextEditingController _dbIdController;

  @override
  void initState() {
    super.initState();
    _tokenController = TextEditingController();
    _dbIdController = TextEditingController();
  }

  @override
  void dispose() {
    _tokenController.dispose();
    _dbIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notionConfigControllerProvider);
    final controller = ref.read(notionConfigControllerProvider.notifier);

    if (_tokenController.text.isEmpty && state.token.isNotEmpty) {
      _tokenController.text = state.token;
    }
    if (_dbIdController.text.isEmpty && state.dbId.isNotEmpty) {
      _dbIdController.text = state.dbId;
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = theme.colorScheme.primary;

    return ImmersiveScaffold(
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const PremiumConfigHeader(
            title: 'Notion\nIntegration',
            subtitle: 'CLOUD SYNC',
          ),
          SettingsSection(
            title: 'GENERAL',
            children: [
              SettingsTile(
                icon: Icons.sync_rounded,
                iconColor: primaryColor,
                title: 'Notion Sync',
                subtitle: 'Auto-sync transactions to Notion',
                trailing: AppSwitch(
                  value: state.isEnabled,
                  onChanged: (val) {
                    controller.toggleEnabled(val);
                    HapticFeedback.lightImpact();
                  },
                  activeColor: primaryColor,
                ),
              ),
            ],
          ),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 250),
            opacity: state.isEnabled ? 1.0 : 0.4,
            child: IgnorePointer(
              ignoring: !state.isEnabled,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SettingsSection(
                    title: 'CREDENTIALS',
                    children: [
                      SettingsTextFieldTile(
                        icon: Icons.key_rounded,
                        iconColor: primaryColor,
                        hint: 'Integration Token',
                        controller: _tokenController,
                        obscureText: true,
                        isEnabled: state.isEnabled,
                      ),
                      SettingsTextFieldTile(
                        icon: Icons.table_chart_rounded,
                        iconColor: primaryColor,
                        hint: 'Database ID',
                        controller: _dbIdController,
                        isEnabled: state.isEnabled,
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.info_outline_rounded,
                            size: 14,
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Columns: 名稱, 交易類型, 幣別, 金額, 類別, 時間, 換入幣別, 換入金額, 備註',
                            style: TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 12,
                              color: isDark ? Colors.white38 : Colors.black38,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 16),
                        _buildSyncProgress(ref, isDark),
                        const SizedBox(height: 20),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: state.isVerifying || state.isLoading
                                ? null
                                : () {
                                    controller.saveAndVerify(
                                      _tokenController.text,
                                      _dbIdController.text,
                                    );
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: state.connectionSuccess
                                  ? (isDark
                                        ? Colors.white.withValues(alpha: 0.1)
                                        : Colors.black.withValues(alpha: 0.05))
                                  : (isDark ? Colors.white : Colors.black),
                              foregroundColor: state.connectionSuccess
                                  ? (isDark ? Colors.white54 : Colors.black54)
                                  : (isDark ? Colors.black : Colors.white),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: state.isVerifying
                                ? SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: isDark ? Colors.black : Colors.white,
                                    ),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (state.connectionSuccess) ...[
                                        const Icon(
                                          Icons.check_circle_outline_rounded,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 8),
                                      ],
                                      Text(
                                        state.connectionSuccess
                                            ? 'Verified & Linked'
                                            : 'Verify & Save',
                                        style: const TextStyle(
                                          fontFamily: 'Outfit',
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 1.0,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                        if (state.connectionSuccess) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 48,
                            child: OutlinedButton.icon(
                              onPressed:
                                  ref.watch(syncProgressProvider).isSyncing
                                      ? null
                                      : () {
                                          ref
                                              .read(notionSyncServiceProvider)
                                              .backfillAllToNotion();
                                        },
                              icon: const Icon(Icons.sync_rounded, size: 18),
                              label: const Text(
                                'Re-sync All to Notion',
                                style: TextStyle(
                                  fontFamily: 'Outfit',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor:
                                    isDark ? Colors.white70 : Colors.black87,
                                side: BorderSide(
                                  color:
                                      isDark ? Colors.white24 : Colors.black12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSyncProgress(WidgetRef ref, bool isDark) {
    final syncState = ref.watch(syncProgressProvider);

    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: syncState.isSyncing
          ? Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.black12,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        syncState.statusText,
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                      Text(
                        '${(syncState.progress * 100).toInt()}%',
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: syncState.progress,
                      minHeight: 6,
                      backgroundColor: isDark ? Colors.white12 : Colors.black12,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isDark ? Colors.white : Colors.black,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
