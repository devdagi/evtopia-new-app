import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../screens/in_app_web_screen.dart';

/// Schemes allowed for in-app / external link launching.
const Set<String> kAllowedUrlSchemes = {
  'https',
  'http',
  'tel',
  'mailto',
};

/// Returns true when [uri] uses an allowlisted scheme.
bool isAllowedUri(Uri? uri) {
  if (uri == null) return false;
  final scheme = uri.scheme.toLowerCase();
  return kAllowedUrlSchemes.contains(scheme);
}

/// Parses [url] and returns a [Uri] only if the scheme is allowlisted.
Uri? parseAllowedUrl(String? url) {
  if (url == null || url.trim().isEmpty) return null;
  final uri = Uri.tryParse(url.trim());
  return isAllowedUri(uri) ? uri : null;
}

/// Launches [url] only for allowlisted schemes. Returns whether launch succeeded.
Future<bool> launchAllowedUrl(
  String url, {
  LaunchMode mode = LaunchMode.externalApplication,
}) async {
  final uri = parseAllowedUrl(url);
  if (uri == null) return false;
  if (!await canLaunchUrl(uri)) return false;
  return launchUrl(uri, mode: mode);
}

/// Same as [launchAllowedUrl] for an already-parsed [Uri].
Future<bool> launchAllowedUri(
  Uri uri, {
  LaunchMode mode = LaunchMode.externalApplication,
}) async {
  if (!isAllowedUri(uri)) return false;
  if (!await canLaunchUrl(uri)) return false;
  return launchUrl(uri, mode: mode);
}

/// Opens web links inside the app; phone/email links still use the system handler.
Future<bool> openLinkInApp(
  BuildContext context,
  String url, {
  String? title,
  bool exitOnBack = false,
}) async {
  final uri = parseAllowedUrl(url);
  if (uri == null) return false;

  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'http' || scheme == 'https') {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => InAppWebScreen(
          url: uri.toString(),
          title: title,
          exitOnBack: exitOnBack,
        ),
      ),
    );
    return true;
  }

  return launchAllowedUri(uri);
}
