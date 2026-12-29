import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/providers/app_bootstrap_provider.dart';
import '../../shared/widgets/oa_icons.dart';
import '../interfaces/app_storage.dart';

const String kGitHubReleasesApiUrl =
    'https://api.github.com/repos/hisensetelevizor647-art/oleksandrai_app_v2/releases';
const String kGitHubReleasesPageUrl =
    'https://github.com/hisensetelevizor647-art/oleksandrai_app_v2/releases';
const String kUpdateChannelStorageKey = 'oa_update_channel_v1';
const String kPreferredApkAssetName = 'oleksandrai-release.apk';
const String kUpdaterMethodChannelName = 'ai.oleksandrai.app/updater';
const int kEmbeddedBuildRun = int.fromEnvironment(
  'APP_BUILD_RUN',
  defaultValue: 0,
);

enum UpdateChannel { public, beta }

enum UpdateCheckStatus {
  updateAvailable,
  upToDate,
  noReleaseForChannel,
  repoPrivateOrNotFound,
  networkError,
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    required this.channel,
    required this.message,
    this.info,
    this.httpStatusCode,
  });

  final UpdateCheckStatus status;
  final UpdateChannel channel;
  final String message;
  final UpdateInfo? info;
  final int? httpStatusCode;

  bool get hasUpdate =>
      status == UpdateCheckStatus.updateAvailable && info != null;

  bool get isError =>
      status == UpdateCheckStatus.repoPrivateOrNotFound ||
      status == UpdateCheckStatus.networkError;

  String localizedMessage(String language) {
    final lang = _normalizeLang(language);
    return switch (status) {
      UpdateCheckStatus.updateAvailable => switch (lang) {
          'uk' => 'Доступна новіша версія для каналу ${channel.label(lang)}.',
          'sk' => 'Pre kanál ${channel.label(lang)} je dostupná novšia verzia.',
          _ => 'A newer release is available on ${channel.label(lang)}.',
        },
      UpdateCheckStatus.upToDate => switch (lang) {
          'uk' => 'У вас встановлено найновішу версію для цього каналу.',
          'sk' => 'Máte najnovšiu verziu pre tento kanál.',
          _ => 'You are on the latest release for this channel.',
        },
      UpdateCheckStatus.noReleaseForChannel => channel == UpdateChannel.public
          ? switch (lang) {
              'uk' =>
                'Стабільних Public релізів ще немає. Спробуйте канал Beta або опублікуйте стабільний реліз.',
              'sk' =>
                'Zatiaľ nie sú žiadne stabilné Public vydania. Skúste kanál Beta alebo publikujte stabilné vydanie.',
              _ =>
                'No stable Public release published yet. Switch to Beta or publish a public release.',
            }
          : switch (lang) {
              'uk' => 'Beta релізів для цього каналу ще не знайдено.',
              'sk' => 'Pre kanál Beta zatiaľ neboli nájdené žiadne vydania.',
              _ => 'No Beta releases found yet.',
            },
      UpdateCheckStatus.repoPrivateOrNotFound => switch (lang) {
          'uk' =>
            'Репозиторій оновлень недоступний (HTTP 404). Переконайтеся, що репозиторій GitHub є публічним.',
          'sk' =>
            'Repozitár aktualizácií nie je dostupný (HTTP 404). Skontrolujte, či je repozitár GitHub verejný.',
          _ =>
            'Releases repository not found (HTTP 404). Ensure the GitHub repository is Public.',
        },
      UpdateCheckStatus.networkError => switch (lang) {
          'uk' =>
            'Не вдалося перевірити оновлення на GitHub. Перевірте інтернет-з’єднання.',
          'sk' =>
            'Nepodarilo sa skontrolovať aktualizácie na GitHub. Skontrolujte pripojenie na internet.',
          _ =>
            'Could not reach GitHub Releases. Check your internet connection and try again.',
        },
    };
  }
}

extension UpdateChannelX on UpdateChannel {
  String get storageValue => name;

  static UpdateChannel fromStorage(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return normalized == 'beta' ? UpdateChannel.beta : UpdateChannel.public;
  }

