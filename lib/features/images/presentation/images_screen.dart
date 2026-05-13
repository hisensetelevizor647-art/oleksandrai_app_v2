import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../shared/models/image_history_record.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';

class ImagesScreen extends ConsumerStatefulWidget {
  const ImagesScreen({super.key});

  @override
  ConsumerState<ImagesScreen> createState() => _ImagesScreenState();
}

class _ImagesScreenState extends ConsumerState<ImagesScreen> {
  final promptController = TextEditingController();
  final imagePicker = ImagePicker();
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
                leading: const Icon(Icons.photo_camera_outlined),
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
                leading: const Icon(Icons.cameraswitch_outlined),
                title: const Text('Switch camera'),
                onTap: () =>
                    Navigator.of(context).pop(_AttachmentAction.switchCamera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Gallery'),
                onTap: () =>
                    Navigator.of(context).pop(_AttachmentAction.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.folder_outlined),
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
            ? Uint8List.fromList(bytes)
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
    promptController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final imageMode = ref.watch(selectedImageModelProvider);
    final imageModeOptions = ref.watch(imageModeOptionsProvider);
    final safeImageMode = imageModeOptions.contains(imageMode)
        ? imageMode
        : imageModeOptions.first;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              TextField(
                controller: promptController,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Describe image you want to generate...',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: selectedAspect,
                      decoration: const InputDecoration(labelText: 'Aspect'),
                      items: const [
                        DropdownMenuItem(value: '1:1', child: Text('1:1')),
                        DropdownMenuItem(value: '16:9', child: Text('16:9')),
                        DropdownMenuItem(value: '9:16', child: Text('9:16')),
                        DropdownMenuItem(value: '4:3', child: Text('4:3')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => selectedAspect = value);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('image-model-$safeImageMode'),
                      initialValue: safeImageMode,
                      decoration: const InputDecoration(labelText: 'Model'),
                      items: imageModeOptions
                          .map(
                            (mode) => DropdownMenuItem(
                              value: mode,
                              child: Text(mode),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        ref.read(selectedImageModelProvider.notifier).state =
                            value;
                        ref.read(parityStorageProvider).setImageMode(value);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: selectedStyle.isEmpty
                          ? null
                          : selectedStyle,
                      decoration: const InputDecoration(labelText: 'Style'),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Default'),
                        ),
                        ...styles.map(
                          (style) => DropdownMenuItem(
                            value: style,
                            child: Text(style),
                          ),
                        ),
                      ],
                      onChanged: (value) => setState(() {
                        selectedStyle = value ?? '';
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: selectedRotation,
                decoration: const InputDecoration(labelText: 'Rotation'),
                items: const [
                  DropdownMenuItem(value: '0 deg', child: Text('0 deg')),
                  DropdownMenuItem(value: '90 deg', child: Text('90 deg')),
                  DropdownMenuItem(value: '180 deg', child: Text('180 deg')),
                  DropdownMenuItem(value: '270 deg', child: Text('270 deg')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => selectedRotation = value);
                  }
                },
              ),
              if (attachments.isNotEmpty) ...[
                const SizedBox(height: 8),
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
                              ? Icons.image_outlined
                              : Icons.attach_file_rounded,
                          size: 16,
                        ),
                        onDeleted: () {
                          final next = [...attachments]..removeAt(index);
                          setState(() => attachments = next);
                        },
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
                    onPressed: _openAttachmentPicker,
                    icon: const Icon(Icons.add_rounded),
                  ),
                  IconButton(
                    onPressed: () => context.push('/voice'),
                    icon: const Icon(Icons.graphic_eq_rounded),
                  ),
                  const Spacer(),
                  if (loading)
                    IconButton.filled(
                      onPressed: _stopGeneration,
                      icon: const Icon(Icons.stop_rounded),
                    )
                  else
                    IconButton.filled(
                      onPressed: _generate,
                      icon: const Icon(Icons.send_rounded),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: history.isEmpty
              ? const Center(child: Text('No generated images yet.'))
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
                              icon: const Icon(Icons.download_rounded),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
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
              icon: const Icon(Icons.close_rounded),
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
                      Icons.broken_image_outlined,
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
                          icon: const Icon(Icons.download_rounded),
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
          errorWidget ?? const Center(child: Icon(Icons.broken_image_outlined)),
    );
  }
}
