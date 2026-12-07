import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'apk_file_writer_stub.dart'
    if (dart.library.io) 'apk_file_writer_io.dart';

class InstalledAppVersion {
  const InstalledAppVersion(this.versionName, this.versionCode);

  final String versionName;
  final int versionCode;
}

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.versionName,
    this.versionCode,
    required this.tagName,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.htmlUrl,
    this.assetSizeBytes,
  });

  final String versionName;
  final int? versionCode;
  final String tagName;
  final String releaseNotes;
  final Uri downloadUrl;
  final Uri htmlUrl;
  final int? assetSizeBytes;
}

enum InstallApkResult { started, needsPermission, unsupported }

enum UpdateCheckStatus {
  updateAvailable,
  upToDate,
  noReleaseYet,
  unsupported,
  error,
}

class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.status,
    this.currentVersion,
    this.update,
    this.errorMessage,
  });

  final UpdateCheckStatus status;
  final InstalledAppVersion? currentVersion;
  final AppUpdateInfo? update;
  final String? errorMessage;
}

final RegExp _versionPattern = RegExp(
  r'(\d+)\.(\d+)(?:\.(\d+))?(?:\+(\d+))?',
);

({List<int> semver, int? buildNumber})? parseVersionTag(String rawTag) {
  final match = _versionPattern.firstMatch(rawTag.trim());
  if (match == null) return null;
  final major = int.tryParse(match.group(1) ?? '');
  final minor = int.tryParse(match.group(2) ?? '');
  final patch = int.tryParse(match.group(3) ?? '0');
  if (major == null || minor == null || patch == null) return null;
  final buildStr = match.group(4);
  final buildNumber = buildStr == null ? null : int.tryParse(buildStr);
  return (semver: [major, minor, patch], buildNumber: buildNumber);
}

bool isNewerVersion({
  required String currentName,
  required int currentCode,
  required String candidateTag,
}) {
  final current = parseVersionTag(currentName);
  final candidate = parseVersionTag(candidateTag);
  if (candidate == null) return false;
  if (current == null) return true;

  for (var i = 0; i < 3; i++) {
    if (candidate.semver[i] > current.semver[i]) return true;
    if (candidate.semver[i] < current.semver[i]) return false;
  }

  final candidateBuild = candidate.buildNumber;
  if (candidateBuild != null) {
    return candidateBuild > currentCode;
  }
  return false;
}

bool isTrustedDownloadUri(Uri uri) {
  if (uri.scheme.toLowerCase() != 'https') return false;
  final host = uri.host.toLowerCase();
  return host == 'github.com' || host.endsWith('.githubusercontent.com');
}

AppUpdateInfo? parseGitHubReleaseJson(Map<String, dynamic> json) {
  if (json['draft'] == true || json['prerelease'] == true) {
    return null;
  }
  final tagName = (json['tag_name'] as String?)?.trim() ?? '';
  final parsed = parseVersionTag(tagName);
  if (tagName.isEmpty || parsed == null) return null;

  final assets = json['assets'];
  if (assets is! List) return null;

  Map<String, dynamic>? chosenAsset;
  for (final item in assets) {
    if (item is! Map<String, dynamic>) continue;
    final name = (item['name'] as String?)?.toLowerCase() ?? '';
    final urlStr = item['browser_download_url'] as String?;
    final uri = urlStr == null ? null : Uri.tryParse(urlStr);
    if (!name.endsWith('.apk') || uri == null || !isTrustedDownloadUri(uri)) {
      continue;
    }
    if (name.endsWith('release.apk')) {
      chosenAsset = item;
      break;
    }
    chosenAsset ??= item;
  }

  if (chosenAsset == null) return null;

  final downloadUrl = Uri.parse(chosenAsset['browser_download_url'] as String);
  final htmlUrlRaw = json['html_url'] as String?;
  final htmlUrl = (htmlUrlRaw != null && Uri.tryParse(htmlUrlRaw) != null)
      ? Uri.parse(htmlUrlRaw)
      : downloadUrl;
  final sizeRaw = chosenAsset['size'];
  final assetSize = sizeRaw is int
      ? sizeRaw
      : (sizeRaw is num ? sizeRaw.toInt() : null);

  return AppUpdateInfo(
    versionName: parsed.semver.join('.'),
    versionCode: parsed.buildNumber,
    tagName: tagName,
    releaseNotes: (json['body'] as String?)?.trim() ?? '',
    downloadUrl: downloadUrl,
    htmlUrl: htmlUrl,
    assetSizeBytes: assetSize,
  );
}