  String label(String language) {
    final lang = _normalizeLang(language);
    if (this == UpdateChannel.beta) {
      return switch (lang) {
        'uk' => 'Beta (Тестувальники)',
        'sk' => 'Beta (Testeri)',
        _ => 'Beta (Testers)',
      };
    }
    return 'Public';
  }
}

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.tagName,
    required this.buildNumber,
    required this.releaseNotes,
    required this.publishedAt,
    required this.downloadUrl,
    required this.assetSize,
    required this.isPrerelease,
    required this.htmlUrl,
  });

  final String version;
  final String tagName;
  final int buildNumber;
  final String releaseNotes;
  final DateTime? publishedAt;
  final String? downloadUrl;
  final int? assetSize;
  final bool isPrerelease;
  final String htmlUrl;

  bool get hasApkAsset => (downloadUrl ?? '').trim().isNotEmpty;

  String get displayVersion =>
      version.isNotEmpty ? version : tagName.replaceFirst(RegExp(r'^v'), '');

  String? get formattedSize {
    final size = assetSize;
    if (size == null || size <= 0) return null;
    final mb = size / (1024 * 1024);
    if (mb >= 1) {
      return '${mb.toStringAsFixed(1)} MB';
    }
    final kb = size / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }

  factory UpdateInfo.fromGitHubRelease(Map<String, dynamic> json) {
    final tagName = (json['tag_name'] ?? '').toString().trim();
    final releaseName = (json['name'] ?? '').toString().trim();
    final rawBody = (json['body'] ?? '').toString().trim();
    final htmlUrl =
        (json['html_url'] ?? kGitHubReleasesPageUrl).toString().trim();
    final isPrerelease = json['prerelease'] == true;
    final publishedAt = DateTime.tryParse(
      (json['published_at'] ?? '').toString().trim(),
    );

    final parsedVersion = _extractSemver(tagName) ??
        _extractSemver(releaseName) ??
        tagName.replaceFirst(RegExp(r'^v', caseSensitive: false), '');
    final parsedBuild = _extractBuildNumber(tagName, releaseName);

    String? downloadUrl;
    int? assetSize;
    final assetsRaw = json['assets'];
    if (assetsRaw is List) {
      Map<String, dynamic>? preferred;
      Map<String, dynamic>? firstApk;
      for (final item in assetsRaw) {
        if (item is! Map) continue;
        final map = item.map((k, v) => MapEntry(k.toString(), v));
        final name = (map['name'] ?? '').toString().trim().toLowerCase();
        final url = (map['browser_download_url'] ?? '').toString().trim();
        if (url.isEmpty || !name.endsWith('.apk')) continue;
        firstApk ??= map;
        if (name == kPreferredApkAssetName.toLowerCase()) {
          preferred = map;
          break;
        }
      }
      final chosen = preferred ?? firstApk;
      if (chosen != null) {
        downloadUrl = (chosen['browser_download_url'] ?? '').toString().trim();
        final rawSize = chosen['size'];
        if (rawSize is int) {
          assetSize = rawSize;
        } else {
          assetSize = int.tryParse((rawSize ?? '').toString());
        }
      }
    }

    return UpdateInfo(
      version: parsedVersion,
      tagName: tagName,
      buildNumber: parsedBuild,
      releaseNotes: rawBody,
      publishedAt: publishedAt,
      downloadUrl: downloadUrl,
      assetSize: assetSize,
      isPrerelease: isPrerelease,
      htmlUrl: htmlUrl.isNotEmpty ? htmlUrl : kGitHubReleasesPageUrl,
    );
  }
}

