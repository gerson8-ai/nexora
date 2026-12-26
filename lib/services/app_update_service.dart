import 'dart:io';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseNotes,
    required this.downloadUrl,
  });

  final String currentVersion;
  final String latestVersion;
  final String releaseNotes;
  final Uri downloadUrl;
}

class AppUpdateService {
  const AppUpdateService();

  static const repository = 'gerson8-ai/nexora';
  static const skippedVersionKey = 'nexora.skippedAppVersion';
  static const _apiUrl =
      'https://api.github.com/repos/$repository/releases/latest';

  Future<String> installedVersion() async =>
      (await PackageInfo.fromPlatform()).version;

  Future<AppUpdateInfo?> checkForUpdate() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final response = await http
        .get(
          Uri.parse(_apiUrl),
          headers: const {
            'Accept': 'application/vnd.github+json',
            'X-GitHub-Api-Version': '2022-11-28',
          },
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('GitHub returned HTTP ${response.statusCode}.');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('GitHub returned invalid release data.');
    }
    final tag = decoded['tag_name'] as String? ?? '';
    final latest = _normalizeVersion(tag);
    final current = _normalizeVersion(packageInfo.version);
    if (latest.isEmpty || !_isNewer(latest, current)) return null;

    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(skippedVersionKey) == latest) return null;

    final assets = decoded['assets'];
    final assetUrl = _platformAsset(assets);
    final pageUrl =
        decoded['html_url'] as String? ??
        'https://github.com/$repository/releases/latest';
    return AppUpdateInfo(
      currentVersion: packageInfo.version,
      latestVersion: latest,
      releaseNotes: decoded['body'] as String? ?? '',
      downloadUrl: Uri.tryParse(assetUrl ?? pageUrl) ?? Uri.parse(pageUrl),
    );
  }

  Future<void> skipVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(skippedVersionKey, _normalizeVersion(version));
  }

  String? _platformAsset(Object? assets) {
    if (assets is! List) return null;
    final namesAndUrls = assets.whereType<Map<String, dynamic>>().map(
      (asset) => (
        (asset['name'] as String? ?? '').toLowerCase(),
        asset['browser_download_url'] as String? ?? '',
      ),
    );
    if (Platform.isAndroid) {
      for (final (name, url) in namesAndUrls) {
        if (name.endsWith('.apk') && url.isNotEmpty) return url;
      }
    } else if (Platform.isWindows) {
      for (final (name, url) in namesAndUrls) {
        if ((name.contains('windows') && name.endsWith('.zip')) ||
            name.endsWith('.exe')) {
          if (url.isNotEmpty) return url;
        }
      }
    }
    return null;
  }

  String _normalizeVersion(String value) {
    var version = value.trim();
    if (version.startsWith('v') || version.startsWith('V')) {
      version = version.substring(1);
    }
    return version.split('+').first;
  }

  bool _isNewer(String latest, String current) {
    final latestParts = _numericVersionParts(latest);
    final currentParts = _numericVersionParts(current);
    if (latestParts.isEmpty || currentParts.isEmpty) return false;
    final count = latestParts.length > currentParts.length
        ? latestParts.length
        : currentParts.length;
    for (var index = 0; index < count; index++) {
      final a = index < latestParts.length ? latestParts[index] : 0;
      final b = index < currentParts.length ? currentParts[index] : 0;
      if (a != b) return a > b;
    }
    return false;
  }

  List<int> _numericVersionParts(String version) {
    final core = version.split('-').first;
    final parts = core.split('.');
    if (parts.isEmpty || parts.any((part) => int.tryParse(part) == null)) {
      return const [];
    }
    return parts.map(int.parse).toList();
  }
}