abstract class UpdaterPlatform {
  bool get isSupported;
  Future<InstalledAppVersion?> getAppVersion();
  Future<String?> getUpdateCacheDir();
  Future<InstallApkResult> installApk(String filePath);
}

class MethodChannelUpdaterPlatform implements UpdaterPlatform {
  MethodChannelUpdaterPlatform({MethodChannel? channel})
      : _channel = channel ??
            const MethodChannel('vn.classroom.study_chat_app/updater');

  final MethodChannel _channel;

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<InstalledAppVersion?> getAppVersion() async {
    if (!isSupported) return null;
    try {
      final raw =
          await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
      if (raw == null) return null;
      final name = raw['versionName'] as String? ?? '0.0.0';
      final codeNum = raw['versionCode'] as num? ?? 0;
      return InstalledAppVersion(name, codeNum.toInt());
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<String?> getUpdateCacheDir() async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<String>('getUpdateCacheDir');
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<InstallApkResult> installApk(String filePath) async {
    if (!isSupported) return InstallApkResult.unsupported;
    try {
      final result = await _channel.invokeMethod<String>(
        'installApk',
        <String, dynamic>{'filePath': filePath},
      );
      return switch (result) {
        'started' => InstallApkResult.started,
        'needs_permission' => InstallApkResult.needsPermission,
        _ => InstallApkResult.unsupported,
      };
    } on MissingPluginException {
      return InstallApkResult.unsupported;
    }
  }
}

class AppUpdater {
  AppUpdater({
    http.Client? client,
    UpdaterPlatform? platform,
    String? repo,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _platform = platform ?? MethodChannelUpdaterPlatform(),
        _repo = repo ??
            const String.fromEnvironment(
              'UPDATE_GITHUB_REPO',
              defaultValue: 'MingJien/study-chat-app-',
            );

  final http.Client _client;
  final bool _ownsClient;
  final UpdaterPlatform _platform;
  final String _repo;

  Future<InstalledAppVersion?> getInstalledVersion() =>
      _platform.getAppVersion();

  Future<AppUpdateCheckResult> checkForUpdate() async {
    if (!_platform.isSupported) {
      return const AppUpdateCheckResult(status: UpdateCheckStatus.unsupported);
    }

    try {
      final current = await _platform.getAppVersion();
      if (current == null) {
        return const AppUpdateCheckResult(status: UpdateCheckStatus.unsupported);
      }

      final uri = Uri.https(
        'api.github.com',
        '/repos/$_repo/releases/latest',
      );
      final response = await _client.get(
        uri,
        headers: const <String, String>{
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'StudyChatApp',
        },
      );

      if (response.statusCode == 404) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.noReleaseYet,
          currentVersion: current,
        );
      }
      if (response.statusCode != 200) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.error,
          currentVersion: current,
          errorMessage: 'HTTP ${response.statusCode}',
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.error,
          currentVersion: current,
          errorMessage: 'Invalid response format',
        );
      }

      final update = parseGitHubReleaseJson(decoded);
      if (update == null) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.noReleaseYet,
          currentVersion: current,
        );
      }

      final newer = isNewerVersion(
        currentName: current.versionName,
        currentCode: current.versionCode,
        candidateTag: update.tagName,
      );

      return AppUpdateCheckResult(
        status:
            newer ? UpdateCheckStatus.updateAvailable : UpdateCheckStatus.upToDate,
        currentVersion: current,
        update: newer ? update : null,
      );
    } catch (e) {
      return AppUpdateCheckResult(
        status: UpdateCheckStatus.error,
        errorMessage: e.toString(),
      );
    }
  }

  Future<String> downloadApk(
    AppUpdateInfo info, {
    void Function(double? progress)? onProgress,
  }) async {
    if (!isTrustedDownloadUri(info.downloadUrl)) {
      throw ArgumentError.value(
        info.downloadUrl,
        'info.downloadUrl',
        'Untrusted download URL',
      );
    }
    final cacheDir = await _platform.getUpdateCacheDir();
    if (cacheDir == null || cacheDir.isEmpty) {
      throw StateError('Update cache directory is unavailable');
    }

    final request = http.Request('GET', info.downloadUrl)
      ..headers['User-Agent'] = 'StudyChatApp';
    final response = await _client.send(request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException(
        'Failed to download APK (HTTP ${response.statusCode})',
        info.downloadUrl,
      );
    }

    final total = response.contentLength ?? info.assetSizeBytes;
    return writeStreamToApkFile(
      directoryPath: cacheDir,
      byteStream: response.stream,
      totalBytes: total,
      onProgress: onProgress,
    );
  }

  Future<InstallApkResult> installDownloadedApk(String filePath) =>
      _platform.installApk(filePath);

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
