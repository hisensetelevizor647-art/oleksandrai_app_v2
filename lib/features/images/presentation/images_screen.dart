import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/enums/app_mode.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../shared/models/image_history_record.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/widgets/model_picker_sheet.dart';
import '../../../shared/widgets/oa_icons.dart';

class ImagesScreen extends ConsumerStatefulWidget {
  const ImagesScreen({super.key});

  @override
  ConsumerState<ImagesScreen> createState() => _ImagesScreenState();
}

class _ImagesScreenState extends ConsumerState<ImagesScreen> {
  final promptController = TextEditingController();
  final imagePicker = ImagePicker();
  final speech = SpeechToText();
  final uuid = const Uuid();

  final styles = const [
    'sketch',
    'festive',
    'dramatic',
    'plush',
    'bobblehead',
    'doll',
  ];

  String selectedStyle = '';
  String selectedAspect = '1:1';
  String selectedRotation = '0 deg';
  CameraDevice preferredCamera = CameraDevice.rear;
  bool loading = false;
  bool stopRequested = false;
  bool promptMicListening = false;
  int promptMicSeconds = 0;
  Timer? promptMicTimer;
  String promptMicBaseInput = '';

  List<_AttachedAsset> attachments = const [];
  List<ImageHistoryRecord> history = const [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final storage = ref.read(appStorageProvider);
    final raw = await storage.getString(WebStorageKeys.imageHistory);
    if (raw == null || raw.isEmpty) {
      return;
    }

    final decoded = jsonDecode(raw);
    if (decoded is List) {
      setState(() {
        history = decoded.map(ImageHistoryRecord.fromDynamic).toList();
      });
    }
  }