class UpdateService {
  UpdateService({
    required AppStorage storage,
    Dio? dio,
    MethodChannel? updaterChannel,
  })  : _storage = storage,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(minutes: 5),
                headers: const <String, String>{
                  'Accept': 'application/vnd.github+json',
                  'User-Agent': 'OleksandrAi-Android',
                },
              ),
            ),
        _updaterChannel =
            updaterChannel ?? const MethodChannel(kUpdaterMethodChannelName);

  final AppStorage _storage;
  final Dio _dio;
  final MethodChannel _updaterChannel;

  Future<UpdateChannel> getSavedChannel() async {
    final raw = await _storage.getString(kUpdateChannelStorageKey);
    return UpdateChannelX.fromStorage(raw);
  }

  Future<void> setSavedChannel(UpdateChannel channel) async {
    await _storage.setString(kUpdateChannelStorageKey, channel.storageValue);
  }

  Future<List<Map<String, dynamic>>> _fetchReleases() async {
    final response = await _dio.get<dynamic>(
      kGitHubReleasesApiUrl,
      queryParameters: const <String, dynamic>{'per_page': 20},
      options: Options(
        receiveTimeout: const Duration(seconds: 15),
        headers: const <String, String>{
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'OleksandrAi-Android',
        },
      ),
    );
    final data = response.data;
    if (response.statusCode != 200 || data is! List) {
      return const <Map<String, dynamic>>[];
    }
    return data
        .whereType<Map>()
        .map((item) => item.map((k, v) => MapEntry(k.toString(), v)))
        .toList(growable: false);
  }

  Future<UpdateInfo?> fetchLatestRelease({
    UpdateChannel? channelOverride,
  }) async {
    final channel = channelOverride ?? await getSavedChannel();
    final releases = await _fetchReleases();
    return _pickReleaseForChannel(releases, channel);
  }

  UpdateInfo? _pickReleaseForChannel(
    List<Map<String, dynamic>> releases,
    UpdateChannel channel,
  ) {
    for (final json in releases) {
      if (json['draft'] == true) continue;
      final isPrerelease = json['prerelease'] == true;
      if (channel == UpdateChannel.public && isPrerelease) continue;
      return UpdateInfo.fromGitHubRelease(json);
    }
    return null;
  }

  Future<UpdateCheckResult> checkForUpdateDetailed({
    UpdateChannel? channelOverride,
    String language = 'en',
  }) async {
    final channel = channelOverride ?? await getSavedChannel();
    final lang = _normalizeLang(language);

    List<Map<String, dynamic>> releases;
    try {
      releases = await _fetchReleases();
    } on DioException catch (error) {
      final code = error.response?.statusCode;
      if (code == 404) {
        final result = UpdateCheckResult(
          status: UpdateCheckStatus.repoPrivateOrNotFound,
          channel: channel,
          httpStatusCode: code,
          message: '',
        );
        return UpdateCheckResult(
          status: result.status,
          channel: result.channel,
          httpStatusCode: result.httpStatusCode,
          message: result.localizedMessage(lang),
        );
      }
      final result = UpdateCheckResult(
        status: UpdateCheckStatus.networkError,
        channel: channel,
        httpStatusCode: code,
        message: '',
      );
      return UpdateCheckResult(
        status: result.status,
        channel: result.channel,
        httpStatusCode: result.httpStatusCode,
        message: result.localizedMessage(lang),
      );
    } catch (_) {
      final result = UpdateCheckResult(
        status: UpdateCheckStatus.networkError,
        channel: channel,
        message: '',
      );
      return UpdateCheckResult(
        status: result.status,
        channel: result.channel,
        message: result.localizedMessage(lang),
      );
    }

    final latest = _pickReleaseForChannel(releases, channel);
    if (latest == null) {
      final result = UpdateCheckResult(
        status: UpdateCheckStatus.noReleaseForChannel,
        channel: channel,
        message: '',
      );
      return UpdateCheckResult(
        status: result.status,
        channel: result.channel,
        message: result.localizedMessage(lang),
      );
    }

    final packageInfo = await PackageInfo.fromPlatform();
    final currentVersion = packageInfo.version;
    final currentBuild = int.tryParse(packageInfo.buildNumber) ?? 0;

    final newer = isNewerRelease(
      candidateVersion: latest.version,
      candidateBuild: latest.buildNumber,
      currentVersion: currentVersion,
      currentBuild: currentBuild,
      currentBetaRun: kEmbeddedBuildRun,
      candidateIsPrerelease: latest.isPrerelease,
    );

    final status =
        newer ? UpdateCheckStatus.updateAvailable : UpdateCheckStatus.upToDate;
    final result = UpdateCheckResult(
      status: status,
      channel: channel,
      info: latest,
      message: '',
    );
    return UpdateCheckResult(
      status: status,
      channel: channel,
      info: latest,
      message: result.localizedMessage(lang),
    );
  }

  Future<UpdateInfo?> checkForUpdate({UpdateChannel? channelOverride}) async {
    final result = await checkForUpdateDetailed(
      channelOverride: channelOverride,
    );
    return result.hasUpdate ? result.info : null;
  }

  static bool isNewerRelease({
    required String candidateVersion,
    required int candidateBuild,
    required String currentVersion,
    required int currentBuild,
    int currentBetaRun = kEmbeddedBuildRun,
    bool candidateIsPrerelease = false,
  }) {
    final candParts = _parseSemverParts(candidateVersion);
    final currParts = _parseSemverParts(currentVersion);
    for (var i = 0; i < 3; i++) {
      if (candParts[i] != currParts[i]) {
        return candParts[i] > currParts[i];
      }
    }

    // Same semver: compare beta CI run numbers accurately (e.g. 124 > 123),
    // never comparing small beta run numbers against large versionCodes (40000100).
    if (candidateIsPrerelease &&
        candidateBuild > 0 &&
        candidateBuild < 100000) {
      if (currentBetaRun > 0) {
        return candidateBuild > currentBetaRun;
      }
      return false;
    }

    if (candidateBuild > 0 && currentBuild > 0) {
      return candidateBuild > currentBuild;
    }
    if (candidateBuild > 0 && currentBuild == 0) {
      return true;
    }
    return false;
  }

  Future<bool> downloadAndInstallUpdate(
    UpdateInfo info, {
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final url = (info.downloadUrl ?? '').trim();
    if (url.isEmpty) {
      return _openFallbackUrl(info.htmlUrl);
    }

    String? savePath;
    try {
      final tempDir = await getTemporaryDirectory();
      final safeTag = info.tagName
          .replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final fileName = safeTag.isNotEmpty
          ? 'oleksandrai_update_$safeTag.apk'
          : kPreferredApkAssetName;
      savePath = '${tempDir.path}/$fileName';

      final existingFile = File(savePath);
      if (await existingFile.exists()) {
        await existingFile.delete();
      }

      await _dio.download(
        url,
        savePath,
        cancelToken: cancelToken,
        deleteOnError: true,
        options: Options(
          followRedirects: true,
          receiveTimeout: const Duration(minutes: 10),
          headers: const <String, String>{
            'User-Agent': 'OleksandrAi-Android',
          },
        ),
        onReceiveProgress: (received, total) {
          if (onProgress == null) return;
          final effectiveTotal = total > 0 ? total : (info.assetSize ?? -1);
          if (effectiveTotal > 0) {
            onProgress((received / effectiveTotal).clamp(0.0, 1.0));
          }
        },
      );

      onProgress?.call(1.0);
      final installed = await _updaterChannel.invokeMethod<bool>(
        'installApk',
        <String, dynamic>{'path': savePath},
      );
      if (installed == true) {
        return true;
      }
      return _openFallbackUrl(info.downloadUrl ?? info.htmlUrl);
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) {
        rethrow;
      }
      return _openFallbackUrl(info.downloadUrl ?? info.htmlUrl);
    } catch (_) {
      return _openFallbackUrl(info.downloadUrl ?? info.htmlUrl);
    }
  }

  Future<bool> openReleasePage(UpdateInfo info) {
    return _openFallbackUrl(
      (info.downloadUrl ?? '').trim().isNotEmpty
          ? info.downloadUrl!
          : info.htmlUrl,
    );
  }

  Future<bool> _openFallbackUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

