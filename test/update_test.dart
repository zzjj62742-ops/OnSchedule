import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tickflow/services/update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
