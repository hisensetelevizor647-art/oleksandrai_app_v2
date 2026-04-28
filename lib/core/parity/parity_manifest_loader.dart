import 'dart:convert';

import 'package:flutter/services.dart';

import 'web_parity_manifest.dart';

const parityManifestAssetPath = 'assets/parity/web_parity_manifest.json';

Future<WebParityManifest> loadParityManifest({
  AssetBundle? bundle,
  String assetPath = parityManifestAssetPath,
}) async {
  final source = bundle ?? rootBundle;
  try {
    final raw = await source.loadString(assetPath);
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      return WebParityManifest.fromJson(decoded);
    }
    if (decoded is Map) {
      return WebParityManifest.fromJson(decoded.cast<String, dynamic>());
    }
  } catch (_) {
    // Fallback below keeps app bootstrappable even if manifest is missing.
  }
  return WebParityManifest.fallback();
}