class UpdateChannelController extends Notifier<UpdateChannel> {
  @override
  UpdateChannel build() {
    Future<void>.microtask(_hydrate);
    return UpdateChannel.public;
  }

  Future<void> _hydrate() async {
    final saved = await ref.read(updateServiceProvider).getSavedChannel();
    if (state != saved) {
      state = saved;
    }
  }

  Future<void> setChannel(UpdateChannel channel) async {
    state = channel;
    await ref.read(updateServiceProvider).setSavedChannel(channel);
  }
}

final updateServiceProvider = Provider<UpdateService>(
  (ref) => UpdateService(storage: ref.read(appStorageProvider)),
);

final updateChannelProvider =
    NotifierProvider<UpdateChannelController, UpdateChannel>(
  UpdateChannelController.new,
);

final latestUpdateInfoProvider = StateProvider<UpdateInfo?>((ref) => null);

Future<void> showUpdateAvailableSheet(
  BuildContext context,
  UpdateInfo info, {
  required String language,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _UpdateAvailableSheet(
      info: info,
      language: _normalizeLang(language),
    ),
  );
}

class _UpdateAvailableSheet extends ConsumerStatefulWidget {
  const _UpdateAvailableSheet({
    required this.info,
    required this.language,
  });

  final UpdateInfo info;
  final String language;