  Future<void> _persistHistory() async {
    final storage = ref.read(appStorageProvider);
    await storage.setString(
      WebStorageKeys.imageHistory,
      jsonEncode(history.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> _openAttachmentPicker() async {
    if (loading) {
      return;
    }
    final selected = await showModalBottomSheet<_AttachmentAction>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: OaIcons.icon(OaIcons.camera, size: 20, color: Theme.of(context).colorScheme.onSurface),
                title: const Text('Take photo'),
                subtitle: Text(
                  preferredCamera == CameraDevice.rear
                      ? 'Rear camera'
                      : 'Front camera',
                ),
                onTap: () =>
                    Navigator.of(context).pop(_AttachmentAction.camera),
              ),
              ListTile(
                leading: const Icon(Icons.cameraswitch_rounded),
                title: const Text('Switch camera'),
                onTap: () =>
                    Navigator.of(context).pop(_AttachmentAction.switchCamera),
              ),
              ListTile(
                leading: OaIcons.icon(OaIcons.gallery, size: 20, color: Theme.of(context).colorScheme.onSurface),
                title: const Text('Gallery'),
                onTap: () =>
                    Navigator.of(context).pop(_AttachmentAction.gallery),
              ),
              ListTile(
                leading: OaIcons.icon(OaIcons.folder, size: 20, color: Theme.of(context).colorScheme.onSurface),
                title: const Text('Files'),
                onTap: () => Navigator.of(context).pop(_AttachmentAction.files),
              ),
            ],
          ),
        );
      },
    );

    switch (selected) {
      case _AttachmentAction.camera:
        await _takePhoto();
        break;
      case _AttachmentAction.switchCamera:
        setState(() {
          preferredCamera = preferredCamera == CameraDevice.rear
              ? CameraDevice.front
              : CameraDevice.rear;
        });
        break;
      case _AttachmentAction.gallery:
        await _pickGallery();
        break;
      case _AttachmentAction.files:
        await _pickFiles();
        break;
      case null:
        break;
    }
  }

  Future<void> _takePhoto() async {
    final result = await imagePicker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: preferredCamera,
    );
    if (result == null) {
      return;
    }
    final bytes = await result.readAsBytes();
    setState(() {
      attachments = [
        ...attachments,
        _AttachedAsset(name: result.name, bytes: bytes, isImage: true),
      ];
    });
  }

  Future<void> _pickGallery() async {
    final result = await imagePicker.pickImage(source: ImageSource.gallery);
    if (result == null) {
      return;
    }
    final bytes = await result.readAsBytes();
    setState(() {
      attachments = [
        ...attachments,
        _AttachedAsset(name: result.name, bytes: bytes, isImage: true),
      ];
    });
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
    );
    if (result == null) {
      return;
    }

    final next = <_AttachedAsset>[];
    for (final file in result.files) {
      List<int>? bytes = file.bytes;
      if (bytes == null && file.path != null) {
        try {
          bytes = await File(file.path!).readAsBytes();
        } catch (_) {
          bytes = null;
        }
      }
      if (bytes == null || bytes.isEmpty) {
        continue;
      }
      final ext = (file.extension ?? '').toLowerCase();
      final isImage =
          ext == 'png' || ext == 'jpg' || ext == 'jpeg' || ext == 'webp';
      next.add(_AttachedAsset(name: file.name, bytes: bytes, isImage: isImage));
    }
    if (next.isNotEmpty) {
      setState(() => attachments = [...attachments, ...next]);
    }
  }

  Future<void> _generate() async {
    final prompt = promptController.text.trim();
    if (prompt.isEmpty || loading) {
      return;
    }

    setState(() {
      loading = true;
      stopRequested = false;
    });

    try {
      final profiles = ref.read(modelProfilesProvider);
      final profile = AiModelProfile.byId(
        ref.read(selectedModelProvider),
        profiles: profiles,
      );
      final options = ref.read(imageModeOptionsProvider);
      final imageModel = options.contains(ref.read(selectedImageModelProvider))
          ? ref.read(selectedImageModelProvider)
          : options.first;
      final styleHint = selectedStyle.isEmpty ? '' : '\nStyle: $selectedStyle';
      final rotationHint = '\nRotation: $selectedRotation';

      final attachmentHint = attachments.isEmpty
          ? ''
          : '\n\nReference attachments:\n${attachments.map((e) => e.name).join('\n')}';
      final url = await ref
          .read(aiProviderClientProvider)
          .generateImage(
            prompt: '$prompt$styleHint$rotationHint$attachmentHint',
            imageModel: imageModel,
            style: selectedStyle,
            aspectRatio: selectedAspect,
            profile: profile,
          );
      final normalizedImage = _normalizeImageSource(url);
      if (normalizedImage.isEmpty) {
        throw Exception('Empty image payload from provider');
      }

      if (stopRequested) {
        return;
      }

      final record = ImageHistoryRecord(
        id: uuid.v4(),
        url: normalizedImage,
        prompt: prompt,
        createdAt: DateTime.now(),
        sourceRoute: '/images',
      );
      setState(() {
        history = [record, ...history].take(80).toList();
        attachments = const [];
      });
      await _persistHistory();
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Image generation failed: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> _togglePromptMic() async {
    if (promptMicListening) {
      await speech.stop();
      promptMicTimer?.cancel();
      if (mounted) {
        setState(() => promptMicListening = false);
      }
      return;
    }

    final permission = await Permission.microphone.request();
    if (!permission.isGranted) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Microphone permission is required.')),
      );
      return;
    }

    final available = await speech.initialize(
      onStatus: (status) {
        if (!mounted) {
          return;
        }
        if (status == 'done' || status == 'notListening') {
          promptMicTimer?.cancel();
          setState(() => promptMicListening = false);
        }
      },
      onError: (_) {
        if (mounted && promptMicListening) {
          promptMicTimer?.cancel();
          setState(() => promptMicListening = false);
        }
      },
    );
    if (!available) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Speech recognition is unavailable.')),
      );
      return;
    }

    if (!mounted) {
      return;
    }
    setState(() {
      promptMicListening = true;
      promptMicSeconds = 0;
      promptMicBaseInput = promptController.text.trim();
    });
    promptMicTimer?.cancel();
    promptMicTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && promptMicListening) {
        setState(() => promptMicSeconds += 1);
      }
    });

    speech.listen(
      localeId: 'uk_UA',
      listenOptions: SpeechListenOptions(listenMode: ListenMode.dictation),
      onResult: (result) {
        if (!mounted) {
          return;
        }
        final recognized = result.recognizedWords.trim();
        if (recognized.isNotEmpty) {
          promptController.text = promptMicBaseInput.isEmpty
              ? recognized
              : '${promptMicBaseInput.trim()} $recognized';
          promptController.selection = TextSelection.collapsed(
            offset: promptController.text.length,
          );
        }
        if (result.finalResult) {
          promptMicTimer?.cancel();
          setState(() => promptMicListening = false);
        }
      },
      onSoundLevelChange: (_) {},
    );
  }

  void _stopGeneration() {
    setState(() {
      stopRequested = true;
      loading = false;
    });
  }

  Future<void> _saveImageToDevice(ImageHistoryRecord record) async {
    try {
      late final List<int> bytes;
      var extension = 'png';
      if (_isDataImage(record.url)) {
        final decoded = _decodeDataImage(record.url);
        if (decoded == null) {
          throw Exception('Invalid data image payload');
        }
        bytes = decoded.bytes;
        extension = decoded.extension;
      } else {
        final response = await ref
            .read(retryingHttpClientProvider)
            .dio
            .get<dynamic>(
              record.url,
              options: Options(responseType: ResponseType.bytes),
            );
        final statusCode = response.statusCode ?? 500;
        if (statusCode < 200 || statusCode >= 300) {
          throw Exception('HTTP $statusCode');
        }
        final raw = response.data;
        if (raw is! List<int> || raw.isEmpty) {
          throw Exception('Invalid image payload');
        }
        bytes = raw;
        extension = _resolveExtensionFromResponse(
          imageUrl: record.url,
          contentType: response.headers.value('content-type') ?? '',
        );
      }
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Save image',
        fileName: 'oleksandrai_${record.id}.$extension',
        type: FileType.custom,
        allowedExtensions: [extension],
        bytes: (Platform.isAndroid || Platform.isIOS)
            ? base64Decode(base64Encode(bytes)) as dynamic
            : null,
      );
      if (path == null) {
        return;
      }
      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(path).writeAsBytes(bytes);
      }
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Saved to $path')));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Save failed: $error')));
    }
  }

  Future<void> _openImageFullscreen(ImageHistoryRecord record) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _ImageFullscreenDialog(
        record: record,
        onSave: () => _saveImageToDevice(record),
        onImprove: (notes) async {
          final improved = await ref
              .read(aiProviderClientProvider)
              .generateImage(
                prompt:
                    'Improve this image based on selected areas and notes.\nOriginal prompt: ${record.prompt}\nNotes: $notes',
                imageModel: ref.read(selectedImageModelProvider),
                style: selectedStyle,
                aspectRatio: selectedAspect,
              );
          final updated = ImageHistoryRecord(
            id: uuid.v4(),
            url: improved,
            prompt: '${record.prompt}\n[improved] $notes',
            createdAt: DateTime.now(),
            sourceRoute: '/images',
          );
          setState(() {
            history = [updated, ...history].take(80).toList();
          });
          await _persistHistory();
        },
      ),
    );
  }

  String _normalizeImageSource(String rawValue) {
    final trimmed = rawValue.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    if (_isDataImage(trimmed) ||
        trimmed.startsWith('http://') ||
        trimmed.startsWith('https://')) {
      return trimmed;
    }

    final markdown = RegExp(r'!\[[^\]]*\]\(([^)]+)\)').firstMatch(trimmed);
    final markdownUrl = markdown?.group(1)?.trim() ?? '';
    if (markdownUrl.startsWith('http://') ||
        markdownUrl.startsWith('https://')) {
      return markdownUrl;
    }

    final compact = trimmed.replaceAll(RegExp(r'\s+'), '');
    if (_looksLikeBase64(compact)) {
      return 'data:image/png;base64,$compact';
    }
    return '';
  }

  bool _isDataImage(String value) {
    return value.startsWith('data:image/');
  }

  bool _looksLikeBase64(String value) {
    if (value.length < 64 || value.length % 4 != 0) {
      return false;
    }
    return RegExp(r'^[A-Za-z0-9+/=]+$').hasMatch(value);
  }

  _DecodedDataImage? _decodeDataImage(String source) {
    final match = RegExp(
      r'^data:image/([a-zA-Z0-9.+-]+);base64,(.+)$',
    ).firstMatch(source.trim());
    if (match == null) {
      return null;
    }
    final ext = (match.group(1) ?? 'png').toLowerCase();
    final payload = (match.group(2) ?? '').replaceAll(RegExp(r'\s+'), '');
    if (payload.isEmpty) {
      return null;
    }
    try {
      final bytes = base64Decode(payload);
      final normalized = ext == 'jpeg' ? 'jpg' : ext;
      return _DecodedDataImage(bytes: bytes, extension: normalized);
    } catch (_) {
      return null;
    }
  }

  String _resolveExtensionFromResponse({
    required String imageUrl,
    required String contentType,
  }) {
    final lowerUrl = imageUrl.toLowerCase();
    const known = <String>['png', 'jpg', 'jpeg', 'webp', 'gif'];
    for (final ext in known) {
      if (lowerUrl.endsWith('.$ext') ||
          lowerUrl.contains('.$ext?') ||
          lowerUrl.contains('.$ext#')) {
        return ext == 'jpeg' ? 'jpg' : ext;
      }
    }

    final lowerType = contentType.toLowerCase();
    if (lowerType.contains('png')) {
      return 'png';
    }
    if (lowerType.contains('jpeg') || lowerType.contains('jpg')) {
      return 'jpg';
    }
    if (lowerType.contains('webp')) {
      return 'webp';
    }
    if (lowerType.contains('gif')) {
      return 'gif';
    }
    return 'png';
  }

  @override
  void dispose() {
    promptMicTimer?.cancel();
    unawaited(speech.stop());
    promptController.dispose();
    super.dispose();
  }

  void _resetStudio() {
    stopRequested = true;
    promptMicTimer?.cancel();
    unawaited(speech.stop());
    promptController.clear();
    if (!mounted) {
      return;
    }
    setState(() {
      selectedStyle = '';
      selectedAspect = '1:1';
      selectedRotation = '0 deg';
      attachments = const [];
      loading = false;
      promptMicListening = false;
      promptMicSeconds = 0;
      promptMicBaseInput = '';
    });
  }

  Future<void> _openPromptEditor() async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog.fullscreen(
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Prompt editor'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ],
            ),
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  controller: promptController,
                  minLines: 14,
                  maxLines: null,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Write your image prompt...',
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(imageStudioResetCounterProvider, (previous, next) {
      if (previous != null && previous != next) {
        _resetStudio();
      }
    });
    final imageMode = ref.watch(selectedImageModelProvider);
    final imageModeOptions = ref.watch(imageModeOptionsProvider);
    final safeImageMode = imageModeOptions.contains(imageMode)
        ? imageMode
        : imageModeOptions.first;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;

    return ColoredBox(
      color: pageBg,
      child: Column(
        children: [
          Container(
            color: pageBg,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                const Text(
                  'Photo Studio',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    ModelPickerSheet.show(
                      context,
                      selectedId: safeImageMode,
                      profiles: ref.read(modelProfilesProvider),
                      language: ref.read(appLanguageProvider),
                      mode: AppMode.images,
                      onSelected: (picked) {
                        ref.read(selectedImageModelProvider.notifier).state = picked;
                        ref.read(parityStorageProvider).setImageMode(picked);
                      },
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OaIcons.icon(
                          OaIcons.photoStudio,
                          size: 13,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          safeImageMode.toLowerCase().contains('pro') ? 'Image Pro' : 'Image Fast',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 3),
                        OaIcons.icon(
                          OaIcons.chevronDown,
                          size: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06)),
          Expanded(
            child: history.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipOval(
                          child: Image.asset(
                            'assets/branding/logo_square.png',
                            width: 58,
                            height: 58,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text('Photo Studio', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 6),
                        const Text('Describe an image to generate.'),
                      ],
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: history.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1,
                    ),
                    itemBuilder: (context, index) {
                      final record = history[index];
                      return Card(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            InkWell(
                              onTap: () => _openImageFullscreen(record),
                              child: _SmartImage(source: record.url),
                            ),
                            Positioned(
                              right: 6,
                              top: 6,
                              child: IconButton.filledTonal(
                                onPressed: () => _saveImageToDevice(record),
                                icon: OaIcons.icon(OaIcons.export, size: 19, color: Theme.of(context).colorScheme.onSecondaryContainer),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          Container(
            color: pageBg,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: _ImagePromptPanel(
                  controller: promptController,
                  attachments: attachments,
                  selectedAspect: selectedAspect,
                  selectedStyle: selectedStyle,
                  selectedRotation: selectedRotation,
                  selectedModel: safeImageMode,
                  styles: styles,
                  models: imageModeOptions,
                  loading: loading,
                  micListening: promptMicListening,
                  micSeconds: promptMicSeconds,
                  onAttach: _openAttachmentPicker,
                  onRemoveAttachment: (index) {
                    final next = [...attachments]..removeAt(index);
                    setState(() => attachments = next);
                  },
                  onAspect: (value) => setState(() => selectedAspect = value),
                  onStyle: (value) => setState(() => selectedStyle = value),
                  onRotation: (value) => setState(() => selectedRotation = value),
                  onModel: (value) {
                    ref.read(selectedImageModelProvider.notifier).state = value;
                    ref.read(parityStorageProvider).setImageMode(value);
                  },
                  onExpandPrompt: _openPromptEditor,
                  onMic: _togglePromptMic,
                  onGenerate: _generate,
                  onStop: _stopGeneration,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageFullscreenDialog extends StatefulWidget {
  const _ImageFullscreenDialog({
    required this.record,
    required this.onSave,
    required this.onImprove,
  });

  final ImageHistoryRecord record;
  final Future<void> Function() onSave;
  final Future<void> Function(String notes) onImprove;

  @override
  State<_ImageFullscreenDialog> createState() => _ImageFullscreenDialogState();
}

class _ImageFullscreenDialogState extends State<_ImageFullscreenDialog> {
  final notesController = TextEditingController();
  bool improving = false;

  @override
  void dispose() {
    notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Image Viewer'),
          actions: [
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: OaIcons.icon(OaIcons.close, size: 20, color: Theme.of(context).colorScheme.onSurface),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                child: Center(
                  child: _SmartImage(
                    source: widget.record.url,
                    fit: BoxFit.contain,
                    errorWidget: const Icon(
                      Icons.broken_image_rounded,
                      size: 44,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: notesController,
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Mark areas and describe what to improve...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: widget.onSave,
                          icon: OaIcons.icon(OaIcons.export, size: 18, color: Theme.of(context).colorScheme.primary),
                          label: const Text('Save to device'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: improving
                              ? null
                              : () async {
                                  setState(() => improving = true);
                                  try {
                                    await widget.onImprove(
                                      notesController.text.trim(),
                                    );
                                  } finally {
                                    if (mounted) {
                                      setState(() => improving = false);
                                    }
                                  }
                                },
                          icon: improving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.auto_fix_high_rounded),
                          label: const Text('Improve'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttachedAsset {
  const _AttachedAsset({
    required this.name,
    required this.bytes,
    required this.isImage,
  });

  final String name;
  final List<int> bytes;
  final bool isImage;
}

enum _AttachmentAction { camera, switchCamera, gallery, files }

class _DecodedDataImage {
  const _DecodedDataImage({required this.bytes, required this.extension});

  final List<int> bytes;
  final String extension;
}

class _ImagePromptPanel extends StatelessWidget {
  const _ImagePromptPanel({
    required this.controller,
    required this.attachments,
    required this.selectedAspect,
    required this.selectedStyle,
    required this.selectedRotation,
    required this.selectedModel,
    required this.styles,
    required this.models,
    required this.loading,
    required this.micListening,
    required this.micSeconds,
    required this.onAttach,
    required this.onRemoveAttachment,
    required this.onAspect,
    required this.onStyle,
    required this.onRotation,
    required this.onModel,
    required this.onExpandPrompt,
    required this.onMic,
    required this.onGenerate,
    required this.onStop,
  });

  final TextEditingController controller;
  final List<_AttachedAsset> attachments;
  final String selectedAspect;
  final String selectedStyle;
  final String selectedRotation;
  final String selectedModel;
  final List<String> styles;
  final List<String> models;
  final bool loading;
  final bool micListening;
  final int micSeconds;
  final Future<void> Function() onAttach;
  final ValueChanged<int> onRemoveAttachment;
  final ValueChanged<String> onAspect;
  final ValueChanged<String> onStyle;
  final ValueChanged<String> onRotation;
  final ValueChanged<String> onModel;
  final Future<void> Function() onExpandPrompt;
  final Future<void> Function() onMic;
  final Future<void> Function() onGenerate;
  final void Function() onStop;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final maxLines = _promptMaxLines(context, value.text);
        final showFullscreen = value.text.trim().length > 300;

        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF18181B) : const Color(0xFFF7F7F9),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.06),
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showFullscreen)
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Open full-screen editor',
                    onPressed: onExpandPrompt,
                    icon: const Icon(
                      CupertinoIcons.arrow_up_left_arrow_down_right,
                    ),
                  ),
                ),
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.bottomCenter,
                child: TextField(
                  controller: controller,
                  minLines: 1,
                  maxLines: maxLines,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    hintText: 'Describe image you want to generate...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (attachments.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 42,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: attachments.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final item = attachments[index];
                      return InputChip(
                        label: Text(item.name),
                        avatar: Icon(
                          item.isImage
                              ? CupertinoIcons.photo
                              : CupertinoIcons.paperclip,
                          size: 16,
                        ),
                        onDeleted: () => onRemoveAttachment(index),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _ImageOptionChip(
                      icon: CupertinoIcons.sparkles,
                      label: selectedModel.toLowerCase().contains('pro')
                          ? 'Image Pro'
                          : 'Image Fast',
                      onTap: () => _pickOption(
                        context: context,
                        title: 'Image model',
                        values: const ['fast', 'pro'],
                        current: selectedModel.toLowerCase().contains('pro') ? 'pro' : 'fast',
                        onPick: onModel,
                      ),
                    ),
                    for (final ratio in const ['1:1', '16:9', '9:16', '4:3', '3:4'])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(ratio, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          selected: selectedAspect == ratio,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => onAspect(ratio),
                        ),
                      ),
                    _ImageOptionChip(
                      icon: CupertinoIcons.paintbrush,
                      label: selectedStyle.isEmpty ? 'Default' : selectedStyle,
                      onTap: () => _pickOption(
                        context: context,
                        title: 'Style',
                        values: ['', ...styles],
                        current: selectedStyle,
                        onPick: onStyle,
                        emptyLabel: 'Default',
                      ),
                    ),
                    _ImageOptionChip(
                      icon: CupertinoIcons.rotate_right,
                      label: selectedRotation,
                      onTap: () => _pickOption(
                        context: context,
                        title: 'Rotation',
                        values: const ['0 deg', '90 deg', '180 deg', '270 deg'],
                        current: selectedRotation,
                        onPick: onRotation,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Прикріпити',
                    onPressed: loading ? null : onAttach,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                    icon: OaIcons.icon(OaIcons.plus, size: 22, color: scheme.primary),
                  ),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: micListening
                          ? (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF27272A)
                              : const Color(0xFF18181B))
                          : (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF27272A)
                              : const Color(0xFFE4E4E7)),
                      shape: BoxShape.circle,
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: loading ? null : onMic,
                        child: Tooltip(
                          message: micListening ? 'Зупинити мікрофон' : 'Мікрофон',
                          child: Center(
                            child: OaIcons.icon(
                              micListening ? OaIcons.stop : OaIcons.mic,
                              size: 20,
                              color: micListening
                                  ? Colors.white
                                  : (Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white
                                      : const Color(0xFF18181B)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (micListening)
                    Padding(
                      padding: const EdgeInsets.only(left: 6, right: 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (Theme.of(context).brightness == Brightness.dark
                                  ? const Color(0xFF27272A)
                                  : const Color(0xFF18181B))
                              .withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? Colors.white70
                                : const Color(0xFF18181B),
                          ),
                        ),
                        child: Text(
                          '${micSeconds}s',
                          style: TextStyle(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? Colors.white
                                : const Color(0xFF18181B),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  const Spacer(),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: loading
                          ? (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF27272A)
                              : const Color(0xFF18181B))
                          : (scheme.primary.value != 0xFF000000 && scheme.primary.value != 0xFFFFFFFF
                              ? scheme.primary
                              : (Theme.of(context).brightness == Brightness.dark
                                  ? Colors.white
                                  : const Color(0xFF18181B))),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: loading ? onStop : onGenerate,
                        child: Tooltip(
                          message: loading ? 'Зупинити' : 'Згенерувати',
                          child: Center(
                            child: OaIcons.icon(
                              loading ? OaIcons.stop : OaIcons.send,
                              size: 20,
                              color: loading
                                  ? Colors.white
                                  : (scheme.primary.value != 0xFF000000 && scheme.primary.value != 0xFFFFFFFF
                                      ? scheme.onPrimary
                                      : (Theme.of(context).brightness == Brightness.dark
                                          ? Colors.black
                                          : Colors.white)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  static Future<void> _pickOption({
    required BuildContext context,
    required String title,
    required List<String> values,
    required String current,
    required ValueChanged<String> onPick,
    String emptyLabel = '',
  }) async {
    final value = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(title)),
            ...values.map(
              (item) => ListTile(
                leading: OaIcons.icon(
                  item == current ? OaIcons.check : OaIcons.spark,
                  size: 18,
                  color: item == current
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                title: Text(item.isEmpty ? emptyLabel : item),
                onTap: () => Navigator.of(context).pop(item),
              ),
            ),
          ],
        ),
      ),
    );
    if (value != null) {
      onPick(value);
    }
  }
}

int _promptMaxLines(BuildContext context, String value) {
  final maxAllowed = ((MediaQuery.sizeOf(context).height * .5) / 24)
      .floor()
      .clamp(1, 22)
      .toInt();
  final calculated = 1 + (value.trim().length ~/ 64);
  if (calculated < 1) {
    return 1;
  }
  if (calculated > maxAllowed) {
    return maxAllowed;
  }
  return calculated;
}

class _ImageOptionChip extends StatelessWidget {
  const _ImageOptionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final void Function() onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(
        avatar: Icon(icon, size: 16),
        label: Text(label),
        onPressed: onTap,
      ),
    );
  }
}

class _SmartImage extends StatelessWidget {
  const _SmartImage({
    required this.source,
    this.fit = BoxFit.cover,
    this.errorWidget,
  });

  final String source;
  final BoxFit fit;
  final Widget? errorWidget;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      source,
      fit: fit,
      errorBuilder: (context, error, stackTrace) =>
          errorWidget ?? const Center(child: Icon(Icons.broken_image_rounded)),
    );
  }
}
