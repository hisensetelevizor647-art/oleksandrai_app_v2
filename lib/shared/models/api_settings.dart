import '../../core/constants/api_defaults.dart';
import '../../core/parity/web_parity_manifest.dart';

class ApiSettings {
  const ApiSettings({required this.keys, required this.endpoints});

  final Map<String, String> keys;
  final Map<String, String> endpoints;

  factory ApiSettings.defaults() {
    return const ApiSettings(
      keys: ApiDefaults.keys,
      endpoints: ApiDefaults.endpoints,
    );
  }

  factory ApiSettings.fromManifest(WebParityManifest manifest) {
    final defaults = ApiSettings.defaults();
    final mergedKeys = <String, String>{
      ...defaults.keys,
      ...manifest.providers.keys,
    };
    final mergedEndpoints = <String, String>{
      ...defaults.endpoints,
      ...manifest.endpoints,
    };
    return ApiSettings(keys: mergedKeys, endpoints: mergedEndpoints);
  }

  ApiSettings copyWith({
    Map<String, String>? keys,
    Map<String, String>? endpoints,
  }) {
    return ApiSettings(
      keys: keys ?? this.keys,
      endpoints: endpoints ?? this.endpoints,
    );
  }
}