  @override
  ConsumerState<_UpdateAvailableSheet> createState() =>
      _UpdateAvailableSheetState();
}

class _UpdateAvailableSheetState extends ConsumerState<_UpdateAvailableSheet> {
  bool _downloading = false;
  double _progress = 0.0;
  String? _statusMessage;
  bool _failed = false;
  CancelToken? _cancelToken;

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  String _tr(String key) {
    final lang = widget.language;
    return switch (key) {
      'title' => switch (lang) {
          'uk' => 'Доступне оновлення OleksandrAi',
          'sk' => 'Dostupná aktualizácia OleksandrAi',
          _ => 'OleksandrAi Update Available',
        },
      'whats_new' => switch (lang) {
          'uk' => 'Що нового',
          'sk' => 'Čo je nové',
          _ => 'What\'s new',
        },
      'no_notes' => switch (lang) {
          'uk' => 'Покращення продуктивності та стабільності.',
          'sk' => 'Vylepšenia výkonu a stability.',
          _ => 'Performance and stability improvements.',
        },
      'update_now' => switch (lang) {
          'uk' => 'Оновити зараз',
          'sk' => 'Aktualizovať teraz',
          _ => 'Update now',
        },
      'later' => switch (lang) {
          'uk' => 'Пізніше',
          'sk' => 'Neskôr',
          _ => 'Later',
        },
      'downloading' => switch (lang) {
          'uk' => 'Завантаження APK...',
          'sk' => 'Sťahovanie APK...',
          _ => 'Downloading APK...',
        },
      'opened_installer' => switch (lang) {
          'uk' => 'Відкрито інсталятор Android.',
          'sk' => 'Inštalátor Android bol otvorený.',
          _ => 'Android installer opened.',
        },
      'install_fallback' => switch (lang) {
          'uk' => 'Не вдалося встановити напряму. Відкрито сторінку завантаження.',
          'sk' => 'Priama inštalácia zlyhala. Otvorila sa stránka sťahovania.',
          _ => 'Direct install failed. Opened download link in browser.',
        },
      'open_browser' => switch (lang) {
          'uk' => 'Відкрити в браузері',
          'sk' => 'Otvoriť v prehliadači',
          _ => 'Open in browser',
        },
      'prerelease' => 'BETA',
      'public' => 'PUBLIC',
      'no_apk' => switch (lang) {
          'uk' => 'APK ще не прикріплено — відкрийте реліз у браузері.',
          'sk' => 'APK ešte nie je priložené — otvorte vydanie v prehliadači.',
          _ => 'APK asset not attached yet — open release in browser.',
        },
      _ => key,
    };
  }

