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
      changelog = ['ÐŸÐ¾ÐºÑ€Ð°Ñ‰ÐµÐ½Ð½Ñ Ð¿Ñ€Ð¾Ð´ÑƒÐºÑ‚Ð¸Ð²Ð½Ð¾ÑÑ‚Ñ–', 'Ð’Ð¸Ð¿Ñ€Ð°Ð²Ð»ÐµÐ½Ð½Ñ Ð¿Ð¾Ð¼Ð¸Ð»Ð¾Ðº'];
    }
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text('ÐÐ¾Ð²Ð° Ð²ÐµÑ€ÑÑ–Ñ Ð´Ð¾ÑÑ‚ÑƒÐ¿Ð½Ð°: $latestVersion'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Ð©Ð¾ Ð½Ð¾Ð²Ð¾Ð³Ð¾:'),
            const SizedBox(height: 8),
            ...changelog.map((item) => Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('â€¢ ', style: TextStyle(fontWeight: FontWeight.bold)),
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
            child: const Text('ÐŸÑ–Ð·Ð½Ñ–ÑˆÐµ'),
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
            child: const Text('Ð—Ð°Ð²Ð°Ð½Ñ‚Ð°Ð¶Ð¸Ñ‚Ð¸'),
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

  Future<void> _saveCustomInstruction() async {
    await ref
        .read(appStorageProvider)
        .setString(
          WebStorageKeys.customSystemPrompt,
          customInstructionController.text.trim(),
        );
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Custom instruction saved')));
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
    final language = ref.watch(appLanguageProvider);
    final accent = ref.watch(accentColorProvider);
    final assistantMode = ref.watch(assistantModeProvider);
    final sidebarPanelMode = ref.watch(sidebarPanelModeProvider);
    final languageLabel = switch (language) {
      'uk' => 'Ð£ÐºÑ€Ð°Ñ—Ð½ÑÑŒÐºÐ°',
      'sk' => 'Slovencina',
      _ => 'English',
    };

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Profile & Auth'),
                const SizedBox(height: 8),
                Text(
                  authUser == null
                      ? 'Guest mode (usage limits apply)'
                      : 'Signed in as ${authUser.email}',
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilledButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const AuthScreen()),
                        );
                      },
                      child: Text(authUser == null ? 'Sign in' : 'Manage'),
                    ),
                    const SizedBox(width: 10),
                    if (authUser != null)
                      OutlinedButton(
                        onPressed: () async {
                          await ref.read(authRepositoryProvider).signOut();
                          await refreshAuthUser(ref);
                        },
                        child: const Text('Sign out'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Ð”Ð°Ð½Ñ–'),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _exportChatData,
                  icon: const Icon(CupertinoIcons.square_arrow_down),
                  label: const Text('Ð•ÐºÑÐ¿Ð¾Ñ€Ñ‚ Ð´Ð°Ð½Ð¸Ñ… (Ð¡ÑƒÐ¼Ñ–ÑÐ½Ð¸Ð¹ JSON)'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ÐŸÑ€Ð¾ Ð¿Ñ€Ð¾Ð³Ñ€Ð°Ð¼Ñƒ'),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Ð’ÐµÑ€ÑÑ–Ñ: $currentVersion ($currentVersionCode)',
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
                        child: const Text(
                          'ÐÐ¾Ð²Ð° Ð²ÐµÑ€ÑÑ–Ñ!',
                          style: TextStyle(color: Colors.white, fontSize: 12),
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
                    label: const Text('ÐŸÐµÑ€ÐµÐ²Ñ–Ñ€Ð¸Ñ‚Ð¸ Ð¾Ð½Ð¾Ð²Ð»ÐµÐ½Ð½Ñ'),
                  ),
                if (updateAvailableVersion != null) ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _openUpdateSite,
                    icon: const Icon(CupertinoIcons.cloud_download),
                    label: const Text('Ð—Ð°Ð²Ð°Ð½Ñ‚Ð°Ð¶Ð¸Ñ‚Ð¸ Ð¾Ð½Ð¾Ð²Ð»ÐµÐ½Ð½Ñ'),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Oleksandr services'),
                const SizedBox(height: 8),
                const Text('Open our other services in the in-app browser.'),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => openExternalLink(
                    'https://oleksandraiservice.netlify.app/',
                  ),
                  icon: const Icon(CupertinoIcons.compass),
                  label: const Text('Try our other services'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Assistant integrations'),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Assistant mode'),
                  subtitle: const Text(
                    'Use OleksandrAi assistant controls across the app.',
                  ),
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
                        if (!context.mounted) {
                          return;
                        }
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
                        if (!context.mounted) {
                          return;
                        }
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
                        if (!context.mounted) {
                          return;
                        }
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
                        if (!context.mounted) {
                          return;
                        }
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
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Ð—Ð¾Ð²Ð½Ñ–ÑˆÐ½Ñ–Ð¹ Ð²Ð¸Ð³Ð»ÑÐ´'),
                const SizedBox(height: 10),
                DropdownButtonFormField<ThemeMode>(
                  initialValue: themeMode,
                  decoration: const InputDecoration(labelText: 'Ð¢ÐµÐ¼Ð°'),
                  items: const [
                    DropdownMenuItem(
                      value: ThemeMode.system,
                      child: Text('Ð¡Ð¸ÑÑ‚ÐµÐ¼Ð½Ð°'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.light,
                      child: Text('Ð¡Ð²Ñ–Ñ‚Ð»Ð°'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.dark,
                      child: Text('Ð¢ÐµÐ¼Ð½Ð°'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      ref.read(themeModeProvider.notifier).setMode(value);
                    }
                  },
                ),
                const SizedBox(height: 10),
                const Text('ÐÐºÑ†ÐµÐ½Ñ‚Ð½Ð¸Ð¹ ÐºÐ¾Ð»Ñ–Ñ€'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: oaAccentOptions
                      .map((color) {
                        final selected = accent == color;
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () async {
                            ref.read(accentColorProvider.notifier).state =
                                color;
                            await persistAccent(ref);
                          },
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: oaAccentColorFromValue(color),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                width: selected ? 2.5 : 1.2,
                                color: selected
                                    ? Theme.of(context).colorScheme.onSurface
                                    : Theme.of(
                                        context,
                                      ).colorScheme.outlineVariant,
                              ),
                            ),
                          ),
                        );
                      })
                      .toList(growable: false),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: sidebarPanelMode,
                  decoration: const InputDecoration(
                    labelText: 'Ð ÐµÐ¶Ð¸Ð¼ Ð±Ñ–Ñ‡Ð½Ð¾Ñ— Ð¿Ð°Ð½ÐµÐ»Ñ–',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'page',
                      child: Text('ÐžÐºÑ€ÐµÐ¼Ð° ÑÑ‚Ð¾Ñ€Ñ–Ð½ÐºÐ°'),
                    ),
                    DropdownMenuItem(
                      value: 'overlay',
                      child: Text('ÐÐ°ÐºÐ»Ð°Ð´Ð°Ð½Ð½Ñ (Ñ‚Ñ€Ð¾Ñ…Ð¸ Ð²Ð¸Ð´Ð½Ð¾ Ñ‡Ð°Ñ‚)'),
                    ),
                  ],
                  onChanged: (value) async {
                    if (value == null) {
                      return;
                    }
                    await setSidebarPanelMode(ref, value);
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Language'),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(CupertinoIcons.device_phone_portrait),
                  title: Text(languageLabel),
                  subtitle: const Text('Selected from the device language.'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Custom instructions'),
                const SizedBox(height: 8),
                const Text(
                  'These instructions are appended after OleksandrCorp company rules.',
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: customInstructionController,
                  minLines: 2,
                  maxLines: 6,
                  enabled: customLoaded,
                  decoration: const InputDecoration(
                    hintText:
                        'Example: Always reply concise, with code-first solutions.',
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: customLoaded ? _saveCustomInstruction : null,
                    icon: const Icon(CupertinoIcons.square_arrow_down),
                    label: const Text('Save instruction'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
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
      
      // Get external cache directory for download
      final directory = await getExternalCacheDirectory();
      if (directory == null) {
        throw Exception('External cache directory not available');
      }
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
        _errorMessage = 'ÐŸÐ¾Ð¼Ð¸Ð»ÐºÐ° Ð·Ð°Ð²Ð°Ð½Ñ‚Ð°Ð¶ÐµÐ½Ð½Ñ: $e';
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
          const SnackBar(content: Text('Ð’Ñ–Ð´ÐºÑ€Ð¸Ñ‚Ð¾ Ð¼ÐµÐ½ÐµÐ´Ð¶ÐµÑ€ Ð²ÑÑ‚Ð°Ð½Ð¾Ð²Ð»ÐµÐ½Ð½Ñ')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ÐÐµ Ð²Ð´Ð°Ð»Ð¾ÑÑ Ð²Ñ–Ð´ÐºÑ€Ð¸Ñ‚Ð¸ Ð¼ÐµÐ½ÐµÐ´Ð¶ÐµÑ€ Ð²ÑÑ‚Ð°Ð½Ð¾Ð²Ð»ÐµÐ½Ð½Ñ')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ÐŸÐ¾Ð¼Ð¸Ð»ÐºÐ° Ð²ÑÑ‚Ð°Ð½Ð¾Ð²Ð»ÐµÐ½Ð½Ñ: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Ð—Ð°Ð²Ð°Ð½Ñ‚Ð°Ð¶ÐµÐ½Ð½Ñ Ð¾Ð½Ð¾Ð²Ð»ÐµÐ½Ð½Ñ ${widget.version}'),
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
                child: const Text('Ð¡Ð¿Ñ€Ð¾Ð±ÑƒÐ²Ð°Ñ‚Ð¸ Ð·Ð½Ð¾Ð²Ñƒ'),
              ),
            ] else if (_downloading) ...[
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text('${(_downloadProgress * 100).round()}%'),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _downloadProgress),
              const SizedBox(height: 8),
              Text(
                'Ð—Ð°Ð²Ð°Ð½Ñ‚Ð°Ð¶ÐµÐ½Ð½Ñ Ð¾Ð½Ð¾Ð²Ð»ÐµÐ½Ð½Ñ...',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ] else if (_downloadComplete) ...[
              Icon(
                CupertinoIcons.checkmark_circle_fill,
                size: 48,
                color: Colors.green,
              ),
              const SizedBox(height: 16),
              const Text('Ð—Ð°Ð²Ð°Ð½Ñ‚Ð°Ð¶ÐµÐ½Ð½Ñ Ð·Ð°Ð²ÐµÑ€ÑˆÐµÐ½Ð¾!'),
              const SizedBox(height: 8),
              Text(
                'Ð¤Ð°Ð¹Ð» Ð³Ð¾Ñ‚Ð¾Ð²Ð¸Ð¹ Ð´Ð¾ Ð²ÑÑ‚Ð°Ð½Ð¾Ð²Ð»ÐµÐ½Ð½Ñ',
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
            child: const Text('Ð¡ÐºÐ°ÑÑƒÐ²Ð°Ñ‚Ð¸'),
          ),
        if (_downloadComplete)
          FilledButton(
            onPressed: _installUpdate,
            child: const Text('Ð’ÑÑ‚Ð°Ð½Ð¾Ð²Ð¸Ñ‚Ð¸'),
          ),
      ],
    );
  }

}
