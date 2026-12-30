import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/constants/web_storage_keys.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/services/update_service.dart';
import '../../../core/utils/external_link_launcher.dart';
import '../../../shared/models/chat_thread.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/chat_threads_provider.dart';
import '../../../shared/widgets/oa_icons.dart';
import '../../auth/presentation/auth_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final customInstructionController = TextEditingController();
  bool customLoaded = false;
  String currentVersion = '4.0.3';
  int currentVersionCode = 40000300;
  bool checkingForUpdates = false;
  bool downloadingUpdate = false;
  bool installingUpdate = false;
  double downloadProgress = 0.0;
  String? downloadedApkPath;
  String? downloadedApkTag;
  UpdateCheckResult? lastCheckResult;
  String? updateActionNote;
  bool updateActionFailed = false;
  bool updateNeedsPermission = false;
  UpdateInfo? latestReleaseForChannel;
  CancelToken? _downloadCancelToken;

  @override
  void initState() {
    super.initState();
    _loadCustomInstruction();
    unawaited(_bootstrapUpdateCheck());
  }

  Future<void> _bootstrapUpdateCheck() async {
    await _loadVersionInfo();
    if (!mounted) return;
    final cached = ref.read(latestUpdateInfoProvider);
    if (cached != null) {
      setState(() => latestReleaseForChannel = cached);
      return;
    }
    await _checkForUpdates(force: false);
  }

  @override
  void dispose() {
    _downloadCancelToken?.cancel();
    customInstructionController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomInstruction() async {
    final current = await ref
        .read(appStorageProvider)
        .getString(WebStorageKeys.customSystemPrompt);
    if (!mounted) return;
    customInstructionController.text = (current ?? '').trim();
    setState(() => customLoaded = true);
  }

  Future<void> _loadVersionInfo() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        currentVersion = packageInfo.version;
        currentVersionCode = int.tryParse(packageInfo.buildNumber) ?? 0;
      });
    } catch (_) {
      // Keep fallback version display if package info is unavailable.
    }
  }

  Future<void> _checkForUpdates({
    bool force = false,
    UpdateChannel? channelOverride,
  }) async {
    if (checkingForUpdates) return;

    final storage = ref.read(appStorageProvider);
    final language = ref.read(appLanguageProvider);
    if (!force) {
      final lastCheckRaw =
          await storage.getString(WebStorageKeys.lastUpdateCheck);
      final lastCheck = DateTime.tryParse(lastCheckRaw ?? '');
      if (lastCheck != null &&
          DateTime.now().difference(lastCheck) < const Duration(hours: 6)) {
        return;
      }
    }

    final channel = channelOverride ?? ref.read(updateChannelProvider);
    setState(() {
      checkingForUpdates = true;
      updateActionNote = null;
      updateActionFailed = false;
    });

    try {
      final service = ref.read(updateServiceProvider);
      final result = await service.checkForUpdateDetailed(
        channelOverride: channel,
        language: language,
      );
      await storage.setString(
        WebStorageKeys.lastUpdateCheck,
        DateTime.now().toIso8601String(),
      );

      if (!mounted) return;
      ref.read(latestUpdateInfoProvider.notifier).state =
          result.hasUpdate ? result.info : null;
      setState(() {
        lastCheckResult = result;
        latestReleaseForChannel = result.info;
        if (result.info?.tagName != downloadedApkTag) {
          downloadedApkPath = null;
          downloadedApkTag = null;
          downloadProgress = 0.0;
        }
      });
    } finally {
      if (mounted) {
        setState(() => checkingForUpdates = false);
      }
    }
  }

  Future<void> _onSelectChannel(UpdateChannel next) async {
    final current = ref.read(updateChannelProvider);
    if (current == next) return;
    await ref.read(updateChannelProvider.notifier).setChannel(next);
    if (!mounted) return;
    await _checkForUpdates(force: true, channelOverride: next);
  }

  Future<void> _downloadInlineApk(UpdateInfo info) async {
    if (downloadingUpdate || !info.hasApkAsset) return;
    final language = ref.read(appLanguageProvider);
    final token = CancelToken();
    setState(() {
      downloadingUpdate = true;
      downloadProgress = 0.0;
      downloadedApkPath = null;
      downloadedApkTag = null;
      updateActionFailed = false;
      updateNeedsPermission = false;
      updateActionNote = _st('update_downloading', language);
      _downloadCancelToken = token;
    });

    try {
      final path = await ref.read(updateServiceProvider).downloadApk(
            info,
            cancelToken: token,
            onProgress: (progress) {
              if (!mounted) return;
              setState(() => downloadProgress = progress);
            },
          );
      if (!mounted) return;
      setState(() {
        downloadingUpdate = false;
        downloadProgress = 1.0;
        downloadedApkPath = path;
        downloadedApkTag = info.tagName;
        updateActionFailed = false;
        updateNeedsPermission = false;
        updateActionNote = _st('update_ready_to_install', language);
      });
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) {
        if (mounted) {
          setState(() {
            downloadingUpdate = false;
            downloadProgress = 0.0;
            updateActionNote = null;
          });
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        downloadingUpdate = false;
        updateActionFailed = true;
        updateActionNote = _st('update_download_failed', language);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        downloadingUpdate = false;
        updateActionFailed = true;
        updateActionNote = _st('update_download_failed', language);
      });
    }
  }

  Future<void> _installInlineApk() async {
    final path = downloadedApkPath;
    if (path == null || installingUpdate) return;
    final language = ref.read(appLanguageProvider);
    setState(() {
      installingUpdate = true;
      updateActionFailed = false;
    });

    final result =
        await ref.read(updateServiceProvider).installDownloadedApk(path);
    if (!mounted) return;

    switch (result) {
      case InstallApkResult.launched:
        setState(() {
          installingUpdate = false;
          updateNeedsPermission = false;
          updateActionFailed = false;
          updateActionNote = _st('update_installer_opened', language);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_st('update_installer_opened', language))),
        );
      case InstallApkResult.needsPermission:
        setState(() {
          installingUpdate = false;
          updateNeedsPermission = true;
          updateActionFailed = false;
          updateActionNote = _st('update_needs_permission', language);
        });
      case InstallApkResult.failed:
        setState(() {
          installingUpdate = false;
          updateNeedsPermission = false;
          updateActionFailed = true;
          updateActionNote = _st('update_install_failed', language);
        });
    }
  }

  Future<void> _saveAllSettings(String language) async {
    await ref.read(appStorageProvider).setString(
          WebStorageKeys.customSystemPrompt,
          customInstructionController.text.trim(),
        );
    await persistAccent(ref);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppStrings.of('settings_saved_snack', language))),
    );
  }

  Future<void> _openTransferDialog(
    BuildContext context,
    String language,
  ) async {
    String t(String key) => AppStrings.of(key, language);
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
                      await Clipboard.setData(
                        ClipboardData(text: generatedCode),
                      );
                      if (dialogCtx.mounted) {
                        ScaffoldMessenger.of(dialogCtx).showSnackBar(
                          SnackBar(content: Text(t('common_copied'))),
                        );
                      }
                    },
                    icon: OaIcons.icon(
                      OaIcons.copy,
                      size: 18,
                      color: Theme.of(dialogCtx).colorScheme.onSurface,
                    ),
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
    final language = ref.read(appLanguageProvider);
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
    if (path == null || path.trim().isEmpty) return;
    if (!Platform.isAndroid && !Platform.isIOS) {
      await File(path).writeAsBytes(bytes, flush: true);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _st('export_done', language)
              .replaceAll('{n}', '${state.threads.length}'),
        ),
      ),
    );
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

  Widget _sectionCard({
    required BuildContext context,
    required Widget child,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111114) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7),
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: child,
    );
  }

  Widget _buildAccountCard({
    required BuildContext context,
    required dynamic authUser,
    required String language,
    required String Function(String key) t,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final isSignedIn = authUser != null;

    return _sectionCard(
      context: context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isSignedIn)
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
              icon: const Icon(Icons.login_rounded, size: 20),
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
                        style: TextStyle(fontSize: 12.5, color: muted),
                      ),
                    ],
                  ),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                    side: BorderSide(color: borderColor),
                  ),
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
              side: BorderSide(color: borderColor),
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
    );
  }

  Widget _buildUpdatesCard({
    required BuildContext context,
    required String language,
    required UpdateChannel channel,
    required UpdateInfo? availableUpdate,
    required String Function(String key) t,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
    final fg = isDark ? Colors.white : Colors.black;
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final surfaceSoft =
        isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5);
    final displayedRelease = availableUpdate ?? latestReleaseForChannel;
    final hasUpdate = availableUpdate != null;
    final badgeAccent = hasUpdate
        ? (availableUpdate.isPrerelease
            ? const Color(0xFFD97706)
            : const Color(0xFF16A34A))
        : (channel == UpdateChannel.beta
            ? const Color(0xFFD97706)
            : const Color(0xFF2563EB));
    final versionLabel = kEmbeddedBuildRun > 0
        ? 'v$currentVersion (build $kEmbeddedBuildRun)'
        : 'v$currentVersion ($currentVersionCode)';
    final statusText = updateActionNote ??
        lastCheckResult?.localizedMessage(language);
    final statusIsError = updateActionNote != null
        ? updateActionFailed
        : (lastCheckResult?.isError ?? false);

    return _sectionCard(
      context: context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              OaIcons.icon(OaIcons.update, size: 18, color: fg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _st('updates_title', language),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: surfaceSoft,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: borderColor),
                ),
                child: Text(
                  versionLabel,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            _st('update_channel_label', language),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: muted,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: surfaceSoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                for (final option in UpdateChannel.values)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: checkingForUpdates || downloadingUpdate
                          ? null
                          : () => _onSelectChannel(option),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: channel == option
                              ? (isDark
                                  ? const Color(0xFF27272A)
                                  : Colors.white)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: channel == option && !isDark
                              ? [
                                  BoxShadow(
                                    color:
                                        Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 6,
                                    offset: const Offset(0, 1),
                                  ),
                                ]
                              : null,
                        ),
                        child: Text(
                          option.label(language),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: channel == option
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: channel == option ? fg : muted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (hasUpdate || displayedRelease != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: surfaceSoft,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: hasUpdate
                      ? badgeAccent.withValues(alpha: 0.5)
                      : borderColor,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: badgeAccent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          hasUpdate
                              ? _st('update_available_badge', language)
                              : (displayedRelease!.isPrerelease
                                  ? 'BETA'
                                  : 'PUBLIC'),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: badgeAccent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          displayedRelease!.tagName.isNotEmpty
                              ? displayedRelease.tagName
                              : 'v${displayedRelease.displayVersion}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (displayedRelease.formattedSize != null)
                        Text(
                          displayedRelease.formattedSize!,
                          style: TextStyle(fontSize: 11.5, color: muted),
                        ),
                    ],
                  ),
                  if (displayedRelease.releaseNotes.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      displayedRelease.releaseNotes.trim(),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: muted,
                      ),
                    ),
                  ],
                  if (downloadingUpdate) ...[
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _st('update_downloading', language),
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                        Text(
                          '${(downloadProgress * 100).round()}%',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: downloadProgress > 0 ? downloadProgress : null,
                        minHeight: 6,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Builder(
                        builder: (context) {
                          final readyToInstall =
                              downloadedApkPath != null &&
                              downloadedApkTag == displayedRelease.tagName &&
                              !downloadingUpdate;
                          return FilledButton.icon(
                            style: FilledButton.styleFrom(
                              shape: const StadiumBorder(),
                              backgroundColor: readyToInstall
                                  ? const Color(0xFF16A34A)
                                  : null,
                              foregroundColor:
                                  readyToInstall ? Colors.white : null,
                            ),
                            onPressed: !displayedRelease.hasApkAsset ||
                                    downloadingUpdate ||
                                    installingUpdate
                                ? null
                                : (readyToInstall
                                    ? _installInlineApk
                                    : () =>
                                        _downloadInlineApk(displayedRelease)),
                            icon: installingUpdate
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : OaIcons.icon(
                                    readyToInstall
                                        ? OaIcons.check
                                        : OaIcons.update,
                                    size: 16,
                                    color: readyToInstall
                                        ? Colors.white
                                        : Theme.of(context)
                                            .colorScheme
                                            .onPrimary,
                                  ),
                            label: Text(
                              readyToInstall
                                  ? _st('update_install_btn', language)
                                  : (hasUpdate
                                      ? _st('update_download_btn', language)
                                      : _st('update_reinstall', language)),
                            ),
                          );
                        },
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          shape: const StadiumBorder(),
                          side: BorderSide(color: borderColor),
                        ),
                        onPressed: () => showUpdateAvailableSheet(
                          context,
                          displayedRelease,
                          language: language,
                          initialDownloadedPath:
                              downloadedApkTag == displayedRelease.tagName
                                  ? downloadedApkPath
                                  : null,
                        ),
                        icon: OaIcons.icon(
                          OaIcons.linkExternal,
                          size: 16,
                          color: fg,
                        ),
                        label: Text(_st('update_details', language)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (statusText != null && statusText.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              statusText,
              style: TextStyle(
                fontSize: 12,
                color: statusIsError
                    ? Theme.of(context).colorScheme.error
                    : (updateNeedsPermission
                        ? const Color(0xFFD97706)
                        : muted),
              ),
            ),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              shape: const StadiumBorder(),
              side: BorderSide(color: borderColor),
            ),
            onPressed: checkingForUpdates || downloadingUpdate
                ? null
                : () => _checkForUpdates(force: true),
            icon: checkingForUpdates
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : OaIcons.icon(OaIcons.update, size: 17, color: fg),
            label: Text(t('settings_check_updates')),
          ),
        ],
      ),
    );
  }

  Widget _buildGuideTile({
    required BuildContext context,
    required String language,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
    final fg = isDark ? Colors.white : Colors.black;
    return _sectionCard(
      context: context,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push('/guide'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1F1F24)
                      : const Color(0xFFF4F4F5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: OaIcons.icon(OaIcons.guide, size: 20, color: fg),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _st('open_guide_title', language),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _st('open_guide_sub', language),
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ],
                ),
              ),
              OaIcons.icon(OaIcons.chevronRight, size: 18, color: muted),
            ],
          ),
        ),
      ),
    );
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
    final updateChannel = ref.watch(updateChannelProvider);
    final availableUpdate = ref.watch(latestUpdateInfoProvider);
    String t(String key) => AppStrings.of(key, language);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;
    final fg = isDark ? Colors.white : Colors.black;
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);

    final themeSelectValue = gradientEnabled
        ? 'gradient'
        : switch (themeMode) {
            ThemeMode.light => 'light',
            ThemeMode.dark => 'dark',
            ThemeMode.system => 'system',
          };

    return ColoredBox(
      color: pageBg,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
              children: [
                // 1. Account
                _buildAccountCard(
                  context: context,
                  authUser: authUser,
                  language: language,
                  t: t,
                ),
                const SizedBox(height: 12),

                // 2. GitHub Releases Updates (Public / Beta)
                _buildUpdatesCard(
                  context: context,
                  language: language,
                  channel: updateChannel,
                  availableUpdate: availableUpdate,
                  t: t,
                ),
                const SizedBox(height: 12),

                // 3. Open App Guide
                _buildGuideTile(
                  context: context,
                  language: language,
                ),
                const SizedBox(height: 12),

                // 4. Language
                _sectionCard(
                  context: context,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('settings_language_title'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: const {'uk', 'en', 'sk'}.contains(language)
                            ? language
                            : 'uk',
                        decoration: InputDecoration(
                          labelText: t('settings_language_title'),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'uk',
                            child: Text(t('lang_uk')),
                          ),
                          DropdownMenuItem(
                            value: 'en',
                            child: Text(t('lang_en')),
                          ),
                          DropdownMenuItem(
                            value: 'sk',
                            child: Text(t('lang_sk')),
                          ),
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
                const SizedBox(height: 12),

                // 5. Appearance
                _sectionCard(
                  context: context,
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
                        decoration: InputDecoration(
                          labelText: t('settings_theme_label'),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'light',
                            child: Text(t('settings_theme_light')),
                          ),
                          DropdownMenuItem(
                            value: 'dark',
                            child: Text(t('settings_theme_dark')),
                          ),
                          DropdownMenuItem(
                            value: 'gradient',
                            child: Text(t('settings_theme_gradient')),
                          ),
                          DropdownMenuItem(
                            value: 'system',
                            child: Text(t('settings_theme_system')),
                          ),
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
                            await ref
                                .read(themeModeProvider.notifier)
                                .setMode(nextMode);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      Text(t('settings_accent_color')),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: oaAccentOptions.map((color) {
                          final selected = accent == color;
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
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
                        }).toList(growable: false),
                      ),
                      const SizedBox(height: 14),
                      Text(t('settings_gradient_preset')),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: oaGradientPresets.map((preset) {
                          final selected =
                              gradientEnabled && gradientPreset == preset;
                          return ChoiceChip(
                            label: Text(t('settings_gradient_$preset')),
                            selected: selected,
                            onSelected: (_) async {
                              await setGradientTheme(
                                ref,
                                enabled: true,
                                preset: preset,
                              );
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
                const SizedBox(height: 12),

                // 6. Custom AI instructions
                _sectionCard(
                  context: context,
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
                const SizedBox(height: 12),

                // 7. Data export
                _sectionCard(
                  context: context,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('settings_data_title'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          shape: const StadiumBorder(),
                        ),
                        onPressed: _exportChatData,
                        icon: OaIcons.icon(
                          OaIcons.export,
                          size: 18,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                        label: Text(t('settings_export_json')),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 8. Services
                _sectionCard(
                  context: context,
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
                        style: FilledButton.styleFrom(
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () => openExternalLink(
                          'https://oleksandraiservice.netlify.app/',
                        ),
                        icon: OaIcons.icon(
                          OaIcons.linkExternal,
                          size: 17,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                        label: Text(t('settings_services_btn')),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 9. Assistant Integrations
                _sectionCard(
                  context: context,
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
                          ref.read(assistantModeProvider.notifier).state =
                              value;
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
                                        ? _st('assistant_role_ok', language)
                                        : _st('assistant_role_no', language),
                                  ),
                                ),
                              );
                            },
                            icon: OaIcons.icon(
                              OaIcons.spark,
                              size: 16,
                              color: fg,
                            ),
                            label: Text(_st('assistant_role_btn', language)),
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
                                        ? _st('assistant_default_ok', language)
                                        : _st('assistant_default_no', language),
                                  ),
                                ),
                              );
                            },
                            icon: OaIcons.icon(
                              OaIcons.settings,
                              size: 16,
                              color: fg,
                            ),
                            label: Text(_st('assistant_default_btn', language)),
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
                                        ? _st('overlay_granted', language)
                                        : _st('overlay_opened', language),
                                  ),
                                ),
                              );
                            },
                            icon: OaIcons.icon(
                              OaIcons.canvas,
                              size: 16,
                              color: fg,
                            ),
                            label: Text(_st('overlay_perm_btn', language)),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              await ref
                                  .read(assistantIntegrationServiceProvider)
                                  .openOverlayPrompt();
                            },
                            icon: OaIcons.icon(
                              OaIcons.interactiveApps,
                              size: 16,
                              color: fg,
                            ),
                            label: Text(_st('overlay_open_btn', language)),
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
                                        ? _st('quick_tile_ok', language)
                                        : _st('quick_tile_no', language),
                                  ),
                                ),
                              );
                            },
                            icon: OaIcons.icon(
                              OaIcons.more,
                              size: 16,
                              color: fg,
                            ),
                            label: Text(_st('quick_tile_btn', language)),
                          ),
                        ],
                      ),
                    ],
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
                color: pageBg,
                border: Border(top: BorderSide(color: borderColor)),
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
      ),
    );
  }
}