  Future<void> _startUpdate() async {
    if (_downloading) return;
    final token = CancelToken();
    setState(() {
      _downloading = true;
      _failed = false;
      _progress = 0.0;
      _statusMessage = _tr('downloading');
      _cancelToken = token;
    });

    try {
      final service = ref.read(updateServiceProvider);
      final ok = await service.downloadAndInstallUpdate(
        widget.info,
        cancelToken: token,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() => _progress = progress);
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _failed = !ok;
        _statusMessage =
            ok ? _tr('opened_installer') : _tr('install_fallback');
      });
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_tr('opened_installer'))),
        );
        Navigator.of(context).pop();
      }
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) {
        return;
      }
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _failed = true;
        _statusMessage = _tr('install_fallback');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF09090B) : Colors.white;
    final cardColor =
        isDark ? const Color(0xFF141417) : const Color(0xFFF4F4F5);
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final mutedColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
    final accent = widget.info.isPrerelease
        ? const Color(0xFFD97706)
        : const Color(0xFF16A34A);
    final dateText = widget.info.publishedAt != null
        ? _formatDate(widget.info.publishedAt!)
        : null;
    final notes = widget.info.releaseNotes.trim().isNotEmpty
        ? widget.info.releaseNotes.trim()
        : _tr('no_notes');

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.14),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: borderColor,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: OaIcons.icon(
                      OaIcons.update,
                      size: 22,
                      color: accent,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('title'),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              widget.info.isPrerelease
                                  ? _tr('prerelease')
                                  : _tr('public'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: accent,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                          Text(
                            widget.info.tagName.isNotEmpty
                                ? widget.info.tagName
                                : 'v${widget.info.displayVersion}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: mutedColor,
                            ),
                          ),
                          if (widget.info.formattedSize != null)
                            Text(
                              '• ${widget.info.formattedSize}',
                              style: TextStyle(fontSize: 12, color: mutedColor),
                            ),
                          if (dateText != null)
                            Text(
                              '• $dateText',
                              style: TextStyle(fontSize: 12, color: mutedColor),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              _tr('whats_new'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    notes,
                    style: const TextStyle(fontSize: 13.5, height: 1.45),
                  ),
                ),
              ),
            ),
            if (!widget.info.hasApkAsset) ...[
              const SizedBox(height: 10),
              Text(
                _tr('no_apk'),
                style: TextStyle(fontSize: 12.5, color: mutedColor),
              ),
            ],
            if (_downloading || _statusMessage != null) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _statusMessage ?? _tr('downloading'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _failed
                            ? Theme.of(context).colorScheme.error
                            : mutedColor,
                      ),
                    ),
                  ),
                  if (_downloading)
                    Text(
                      '${(_progress * 100).round()}%',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              if (_downloading) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: _progress > 0 ? _progress : null,
                    minHeight: 6,
                  ),
                ),
              ],
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      shape: const StadiumBorder(),
                      side: BorderSide(color: borderColor),
                    ),
                    onPressed: _downloading
                        ? () {
                            _cancelToken?.cancel();
                            Navigator.of(context).pop();
                          }
                        : () => Navigator.of(context).pop(),
                    child: Text(_tr('later')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: _downloading ? null : _startUpdate,
                    icon: OaIcons.icon(
                      OaIcons.update,
                      size: 18,
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                    label: Text(
                      widget.info.hasApkAsset
                          ? _tr('update_now')
                          : _tr('open_browser'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            if (widget.info.hasApkAsset && !_downloading) ...[
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: () =>
                    ref.read(updateServiceProvider).openReleasePage(widget.info),
                icon: OaIcons.icon(
                  OaIcons.linkExternal,
                  size: 15,
                  color: Theme.of(context).colorScheme.primary,
                ),
                label: Text(_tr('open_browser')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _normalizeLang(String language) {
  final normalized = language.trim().toLowerCase();
  return const {'uk', 'en', 'sk'}.contains(normalized) ? normalized : 'en';
}

String? _extractSemver(String raw) {
  final match = RegExp(r'(\d+\.\d+\.\d+)').firstMatch(raw);
  return match?.group(1);
}

List<int> _parseSemverParts(String raw) {
  final semver = _extractSemver(raw) ?? '0.0.0';
  final split = semver.split('.');
  return List<int>.generate(
    3,
    (index) => index < split.length ? (int.tryParse(split[index]) ?? 0) : 0,
  );
}

int _extractBuildNumber(String tagName, String releaseName) {
  final plusMatch = RegExp(r'\+(\d+)').firstMatch(tagName);
  if (plusMatch != null) {
    return int.tryParse(plusMatch.group(1)!) ?? 0;
  }
  final betaMatch =
      RegExp(r'-beta\.(\d+)', caseSensitive: false).firstMatch(tagName);
  if (betaMatch != null) {
    return int.tryParse(betaMatch.group(1)!) ?? 0;
  }
  final buildMatch =
      RegExp(r'build\s+(\d+)', caseSensitive: false).firstMatch(releaseName);
  if (buildMatch != null) {
    return int.tryParse(buildMatch.group(1)!) ?? 0;
  }
  final trailingDash = RegExp(r'-(\d+)$').firstMatch(tagName);
  if (trailingDash != null) {
    return int.tryParse(trailingDash.group(1)!) ?? 0;
  }
  return 0;
}

String _formatDate(DateTime dt) {
  final local = dt.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}
