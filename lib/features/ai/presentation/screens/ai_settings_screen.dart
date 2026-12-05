import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:equity_tracker/core/widgets/app_switch.dart';
import 'package:equity_tracker/core/widgets/immersive_scaffold.dart';
import 'package:equity_tracker/core/widgets/premium_config_header.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_handle.dart';
import 'package:equity_tracker/features/ai/presentation/controllers/ai_config_controller.dart';
import 'package:equity_tracker/features/settings/widgets/common/settings_section.dart';
import 'package:equity_tracker/features/settings/widgets/common/settings_text_field_tile.dart';
import 'package:equity_tracker/features/settings/widgets/common/settings_tile.dart';

class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  late final TextEditingController _modelNameController;
  late final TextEditingController _baseUrlController;
  late final TextEditingController _projectIdController;
  late final TextEditingController _regionController;
  late final TextEditingController _accessTokenController;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _googleMapApiController;

  AIProviderType? _lastProviderType;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _modelNameController = TextEditingController();
    _baseUrlController = TextEditingController();
    _projectIdController = TextEditingController();
    _regionController = TextEditingController();
    _accessTokenController = TextEditingController();
    _apiKeyController = TextEditingController();
    _googleMapApiController = TextEditingController();
  }

  @override
  void dispose() {
    _modelNameController.dispose();
    _baseUrlController.dispose();
    _projectIdController.dispose();
    _regionController.dispose();
    _accessTokenController.dispose();
    _apiKeyController.dispose();
    _googleMapApiController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _syncControllers(AIConfigState state) {
    if (_lastProviderType == state.providerType) return;
    _lastProviderType = state.providerType;

    final config = state.activeConfig;

    if (_modelNameController.text != config.modelName) {
      _modelNameController.text = config.modelName;
    }

    if (_googleMapApiController.text != state.googleMapApiKey) {
      _googleMapApiController.text = state.googleMapApiKey;
    }

    if (config is GoogleAiStudioConfig) {
      if (_apiKeyController.text != config.apiKey) {
        _apiKeyController.text = config.apiKey;
      }
    } else if (config is GeminiFlowConfig) {
      if (_baseUrlController.text != config.baseUrl) {
        _baseUrlController.text = config.baseUrl;
      }
    } else if (config is OllamaConfig) {
      if (_baseUrlController.text != config.baseUrl) {
        _baseUrlController.text = config.baseUrl;
      }
    } else if (config is VertexAIConfig) {
      if (_projectIdController.text != config.projectId) {
        _projectIdController.text = config.projectId;
      }
      if (_regionController.text != config.region) {
        _regionController.text = config.region;
      }
      if (_accessTokenController.text != config.accessToken) {
        _accessTokenController.text = config.accessToken;
      }
    }
  }

  void _onFieldChanged() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      final state = ref.read(aiConfigControllerProvider);
      final config = state.activeConfig;

      ProviderConfig newConfig = config;
      if (config is GoogleAiStudioConfig) {
        newConfig = config.copyWith(
          modelName: _modelNameController.text,
          apiKey: _apiKeyController.text,
        );
      } else if (config is GeminiFlowConfig) {
        newConfig = config.copyWith(
          modelName: _modelNameController.text,
          baseUrl: _baseUrlController.text,
        );
      } else if (config is OllamaConfig) {
        newConfig = config.copyWith(
          modelName: _modelNameController.text,
          baseUrl: _baseUrlController.text,
        );
      } else if (config is VertexAIConfig) {
        newConfig = config.copyWith(
          modelName: _modelNameController.text,
          projectId: _projectIdController.text,
          region: _regionController.text,
          accessToken: _accessTokenController.text,
        );
      }

      ref.read(aiConfigControllerProvider.notifier).saveConfig(
            activeProviderConfig: newConfig,
            googleMapApiKey: _googleMapApiController.text,
          );
    });
  }

  IconData _getProviderIcon(AIProviderType type) {
    switch (type) {
      case AIProviderType.googleaistudio:
        return Icons.psychology_rounded;
      case AIProviderType.geminiflow:
        return Icons.auto_awesome;
      case AIProviderType.ollama:
        return Icons.memory_rounded;
      case AIProviderType.vertexai:
        return Icons.cloud_done_rounded;
    }
  }

  String _getProviderDisplayName(AIProviderType type) {
    switch (type) {
      case AIProviderType.googleaistudio:
        return 'GOOGLE AI STUDIO';
      case AIProviderType.geminiflow:
        return 'GEMINIFLOW';
      case AIProviderType.ollama:
        return 'OLLAMA';
      case AIProviderType.vertexai:
        return 'VERTEXAI';
    }
  }

  void _showProviderSelectorBottomSheet(AIConfigState state, bool isDark) {
    final titleColor = isDark
        ? Colors.white.withValues(alpha: 0.54)
        : Colors.black.withValues(alpha: 0.54);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LensWiseSheetHandle(isDark: isDark),
                  Row(
                    children: [
                      const SizedBox(width: 48),
                      Expanded(
                        child: Text(
                          'AI ENGINE',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2.0,
                            color: titleColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ...AIProviderType.values.map((type) {
                    final isSelected = state.providerType == type;
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      tileColor: isSelected
                          ? Theme.of(context).primaryColor.withValues(alpha: 0.1)
                          : null,
                      leading: Icon(
                        _getProviderIcon(type),
                        color: isSelected
                            ? Theme.of(context).primaryColor
                            : (isDark ? Colors.white54 : Colors.black54),
                      ),
                      title: Text(
                        _getProviderDisplayName(type),
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w500,
                          color: isSelected
                              ? Theme.of(context).primaryColor
                              : (isDark ? Colors.white : Colors.black),
                        ),
                      ),
                      trailing: isSelected
                          ? Icon(
                              Icons.check_circle_rounded,
                              color: Theme.of(context).primaryColor,
                            )
                          : null,
                      onTap: () {
                        _lastProviderType = null;
                        ref
                            .read(aiConfigControllerProvider.notifier)
                            .saveConfig(providerType: type);
                        Navigator.pop(context);
                      },
                    );
                  }),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showThinkingLevelBottomSheet(AIConfigState state, bool isDark) {
    final titleColor = isDark
        ? Colors.white.withValues(alpha: 0.54)
        : Colors.black.withValues(alpha: 0.54);

    final studioConfig = state.activeConfig as GoogleAiStudioConfig;
    final currentLevel = studioConfig.thinkingLevel;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LensWiseSheetHandle(isDark: isDark),
                  Row(
                    children: [
                      const SizedBox(width: 48),
                      Expanded(
                        child: Text(
                          'THINKING LEVEL',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2.0,
                            color: titleColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ...GeminiThinkingLevel.values.map((level) {
                    final isSelected = currentLevel == level;
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      tileColor: isSelected
                          ? Theme.of(context).primaryColor.withValues(alpha: 0.1)
                          : null,
                      leading: Icon(
                        Icons.tune_rounded,
                        color: isSelected
                            ? Theme.of(context).primaryColor
                            : (isDark ? Colors.white54 : Colors.black54),
                      ),
                      title: Text(
                        level.label,
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 16,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w600,
                          color: isSelected
                              ? Theme.of(context).primaryColor
                              : (isDark ? Colors.white : Colors.black),
                        ),
                      ),
                      subtitle: Text(
                        level.description,
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 13,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                      trailing: isSelected
                          ? Icon(
                              Icons.check_circle_rounded,
                              color: Theme.of(context).primaryColor,
                            )
                          : null,
                      onTap: () {
                        final updated =
                            studioConfig.copyWith(thinkingLevel: level);
                        ref
                            .read(aiConfigControllerProvider.notifier)
                            .saveConfig(activeProviderConfig: updated);
                        Navigator.pop(context);
                      },
                    );
                  }),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildEngineChildren(
    AIConfigState state,
    ThemeData theme,
    bool isDark,
  ) {
    final isEnabled = state.isAIAgentEnabled;
    final primaryColor = theme.colorScheme.primary;
    final children = <Widget>[
      SettingsTile(
        icon: Icons.smart_toy_rounded,
        iconColor: primaryColor,
        title: 'AI Agent',
        subtitle: 'Smart categorization & insights',
        trailing: AppSwitch(
          value: isEnabled,
          onChanged: (val) {
            ref
                .read(aiConfigControllerProvider.notifier)
                .saveConfig(isAIAgentEnabled: val);
          },
        ),
      ),
      Opacity(
        opacity: isEnabled ? 1.0 : 0.4,
        child: SettingsTile(
          icon: _getProviderIcon(state.providerType),
          iconColor: primaryColor,
          title: 'Provider',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _getProviderDisplayName(state.providerType),
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontWeight: FontWeight.w600,
                  color: primaryColor,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: Colors.grey,
                size: 20,
              ),
            ],
          ),
          onTap: isEnabled
              ? () => _showProviderSelectorBottomSheet(state, isDark)
              : null,
        ),
      ),
      SettingsTextFieldTile(
        icon: Icons.memory_rounded,
        iconColor: primaryColor,
        hint: 'Model Name',
        controller: _modelNameController,
        onChanged: (_) => _onFieldChanged(),
        isEnabled: isEnabled,
      ),
    ];

    final activeConfig = state.activeConfig;
    if (activeConfig is GoogleAiStudioConfig) {
      children.addAll([
        SettingsTextFieldTile(
          icon: Icons.key_rounded,
          iconColor: primaryColor,
          hint: 'API Key',
          controller: _apiKeyController,
          onChanged: (_) => _onFieldChanged(),
          obscureText: true,
          isEnabled: isEnabled,
        ),
        Opacity(
          opacity: isEnabled ? 1.0 : 0.4,
          child: SettingsTile(
            icon: Icons.tune_rounded,
            iconColor: primaryColor,
            title: 'Thinking Level',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  activeConfig.thinkingLevel.label,
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontWeight: FontWeight.w600,
                    color: primaryColor,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: Colors.grey,
                  size: 20,
                ),
              ],
            ),
            onTap: isEnabled
                ? () => _showThinkingLevelBottomSheet(state, isDark)
                : null,
          ),
        ),
      ]);
    } else if (activeConfig is VertexAIConfig) {
      children.addAll([
        SettingsTextFieldTile(
          icon: Icons.business_rounded,
          iconColor: primaryColor,
          hint: 'Project ID',
          controller: _projectIdController,
          onChanged: (_) => _onFieldChanged(),
          isEnabled: isEnabled,
        ),
        SettingsTextFieldTile(
          icon: Icons.public_rounded,
          iconColor: primaryColor,
          hint: 'Region',
          controller: _regionController,
          onChanged: (_) => _onFieldChanged(),
          isEnabled: isEnabled,
        ),
        SettingsTextFieldTile(
          icon: Icons.key_rounded,
          iconColor: primaryColor,
          hint: 'Access Token',
          controller: _accessTokenController,
          onChanged: (_) => _onFieldChanged(),
          obscureText: true,
          isEnabled: isEnabled,
        ),
      ]);
    } else {
      children.add(
        SettingsTextFieldTile(
          icon: Icons.dns_rounded,
          iconColor: primaryColor,
          hint: 'Base URL',
          controller: _baseUrlController,
          onChanged: (_) => _onFieldChanged(),
          isEnabled: isEnabled,
        ),
      );
    }

    return children;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiConfigControllerProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = theme.colorScheme.primary;
    final isAgentEnabled = state.isAIAgentEnabled;

    _syncControllers(state);

    return ImmersiveScaffold(
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const PremiumConfigHeader(
            title: 'AI Engine\nConfiguration',
            subtitle: 'SMART CATEGORIZATION & INSIGHTS',
          ),
          SettingsSection(
            title: 'GOOGLE MAPS',
            children: [
              Opacity(
                opacity: isAgentEnabled ? 1.0 : 0.4,
                child: SettingsTile(
                  icon: Icons.place_rounded,
                  iconColor: primaryColor,
                  title: 'Google Map Place API',
                  subtitle: 'Enrich merchant names & locations',
                  trailing: AppSwitch(
                    value: state.isGoogleMapEnabled,
                    onChanged: isAgentEnabled
                        ? (val) {
                            ref
                                .read(aiConfigControllerProvider.notifier)
                                .saveConfig(isGoogleMapEnabled: val);
                          }
                        : null,
                  ),
                ),
              ),
              if (state.isGoogleMapEnabled && isAgentEnabled)
                SettingsTextFieldTile(
                  icon: Icons.map_rounded,
                  iconColor: primaryColor,
                  hint: 'Google Map API Key',
                  controller: _googleMapApiController,
                  onChanged: (_) => _onFieldChanged(),
                  obscureText: true,
                ),
            ],
          ),
          SettingsSection(
            title: 'AI ENGINE',
            children: _buildEngineChildren(state, theme, isDark),
          ),
        ],
      ),
    );
  }
}
