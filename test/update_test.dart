import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:onschedule/services/update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'background and deferred checks only fetch metadata despite legacy preference',
      () async {
    SharedPreferences.setMockInitialValues({'autoUpdate': true});
    final service = UpdateService.instance;
    service.current = '3.7.1';

    final name = Platform.isWindows
        ? 'OnSchedule-Windows-x64-v4.0.0.zip'
        : 'OnSchedule-Android-v4.0.0.apk';
    final requests = <Uri>[];
    var asked = false;
    await http.runWithClient(() async {
      await service.check();
      expect(service.noticeVersion, '4.0.0');
      expect(service.ready, isNull);
      expect(requests.single.path, endsWith('latest.json'));
      requests.clear();
      await service.check((asset) async {
        asked = true;
        expect(asset.version, '4.0.0');
        return false;
      });
      expect(service.noticeVersion, isNull);
    },
        () => MockClient((request) async {
              requests.add(request.url);
              return http.Response(
                  jsonEncode({
                    'tag_name': 'v4.0.0',
                    'assets': [
                      {
                        'name': name,
                        'browser_download_url':
                            'https://github.com/zzjj62742-ops/OnSchedule/releases/download/v4.0.0/$name',
                        'digest': 'sha256:${sha256.convert([1])}',
                        'size': 1
                      }
                    ]
                  }),
                  200);
            }));
    expect(asked, isTrue);
    expect(requests.single.path, endsWith('latest.json'));
    expect(service.ready, isNull);
    expect(
        (await SharedPreferences.getInstance())
            .getString('deferredDownloadVersion'),
        '4.0.0');
    service.current = '';
  });
  test('current manifest skips release API', () async {
    final client = MockClient((req) async {
      expect(req.url.path, endsWith('/latest/download/latest.json'));
      return http.Response('{"tag_name":"v3.6.6"}', 200);
    });
    expect(await UpdateAsset.latest(client, '3.6.6', windows: true), isNull);
  });
  test(
      'API rate limit uses official release assets and requires the correct digest',
      () async {
    const root = '/zzjj62742-ops/OnSchedule/releases';
    final digest = sha256.convert([1, 2, 3]).toString();
    var omit = false;
    final client = MockClient((req) async {
      if (req.url.host == 'api.github.com') return http.Response('', 403);
      if (req.url.path == '$root/latest') {
        return http.Response('', 302,
            headers: {'location': 'https://github.com$root/tag/v4.0.0'});
      }
      if (req.method == 'HEAD') {
        return http.Response('', 200, headers: {'content-length': '3'});
      }
      return http.Response(
          '<li><span>sha256:$digest</span></li><li><a href="$root/download/v4.0.0/OnSchedule-Windows-x64-v4.0.0.zip"></a>${omit ? '' : '<span>sha256:$digest</span>'}</li>',
          200);
    });
    expect(await UpdateAsset.latest(client, '4.0.0', windows: true), isNull);
    expect((await UpdateAsset.latest(client, '3.6.3', windows: true))!.hash,
        digest);
    omit = true;
    await expectLater(UpdateAsset.latest(client, '3.6.3', windows: true),
        throwsFormatException);
  });
  test('clean installed packages only after successful installation', () async {
    final base = await Directory.systemTemp.createTemp('ons-cache-');
    addTearDown(() => base.delete(recursive: true));
    Future<File> put(String path) =>
        File('${base.path}/OnSchedule-updates/$path').create(recursive: true);
    final apk = await put('3.3.1/release.apk');
    final zip = await put('3.3.2/release.zip');
    final old = await put('3.3.2/install-ok/previous/OnSchedule.exe');
    await put('3.3.2/install-ok/done');
    final pending = await put('3.3.3/release.zip');
    final recovery =
        await put('3.3.2/install-incomplete/previous/OnSchedule.exe');
    final other = await put('3.3.2/notes.txt');
    await UpdateService.cleanInstalledPackages(base, '3.3.2');
    for (final file in [apk, zip, old]) {
      expect(await file.exists(), isFalse);
    }
    for (final file in [pending, recovery, other]) {
      expect(await file.exists(), isTrue);
    }
  });
  final bytes = [1, 2, 3];
  final release = {
    'tag_name': 'v3.10.0',
    'assets': [
      for (final name in [
        'OnSchedule-Android-v3.10.0.apk',
        'OnSchedule-Windows-x64-v3.10.0.zip'
      ])
        {
          'name': name,
          'size': 3,
          'digest': 'sha256:${sha256.convert(bytes)}',
          'browser_download_url':
              'https://github.com/zzjj62742-ops/OnSchedule/releases/download/v3.10.0/$name'
        }
    ]
  };
  test('release notes follow the selected package on both platforms', () {
    for (final windows in [true, false]) {
      expect(
          UpdateAsset.select(
                  {...release, 'body': '## 变化\r\n- 甲\r\n* 乙'}, '3.2.0',
                  windows: windows)!
              .notes,
          '变化\n• 甲\n• 乙');
      expect(UpdateAsset.select(release, '3.2.0', windows: windows)!.notes,
          isEmpty);
    }
  });
  test('installed notes come only from the current release', () async {
    final spec = await rootBundle.loadString('pubspec.yaml');
    final version = RegExp(r'^version: (\d+\.\d+\.\d+)', multiLine: true)
        .firstMatch(spec)![1]!;
    final notes =
        installedNotes(await rootBundle.loadString('CHANGELOG.md'), version);
    expect(notes, isNotEmpty);
    expect(notes, isNot(contains('## [')));
    expect(installedNotes('## [v1.0.10]\n- abc', '1.0.1'), isEmpty);
  });
  test('packaged updater and version available', () async {
    expect(await rootBundle.loadString('pubspec.yaml'),
        matches(RegExp(r'^version:\s*\d+\.\d+\.\d+\+\d+', multiLine: true)));
    expect(await rootBundle.loadString('assets/update.ps1'),
        contains('Get-FileHash'));
  });
  test('newer stable release only, correct platform', () {
    expect(UpdateAsset.select(release, '3.2.0', windows: true)!.url.path,
        endsWith('.zip'));
    expect(UpdateAsset.select(release, '3.2.0', windows: false)!.url.path,
        endsWith('.apk'));
    for (final v in ['3.10.0', '4.0.1']) {
      expect(UpdateAsset.select(release, v, windows: true), isNull);
    }
    for (final key in ['draft', 'prerelease']) {
      expect(
          UpdateAsset.select({...release, key: true}, '3.2.0', windows: true),
          isNull);
    }
  });
  test('reject wrong source and missing hashes', () {
    final original = (release['assets'] as List).first;
    for (final change in [
      {'browser_download_url': 'https://example.org/app.apk'},
      {'digest': 'bad'}
    ]) {
      expect(
          () => UpdateAsset.select({
                ...release,
                'assets': [
                  {...original as Map, ...change}
                ]
              }, '3.2.0', windows: false),
          throwsA(anything));
    }
  });
  test(
      'never install an incomplete or mismatched package, reuse verified download',
      () async {
    final asset = UpdateAsset.select(release, '3.2.0', windows: true)!;
    final dir = await Directory.systemTemp.createTemp('onschedule-update-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/release.zip');
    var calls = 0;
    Future<void> get(List<int> data) => asset.download(MockClient((req) async {
          calls++;
          return http.Response.bytes(data, 200);
        }), file, (_) {});
    await expectLater(get([0, 1]), throwsFormatException);
    await expectLater(get([0, 1, 2]), throwsFormatException);
    expect(await file.exists(), isFalse);
    await get(bytes);
    await get(bytes);
    expect(calls, 3);
    expect(await asset.valid(file), isTrue);
  });
}