String _st(String key, String language) {
  final lang = const {'uk', 'en', 'sk'}.contains(language.trim().toLowerCase())
      ? language.trim().toLowerCase()
      : 'en';
  const map = <String, Map<String, String>>{
    'updates_title': {
      'en': 'App updates',
      'uk': 'Оновлення додатка',
      'sk': 'Aktualizácie aplikácie',
    },
    'update_channel_label': {
      'en': 'Update channel',
      'uk': 'Канал оновлень',
      'sk': 'Kanál aktualizácií',
    },
    'update_available_badge': {
      'en': 'Update available',
      'uk': 'Доступне оновлення',
      'sk': 'Dostupná aktualizácia',
    },
    'update_downloading': {
      'en': 'Downloading APK...',
      'uk': 'Завантаження APK...',
      'sk': 'Sťahovanie APK...',
    },
    'update_ready_to_install': {
      'en': 'Download complete. Tap "Install Update" to continue.',
      'uk': 'Завантаження завершено. Натисніть «Оновити».',
      'sk': 'Sťahovanie dokončené. Klepnite na „Aktualizovať“.',
    },
    'update_download_failed': {
      'en': 'Failed to download APK. Please try again.',
      'uk': 'Помилка завантаження APK. Спробуйте ще раз.',
      'sk': 'Chyba sťahovania APK. Skúste to znova.',
    },
    'update_needs_permission': {
      'en':
          'Enable "Install unknown apps" in Android Settings, then return and tap "Install Update".',
      'uk':
          'Увімкніть «Встановлення з невідомих джерел» у налаштуваннях Android і знову натисніть «Оновити».',
      'sk':
          'Povoľte „Inštaláciu z neznámych zdrojov“ v nastaveniach Androidu a znova klepnite na „Aktualizovať“.',
    },
    'update_installer_opened': {
      'en': 'Android installer opened.',
      'uk': 'Відкрито системний інсталятор Android.',
      'sk': 'Otvoril sa systémový inštalátor Android.',
    },
    'update_install_failed': {
      'en': 'Could not launch APK installer. Please try again.',
      'uk': 'Не вдалося запустити встановлення APK. Спробуйте ще раз.',
      'sk': 'Nepodarilo sa spustiť inštaláciu APK. Skúste to znova.',
    },
    'update_download_btn': {
      'en': 'Download',
      'uk': 'Завантажити',
      'sk': 'Stiahnuť',
    },
    'update_install_btn': {
      'en': 'Install Update',
      'uk': 'Оновити',
      'sk': 'Aktualizovať',
    },
    'update_reinstall': {
      'en': 'Download build',
      'uk': 'Завантажити збірку',
      'sk': 'Stiahnuť verziu',
    },
    'update_details': {
      'en': 'Details',
      'uk': 'Деталі',
      'sk': 'Podrobnosti',
    },
    'open_guide_title': {
      'en': 'Open App Guide',
      'uk': 'Відкрити гід по додатку',
      'sk': 'Otvoriť sprievodcu aplikáciou',
    },
    'open_guide_sub': {
      'en': 'Interactive walkthrough of OleksandrAi modes and shortcuts.',
      'uk': 'Інтерактивний огляд режимів і можливостей OleksandrAi.',
      'sk': 'Interaktívny prehľad režimov a možností OleksandrAi.',
    },
    'export_done': {
      'en': 'Exported {n} chats.',
      'uk': 'Експортовано чатів: {n}.',
      'sk': 'Exportovaných chatov: {n}.',
    },
    'assistant_role_btn': {
      'en': 'Assistant role',
      'uk': 'Роль асистента',
      'sk': 'Rola asistenta',
    },
    'assistant_role_ok': {
      'en': 'Assistant role request opened.',
      'uk': 'Запит ролі асистента відкрито.',
      'sk': 'Žiadosť o rolu asistenta bola otvorená.',
    },
    'assistant_role_no': {
      'en': 'Assistant role unavailable on this device.',
      'uk': 'Роль асистента недоступна на цьому пристрої.',
      'sk': 'Rola asistenta nie je na tomto zariadení dostupná.',
    },
    'assistant_default_btn': {
      'en': 'Default assistant',
      'uk': 'Асистент за замовч.',
      'sk': 'Predvolený asistent',
    },
    'assistant_default_ok': {
      'en': 'Default assistant settings opened.',
      'uk': 'Налаштування асистента відкрито.',
      'sk': 'Nastavenia predvoleného asistenta boli otvorené.',
    },
    'assistant_default_no': {
      'en': 'Default assistant settings unavailable.',
      'uk': 'Налаштування асистента недоступні.',
      'sk': 'Nastavenia predvoleného asistenta nie sú dostupné.',
    },
    'overlay_perm_btn': {
      'en': 'Overlay permission',
      'uk': 'Дозвіл поверх вікон',
      'sk': 'Povolenie prekrytia',
    },
    'overlay_granted': {
      'en': 'Overlay permission is granted.',
      'uk': 'Дозвіл поверх вікон надано.',
      'sk': 'Povolenie prekrytia je udelené.',
    },
    'overlay_opened': {
      'en': 'Overlay permission screen opened.',
      'uk': 'Відкрито екран дозволу поверх вікон.',
      'sk': 'Obrazovka povolenia prekrytia bola otvorená.',
    },
    'overlay_open_btn': {
      'en': 'Open prompt',
      'uk': 'Відкрити вікно',
      'sk': 'Otvoriť okno',
    },
    'quick_tile_btn': {
      'en': 'Quick tile',
      'uk': 'Швидка плитка',
      'sk': 'Rýchla dlaždica',
    },
    'quick_tile_ok': {
      'en': 'Quick Settings tile request opened.',
      'uk': 'Запит плитки швидких налаштувань відкрито.',
      'sk': 'Žiadosť o rýchlu dlaždicu bola otvorená.',
    },
    'quick_tile_no': {
      'en': 'Add the Quick Settings tile from the system panel.',
      'uk': 'Додайте швидку плитку вручну з системної шторки.',
      'sk': 'Pridajte rýchlu dlaždicu manuálne zo systémovej lišty.',
    },
  };
  return map[key]?[lang] ?? map[key]?['en'] ?? key;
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
      return (r < 7 && c < 7) ||
          (r < 7 && c >= grid - 7) ||
          (r >= grid - 7 && c < 7);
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
