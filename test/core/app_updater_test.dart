import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:study_chat_app/core/update/app_updater.dart';

class _FakeUpdaterPlatform implements UpdaterPlatform {
  @override
  bool get isSupported => true;

  @override
  Future<InstalledAppVersion?> getAppVersion() async =>
      const InstalledAppVersion('1.0.0', 1);

  @override
  Future<String?> getUpdateCacheDir() async => '/tmp/updates';

  @override
  Future<InstallApkResult> installApk(String filePath) async =>
      InstallApkResult.started;
}

void main() {
  group('parseVersionTag & isNewerVersion', () {
    test('parses semver tags with optional v prefix and build number', () {
      final p1 = parseVersionTag('v1.2.3');
      expect(p1, isNotNull);
      expect(p1!.semver, [1, 2, 3]);
      expect(p1.buildNumber, isNull);

      final p2 = parseVersionTag('release-2.0.1+14');
      expect(p2, isNotNull);
      expect(p2!.semver, [2, 0, 1]);
      expect(p2.buildNumber, 14);

      expect(parseVersionTag('invalid'), isNull);
    });

    test('compares semver and build numbers accurately', () {
      expect(
        isNewerVersion(
          currentName: '1.0.0',
          currentCode: 1,
          candidateTag: 'v1.0.1',
        ),
        isTrue,
      );
      expect(
        isNewerVersion(
          currentName: '1.0.0',
          currentCode: 1,
          candidateTag: 'v1.0.0+2',
        ),
        isTrue,
      );
      expect(
        isNewerVersion(
          currentName: '1.0.1',
          currentCode: 2,
          candidateTag: 'v1.0.1',
        ),
        isFalse,
      );
      expect(
        isNewerVersion(
          currentName: '1.2.0',
          currentCode: 5,
          candidateTag: 'v1.1.9',
        ),
        isFalse,
      );
    });
  });

  group('isTrustedDownloadUri', () {
    test('allows https GitHub hosts and rejects http or untrusted hosts', () {
      expect(
        isTrustedDownloadUri(
          Uri.parse(
            'https://github.com/MingJien/study-chat-app-/releases/download/v1.0.1/app-release.apk',
          ),
        ),
        isTrue,
      );
      expect(
        isTrustedDownloadUri(
          Uri.parse(
            'https://objects.githubusercontent.com/github-production-release-asset/app-release.apk',
          ),
        ),
        isTrue,
      );
      expect(
        isTrustedDownloadUri(
          Uri.parse(
            'http://github.com/MingJien/study-chat-app-/releases/download/v1.0.1/app-release.apk',
          ),
        ),
        isFalse,
      );
      expect(
        isTrustedDownloadUri(Uri.parse('https://evil.example.com/app.apk')),
        isFalse,
      );
    });
  });

  group('parseGitHubReleaseJson', () {
    test('skips drafts and prereleases, picks APK asset', () {
      expect(
        parseGitHubReleaseJson(<String, dynamic>{
          'draft': true,
          'tag_name': 'v1.0.1',
          'assets': <dynamic>[],
        }),
        isNull,
      );
      expect(
        parseGitHubReleaseJson(<String, dynamic>{
          'prerelease': true,
          'tag_name': 'v1.0.1',
          'assets': <dynamic>[],
        }),
        isNull,
      );

      final parsed = parseGitHubReleaseJson(<String, dynamic>{
        'tag_name': 'v1.0.1',
        'body': 'Sửa lỗi đăng nhập',
        'html_url':
            'https://github.com/MingJien/study-chat-app-/releases/tag/v1.0.1',
        'assets': <dynamic>[
          <String, dynamic>{
            'name': 'checksums.txt',
            'browser_download_url': 'https://github.com/MingJien/study-chat-app-/releases/download/v1.0.1/checksums.txt',
          },
          <String, dynamic>{
            'name': 'app-release.apk',
            'size': 25165824,
            'browser_download_url': 'https://github.com/MingJien/study-chat-app-/releases/download/v1.0.1/app-release.apk',
          },
        ],
      });

      expect(parsed, isNotNull);
      expect(parsed!.versionName, '1.0.1');
      expect(parsed.tagName, 'v1.0.1');
      expect(parsed.releaseNotes, 'Sửa lỗi đăng nhập');
      expect(parsed.assetSizeBytes, 25165824);
      expect(parsed.downloadUrl.path, endsWith('app-release.apk'));
    });
  });

  group('AppUpdater.checkForUpdate', () {
    test('returns noReleaseYet on 404', () async {
      final updater = AppUpdater(
        client: MockClient((_) async => http.Response('Not Found', 404)),
        platform: _FakeUpdaterPlatform(),
      );
      addTearDown(updater.dispose);

      final result = await updater.checkForUpdate();
      expect(result.status, UpdateCheckStatus.noReleaseYet);
    });

    test('returns updateAvailable when release tag is newer', () async {
      final updater = AppUpdater(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode(<String, dynamic>{
              'tag_name': 'v1.1.0',
              'body': 'Tính năng mới',
              'html_url': 'https://github.com/MingJien/study-chat-app-/releases/tag/v1.1.0',
              'assets': <dynamic>[
                <String, dynamic>{
                  'name': 'app-release.apk',
                  'size': 2048,
                  'browser_download_url': 'https://github.com/MingJien/study-chat-app-/releases/download/v1.1.0/app-release.apk',
                },
              ],
            }),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          ),
        ),
        platform: _FakeUpdaterPlatform(),
      );
      addTearDown(updater.dispose);

      final result = await updater.checkForUpdate();
      expect(result.status, UpdateCheckStatus.updateAvailable);
      expect(result.update?.versionName, '1.1.0');
    });

    test(
      'returns upToDate when release tag matches installed version',
      () async {
        final updater = AppUpdater(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode(<String, dynamic>{
                'tag_name': 'v1.0.0',
                'body': '',
                'html_url': 'https://github.com/MingJien/study-chat-app-/releases/tag/v1.0.0',
                'assets': <dynamic>[
                  <String, dynamic>{
                    'name': 'app-release.apk',
                    'size': 2048,
                    'browser_download_url': 'https://github.com/MingJien/study-chat-app-/releases/download/v1.0.0/app-release.apk',
                  },
                ],
              }),
              200,
            ),
          ),
          platform: _FakeUpdaterPlatform(),
        );
        addTearDown(updater.dispose);

        final result = await updater.checkForUpdate();
        expect(result.status, UpdateCheckStatus.upToDate);
        expect(result.update, isNull);
      },
    );
  });
}
