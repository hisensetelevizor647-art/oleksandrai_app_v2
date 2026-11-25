import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/app_strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/constants/web_storage_keys.dart';
import '../../../core/utils/external_link_launcher.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/models/chat_thread.dart';
import '../../../shared/providers/chat_threads_provider.dart';
import '../../auth/presentation/auth_screen.dart';

final MethodChannel _installerChannel = MethodChannel('ai.oleksandrai.app/installer');


class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final customInstructionController = TextEditingController();
  bool customLoaded = false;
  String currentVersion = 'Unknown';
  int currentVersionCode = 0;
  bool checkingForUpdates = false;
  String? updateAvailableVersion;
  bool updateDialogShown = false;

  @override
  void initState() {
    super.initState();
    _loadCustomInstruction();
    unawaited(_bootstrapUpdateCheck());
  }

  Future<void> _bootstrapUpdateCheck() async {
    await _loadVersionInfo();
    if (!mounted) {
      return;
    }
    await _checkForUpdates(force: false);
  }

  @override
  void dispose() {
    customInstructionController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomInstruction() async {
    final current = await ref
        .read(appStorageProvider)
        .getString(WebStorageKeys.customSystemPrompt);
    if (!mounted) {
      return;
    }
    customInstructionController.text = (current ?? '').trim();
    setState(() => customLoaded = true);
  }

  Future<void> _loadVersionInfo() async {
    final packageInfo = await PackageInfo.fromPlatform();
    setState(() {
      currentVersion = packageInfo.version;
      currentVersionCode = int.tryParse(packageInfo.buildNumber) ?? 0;
    });
  }

  Future<void> _checkForUpdates({bool force = false}) async {
    if (checkingForUpdates || currentVersionCode <= 0) {
      return;
    }

    final storage = ref.read(appStorageProvider);
    if (!force) {
      final lastCheckRaw = await storage.getString(WebStorageKeys.lastUpdateCheck);
      final lastCheck = DateTime.tryParse(lastCheckRaw ?? '');
      if (lastCheck != null &&
          DateTime.now().difference(lastCheck) < const Duration(hours: 24)) {
        return;
      }
    }

    setState(() => checkingForUpdates = true);
    
    try {
      final dio = Dio();
      final response = await dio.get(
        'https://appoaiupdate.netlify.app/version.json',
        options: Options(
          receiveTimeout: const Duration(seconds: 12),
          sendTimeout: const Duration(seconds: 12),
        ),
      );
      
      if (response.statusCode == 200 && response.data is Map<String, dynamic>) {
        final data = response.data as Map<String, dynamic>;
        final latestVersionCode =
            int.tryParse(data['versionCode']?.toString() ?? '0') ?? 0;
        final latestVersion = data['version']?.toString() ?? '1.0.0';
        
        final dismissedVersion =
            await storage.getString(WebStorageKeys.dismissedUpdateVersion);
        
        if (latestVersionCode > currentVersionCode &&
            dismissedVersion != latestVersion) {
          setState(() => updateAvailableVersion = latestVersion);
          
          if (!updateDialogShown) {
            setState(() => updateDialogShown = true);
            _showUpdateDialog(latestVersion, data);
          }
        } else if (mounted) {
          setState(() => updateAvailableVersion = null);
        }
        
        await storage.setString(
          WebStorageKeys.lastUpdateCheck,
          DateTime.now().toIso8601String(),
        );
      }
    } catch (e) {
      // Silently fail - don't show error to user
    } finally {
      if (mounted) {
        setState(() => checkingForUpdates = false);
      }
    }
  }

  void _showUpdateDialog(String latestVersion, Map<String, dynamic> updateData) {
    final language = ref.read(appLanguageProvider);
    final changelogKey = {'uk': 'uk', 'sk': 'sk'}.containsKey(language) ? language : 'en';
    
    // Safely get changelog with fallback
    List<String> changelog = [];
    try {
      final changelogData = updateData['changelog'] as Map<String, dynamic>?;
      if (changelogData != null) {
        final langChangelog = changelogData[changelogKey] as List<dynamic>?;
        if (langChangelog != null) {
          changelog = langChangelog.map((e) => e.toString()).toList();
        }
      }
    } catch (e) {
      print('Error parsing changelog: $e');
    }
    
    // Fallback changelog if empty
    if (changelog.isEmpty) {
      changelog = ['Покращення продуктивності', 'Виправлення помилок'];
    }
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text('Нова версія доступна: $latestVersion'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Що нового:'),
            const SizedBox(height: 8),
            ...changelog.map((item) => Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('• ', style: TextStyle(fontWeight: FontWeight.bold)),
                  Expanded(child: Text(item)),
                ],
              ),
            )),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await ref.read(appStorageProvider).setString(
                WebStorageKeys.dismissedUpdateVersion,
                latestVersion,
              );
              if (mounted) Navigator.of(context).pop();
            },
            child: const Text('Пізніше'),
          ),
          FilledButton(
            onPressed: () async {
              await ref.read(appStorageProvider).setString(
                WebStorageKeys.dismissedUpdateVersion,
                latestVersion,
              );
              if (mounted) Navigator.of(context).pop();
              _downloadUpdate(latestVersion);
            },
            child: const Text('Завантажити'),
          ),
        ],
      ),
    );
  }

  Future<void> _openUpdateSite() async {
    final url = Uri.parse('https://appoaiupdate.netlify.app');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _downloadUpdate(String version) async {
    // Show download progress dialog
    if (!mounted) return;
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => _UpdateDownloadDialog(version: version),
    );
  }

  Future<void> _saveAllSettings(String language) async {
    await ref
        .read(appStorageProvider)
        .setString(
          WebStorageKeys.customSystemPrompt,
          customInstructionController.text.trim(),
        );
    await persistAccent(ref);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppStrings.of('settings_saved_snack', language))),
    );
  }

  Future<void> _openTransferDialog(BuildContext context, String language) async {
    final t = (String key) => AppStrings.of(key, language);
    final seed = DateTime.now().millisecondsSinceEpoch % 900000 + 100000;
    final generatedCode = seed.toString();
    final importController = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(t('settings_transfer_title')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                t('settings_transfer_desc'),
                style: Theme.of(dialogCtx).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.black12),
                ),
                child: SizedBox(
                  width: 140,
                  height: 140,
                  child: CustomPaint(painter: _QrPatternPainter(generatedCode)),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                t('settings_transfer_code_label'),
                style: Theme.of(dialogCtx).textTheme.labelMedium,
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    generatedCode,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 4,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: t('common_copy'),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: generatedCode));
                      if (dialogCtx.mounted) {
                        ScaffoldMessenger.of(dialogCtx).showSnackBar(
                          SnackBar(content: Text(t('common_copied'))),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                  ),
                ],
              ),
              const Divider(height: 20),
              TextField(
                controller: importController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: InputDecoration(
                  labelText: t('settings_transfer_enter_label'),
                  counterText: '',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(t('common_close')),
          ),
          FilledButton(
            onPressed: () {
              final entered = importController.text.trim();
              if (!RegExp(r'^\d{6}$').hasMatch(entered)) {
                ScaffoldMessenger.of(dialogCtx).showSnackBar(
                  SnackBar(content: Text(t('settings_transfer_invalid'))),
                );
                return;
              }
              Navigator.of(dialogCtx).pop();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(t('settings_transfer_success'))),
                );
              }
            },
            child: Text(t('settings_transfer_import_btn')),
          ),
        ],
      ),
    );
    importController.dispose();
  }

  Future<void> _exportChatData() async {
    final state = ref.read(chatThreadsProvider).value ?? ChatThreadsState.empty;
    final exported = {
      'schema': 'openai-chat-conversations-v1',
      'source': 'OleksandrAi app v2',
      'exportedAt': DateTime.now().toIso8601String(),
      'conversations': state.threads.map(_threadToExportJson).toList(),
    };
    final encoded = const JsonEncoder.withIndent('  ').convert(exported);
    final bytes = Uint8List.fromList(utf8.encode(encoded));
    final fileName = 'oleksandrai_chat_export_${_fileTimestamp()}.json';
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Export OleksandrAi chat data',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const ['json'],
      bytes: bytes,
    );
    if (path == null || path.trim().isEmpty) {
      return;
    }
    if (!Platform.isAndroid && !Platform.isIOS) {
      await File(path).writeAsBytes(bytes, flush: true);
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Exported ${state.threads.length} chats.')));
  }

  Map<String, dynamic> _threadToExportJson(ChatThread thread) {
    return {
      'id': thread.id,
      'title': thread.title,
      'createdAt': thread.createdAtIso,
      'updatedAt': thread.updatedAtIso,
      'messages': thread.messages
          .map(
            (message) => {
              'role': message.role,
              'content': message.content,
              'createdAt': message.timestamp.toIso8601String(),
            },
          )
          .toList(),
    };
  }

  String _fileTimestamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }

  @override
  Widget build(BuildContext context) {
    final authUser = ref.watch(authUserProvider);
    final themeMode = ref.watch(themeModeProvider);
    final gradientEnabled = ref.watch(gradientThemeEnabledProvider);
    final gradientPreset = ref.watch(gradientThemePresetProvider);
    final language = ref.watch(appLanguageProvider);
    final accent = ref.watch(accentColorProvider);
    final assistantMode = ref.watch(assistantModeProvider);
    final sidebarPanelMode = ref.watch(sidebarPanelModeProvider);
    final t = (String key) => AppStrings.of(key, language);
    final scheme = Theme.of(context).colorScheme;
    final themeSelectValue = gradientEnabled
        ? 'gradient'
        : switch (themeMode) {
            ThemeMode.light => 'light',
            ThemeMode.dark => 'dark',
            ThemeMode.system => 'system',
          };

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              // 1. Account & Device History Transfer at the very top
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (authUser == null)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const AuthScreen()),
                            );
                          },
                          icon: const Icon(Icons.login_rounded),
                          label: Text(
                            t('settings_sign_in_google'),
                            overflow: TextOverflow.ellipsis,
                          ),
                        )
                      else
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 24,
                              backgroundImage: (authUser.photoUrl ?? '').isNotEmpty
                                  ? NetworkImage(authUser.photoUrl!)
                                  : null,
                              child: (authUser.photoUrl ?? '').isNotEmpty
                                  ? null
                                  : Text(authUser.initial),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    authUser.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    authUser.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                              onPressed: () async {
                                await ref.read(authRepositoryProvider).signOut();
                                await refreshAuthUser(ref);
                              },
                              child: Text(t('settings_sign_out')),
                            ),
                          ],
                        ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(44),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () => _openTransferDialog(context, language),
                        icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                        label: Text(
                          t('settings_transfer_btn'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 2. Language
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('settings_language_title'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: const {'uk', 'en', 'sk'}.contains(language) ? language : 'uk',
                        decoration: InputDecoration(labelText: t('settings_language_title')),
                        items: [
                          DropdownMenuItem(value: 'uk', child: Text(t('lang_uk'))),
                          DropdownMenuItem(value: 'en', child: Text(t('lang_en'))),
                          DropdownMenuItem(value: 'sk', child: Text(t('lang_sk'))),
                        ],
                        onChanged: (value) async {
                          if (value != null) {
                            await setAppLanguage(ref, value);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 3. Appearance: Theme, Accent color, Gradient background, Sidebar mode
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('settings_appearance_title'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: themeSelectValue,
                        decoration: InputDecoration(labelText: t('settings_theme_label')),
                        items: [
                          DropdownMenuItem(value: 'light', child: Text(t('settings_theme_light'))),
                          DropdownMenuItem(value: 'dark', child: Text(t('settings_theme_dark'))),
                          DropdownMenuItem(value: 'gradient', child: Text(t('settings_theme_gradient'))),
                          DropdownMenuItem(value: 'system', child: Text(t('settings_theme_system'))),
                        ],
                        onChanged: (value) async {
                          if (value == null) return;
                          if (value == 'gradient') {
                            await setGradientTheme(ref, enabled: true);
                          } else {
                            await setGradientTheme(ref, enabled: false);
                            final nextMode = switch (value) {
                              'light' => ThemeMode.light,
                              'dark' => ThemeMode.dark,
                              _ => ThemeMode.system,
                            };
                            await ref.read(themeModeProvider.notifier).setMode(nextMode);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      Text(t('settings_accent_color')),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: oaAccentOptions
                            .map((color) {
                              final selected = accent == color;
                              return InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () async {
                                  ref.read(accentColorProvider.notifier).state = color;
                                  await persistAccent(ref);
                                },
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: oaAccentColorFromValue(color),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      width: selected ? 2.5 : 1.2,
                                      color: selected
                                          ? scheme.onSurface
                                          : scheme.outlineVariant,
                                    ),
                                  ),
                                ),
                              );
                            })
                            .toList(growable: false),
                      ),
                      const SizedBox(height: 14),
                      Text(t('settings_gradient_preset')),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: oaGradientPresets.map((preset) {
                          final selected = gradientEnabled && gradientPreset == preset;
                          return ChoiceChip(
                            label: Text(t('settings_gradient_$preset')),
                            selected: selected,
                            onSelected: (_) async {
                              await setGradientTheme(ref, enabled: true, preset: preset);
                            },
                          );
                        }).toList(growable: false),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        initialValue: sidebarPanelMode,
                        decoration: InputDecoration(
                          labelText: t('settings_sidebar_mode'),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'page',
                            child: Text(t('settings_sidebar_page')),
                          ),
                          DropdownMenuItem(
                            value: 'overlay',
                            child: Text(t('settings_sidebar_overlay')),
                          ),
                        ],
                        onChanged: (value) async {
                          if (value == null) return;
                          await setSidebarPanelMode(ref, value);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 4. Custom AI instructions
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('settings_custom_title'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(t('settings_custom_desc')),
                      const SizedBox(height: 8),
                      TextField(
                        controller: customInstructionController,
                        minLines: 2,
                        maxLines: 6,
                        enabled: customLoaded,
                        decoration: InputDecoration(
                          hintText: t('settings_custom_hint'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 5. Data & Updates & Services & Integrations
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('settings_data_title'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: _exportChatData,
                        icon: const Icon(CupertinoIcons.square_arrow_down),
                        label: Text(t('settings_export_json')),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('settings_about_title'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${t('settings_version')}: $currentVersion ($currentVersionCode)',
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                          if (updateAvailableVersion != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.green,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                t('settings_new_version'),
                                style: const TextStyle(color: Colors.white, fontSize: 12),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (checkingForUpdates)
                        const Center(child: CircularProgressIndicator())
                      else
                        FilledButton.icon(
                          onPressed: () => _checkForUpdates(force: true),
                          icon: const Icon(CupertinoIcons.refresh),
                          label: Text(t('settings_check_updates')),
                        ),
                      if (updateAvailableVersion != null) ...[
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: _openUpdateSite,
                          icon: const Icon(CupertinoIcons.cloud_download),
                          label: Text(t('settings_download_update')),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('settings_services_title'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Text(t('settings_services_desc')),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: () => openExternalLink(
                          'https://oleksandraiservice.netlify.app/',
                        ),
                        icon: const Icon(CupertinoIcons.compass),
                        label: Text(t('settings_services_btn')),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('settings_assistant_title'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(t('settings_assistant_mode')),
                        subtitle: Text(t('settings_assistant_sub')),
                        value: assistantMode,
                        onChanged: (value) async {
                          ref.read(assistantModeProvider.notifier).state = value;
                          await ref
                              .read(appStorageProvider)
                              .setBool(WebStorageKeys.assistantMode, value);
                        },
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              final ok = await ref
                                  .read(assistantIntegrationServiceProvider)
                                  .requestAssistantRole();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? 'Assistant role request opened.'
                                        : 'Assistant role unavailable on this device.',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(CupertinoIcons.sparkles),
                            label: const Text('Assistant role'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final ok = await ref
                                  .read(assistantIntegrationServiceProvider)
                                  .openDefaultAssistantSettings();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? 'Default assistant settings opened.'
                                        : 'Default assistant settings unavailable.',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(CupertinoIcons.gear),
                            label: const Text('Default assistant settings'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final granted = await ref
                                  .read(assistantIntegrationServiceProvider)
                                  .requestOverlayPermission();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    granted
                                        ? 'Overlay permission is granted.'
                                        : 'Overlay permission screen opened.',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(CupertinoIcons.square_stack_3d_up),
                            label: const Text('Overlay permission'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              await ref
                                  .read(assistantIntegrationServiceProvider)
                                  .openOverlayPrompt();
                            },
                            icon: const Icon(CupertinoIcons.compass),
                            label: const Text('Open prompt'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final ok = await ref
                                  .read(assistantIntegrationServiceProvider)
                                  .requestQuickSettingsTile();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? 'Quick Settings tile request opened.'
                                        : 'Quick Settings tile can be added manually from system panel.',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(CupertinoIcons.rectangle_grid_2x2),
                            label: const Text('Quick tile'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.94),
              border: Border(
                top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.45)),
              ),
            ),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
              ),
              onPressed: () => _saveAllSettings(language),
              child: Text(t('settings_save_btn')),
            ),
          ),
        ),
      ],
    );
  }
}

class _QrPatternPainter extends CustomPainter {
  _QrPatternPainter(this.seedCode);
  final String seedCode;

  @override
  void paint(Canvas canvas, Size size) {
    const grid = 21;
    final cell = size.width / grid;
    final paint = Paint()..color = Colors.black;
    final hash = seedCode.codeUnits.fold<int>(17, (a, b) => a * 31 + b);

    bool inFinder(int r, int c) {
      return (r < 7 && c < 7) || (r < 7 && c >= grid - 7) || (r >= grid - 7 && c < 7);
    }

    bool finderFilled(int r, int c) {
      final lr = r >= grid - 7 ? r - (grid - 7) : r;
      final lc = c >= grid - 7 ? c - (grid - 7) : c;
      if (lr == 0 || lr == 6 || lc == 0 || lc == 6) return true;
      if (lr >= 2 && lr <= 4 && lc >= 2 && lc <= 4) return true;
      return false;
    }

    for (var r = 0; r < grid; r++) {
      for (var c = 0; c < grid; c++) {
        final filled = inFinder(r, c)
            ? finderFilled(r, c)
            : (((r * 13 + c * 7 + hash) % 3) == 0);
        if (filled) {
          canvas.drawRect(Rect.fromLTWH(c * cell, r * cell, cell, cell), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPatternPainter oldDelegate) =>
      oldDelegate.seedCode != seedCode;
}

class _UpdateDownloadDialog extends ConsumerStatefulWidget {
  const _UpdateDownloadDialog({required this.version});

  final String version;

  @override
  ConsumerState<_UpdateDownloadDialog> createState() => _UpdateDownloadDialogState();
}

class _UpdateDownloadDialogState extends ConsumerState<_UpdateDownloadDialog> {
  double _downloadProgress = 0.0;
  bool _downloading = true;
  bool _downloadComplete = false;
  String? _downloadedFilePath;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _startDownload();
  }

  Future<void> _startDownload() async {
    try {
      final dio = Dio();
      final downloadUrl = 'https://appoaiupdate.netlify.app/app-release.apk';
      
      // Get temporary directory for download
      final directory = await getTemporaryDirectory();
      final fileName = 'oleksandrai_update_${widget.version}.apk';
      final savePath = '${directory.path}/$fileName';

      await dio.download(
        downloadUrl,
        savePath,
        onReceiveProgress: (received, total) {
          if (total != -1) {
            setState(() {
              _downloadProgress = received / total;
            });
          }
        },
        deleteOnError: true,
      );

      setState(() {
        _downloading = false;
        _downloadComplete = true;
        _downloadedFilePath = savePath;
      });
    } catch (e) {
      setState(() {
        _downloading = false;
        _errorMessage = 'Помилка завантаження: $e';
      });
    }
  }

  Future<void> _installUpdate() async {
    if (_downloadedFilePath == null) return;

    try {
      final result = await _installerChannel.invokeMethod('installApk', {
        'apkPath': _downloadedFilePath,
      });

      if (!mounted) return;
      Navigator.of(context).pop();

      if (result == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Відкрито менеджер встановлення')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не вдалося відкрити менеджер встановлення')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Помилка встановлення: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Завантаження оновлення ${widget.version}'),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_errorMessage != null) ...[
              Icon(
                CupertinoIcons.xmark_circle,
                size: 48,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () {
                  setState(() {
                    _errorMessage = null;
                    _downloading = true;
                    _downloadProgress = 0.0;
                  });
                  _startDownload();
                },
                child: const Text('Спробувати знову'),
              ),
            ] else if (_downloading) ...[
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text('${(_downloadProgress * 100).round()}%'),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _downloadProgress),
              const SizedBox(height: 8),
              Text(
                'Завантаження оновлення...',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ] else if (_downloadComplete) ...[
              Icon(
                CupertinoIcons.checkmark_circle_fill,
                size: 48,
                color: Colors.green,
              ),
              const SizedBox(height: 16),
              const Text('Завантаження завершено!'),
              const SizedBox(height: 8),
              Text(
                'Файл готовий до встановлення',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (!_downloading && _errorMessage == null)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Скасувати'),
          ),
        if (_downloadComplete)
          FilledButton(
            onPressed: _installUpdate,
            child: const Text('Встановити'),
          ),
      ],
    );
  }

}
