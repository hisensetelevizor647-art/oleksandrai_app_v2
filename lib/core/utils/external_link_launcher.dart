import 'package:url_launcher/url_launcher_string.dart';

Future<void> openExternalLink(String rawUrl) async {
  final safeUrl = rawUrl.trim();
  if (safeUrl.isEmpty) {
    throw Exception('Invalid URL');
  }
  var opened = await launchUrlString(
    safeUrl,
    mode: LaunchMode.inAppBrowserView,
  );
  if (!opened) {
    opened = await launchUrlString(
      safeUrl,
      mode: LaunchMode.externalApplication,
    );
  }
  if (!opened) {
    throw Exception('Unable to open in-app browser');
  }
}
