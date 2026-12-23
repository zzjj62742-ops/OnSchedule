import 'package:onschedule/language.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'desktop_service.dart';

String formatUpdateNotes(Object? body) {
  if (body is! String) return '';
  final text = body
      .trim()
      .replaceAll('\r', '')
      .replaceAll(RegExp(r'^[-*] +', multiLine: true), '• ')
      .replaceAll(RegExp(r'^#{1,6} +', multiLine: true), '');
  return text;
}

String installedNotes(String changelog, String version) {
  final sections = changelog.split(RegExp(r'^## ', multiLine: true));
  for (final section in sections) {
    final lines = const LineSplitter().convert(section);
    if (lines.isNotEmpty && lines.first.trim() == '[v$version]') {
      return formatUpdateNotes(lines.skip(1).join('\n'));
    }
  }
  return '';
}

class UpdateAsset {
  static const repo = 'zzjj62742-ops/OnSchedule';
  final String version, hash;
  final Uri url;
  final int size;
  final String notes;
  UpdateAsset(this.version, this.hash, this.url, this.size, {this.notes = ''});

  static bool newer(String next, String current) {
    final a = next.split('.').map(int.parse).toList();
    final b = current.split('.').map(int.parse).toList();
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  static UpdateAsset? select(Map<String, dynamic> release, String current,
      {required bool windows}) {
    final tag = release['tag_name'] as String;
    if (release['draft'] == true ||
        release['prerelease'] == true ||
        !RegExp(r'^v\d+\.\d+\.\d+$').hasMatch(tag)) {
      return null;
    }
    final version = tag.substring(1);
    if (!newer(version, current)) return null;
    final name = windows
        ? 'OnSchedule-Windows-x64-$tag.zip'
        : 'OnSchedule-Android-$tag.apk';
    final url = 'https://github.com/$repo/releases/download/$tag/$name';
    final asset = (release['assets'] as List).firstWhere(
        (a) => a['name'] == name && a['browser_download_url'] == url);
    final digest = asset['digest'] as String;
    final size = asset['size'] as int;
    if (!RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(digest) ||
        size <= 0 ||
        size > 256 * 1024 * 1024) {
      throw FormatException(tr('安装包信息异常', 'Invalid package details'));
    }
    return UpdateAsset(version, digest.substring(7), Uri.parse(url), size,
        notes: formatUpdateNotes(release['body']));
  }

  // GitHub's public API quota may be shared across many users.
  static Future<UpdateAsset?> latest(http.Client client, String current,
      {required bool windows}) async {
    const timeout = Duration(seconds: 20);
    try {
      final manifest = await client
          .get(Uri.https(
              'github.com', '/$repo/releases/latest/download/latest.json'))
          .timeout(const Duration(seconds: 6));
      if (manifest.statusCode == 200) {
        final release =
            jsonDecode(utf8.decode(manifest.bodyBytes)) as Map<String, dynamic>;
        final asset = select(release, current, windows: windows);
        if (asset != null || release['tag_name'] == 'v$current') return asset;
      }
    } catch (_) {
      // Missing, unreachable or invalid manifest. Verify via the release API.
    }
    final res = await client.get(
        Uri.https('api.github.com', '/repos/$repo/releases/latest'),
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'OnSchedule/$current'
        }).timeout(timeout);
    if (res.statusCode == 200) {
      return select(jsonDecode(utf8.decode(res.bodyBytes)), current,
          windows: windows);
    }
    if (res.statusCode != 429 && res.statusCode != 403) {
      throw HttpException('HTTP ${res.statusCode}');
    }
    final request =
        http.Request('GET', Uri.https('github.com', '/$repo/releases/latest'))
          ..followRedirects = false;
    final redirect = await client.send(request).timeout(timeout);
    await redirect.stream.drain<void>().timeout(timeout);
    final location = redirect.headers['location'] ?? '';
    final tag = location.split('/').last;
    if (![301, 302, 307, 308].contains(redirect.statusCode) ||
        location != 'https://github.com/$repo/releases/tag/$tag' ||
        !RegExp(r'^v[0-9]+[.][0-9]+[.][0-9]+$').hasMatch(tag)) {
      throw HttpException('HTTP ${res.statusCode}');
    }
    if (!newer(tag.substring(1), current)) return null;
    final name = windows
        ? 'OnSchedule-Windows-x64-$tag.zip'
        : 'OnSchedule-Android-$tag.apk';
    try {
      final response = await client
          .get(Uri.https(
              'github.com', '/$repo/releases/download/$tag/latest.json'))
          .timeout(timeout);
      if (response.statusCode == 200) {
        final manifest =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        if (manifest['tag_name'] == tag) {
          return select(manifest, current, windows: windows);
        }
      }
    } on Exception {/* Older releases have no manifest. */}
    final path = '/$repo/releases/download/$tag/$name';
    final page = await client
        .get(Uri.https('github.com', '/$repo/releases/expanded_assets/$tag'))
        .timeout(timeout);
    if (page.statusCode != 200) throw HttpException('HTTP ${page.statusCode}');
    final row = page.body
        .split('</li>')
        .singleWhere((s) => s.contains('href="$path"'), orElse: () => '');
    final digest = RegExp(r'>(sha256:[a-f0-9]{64})<').firstMatch(row)?.group(1);
    if (digest == null) throw const FormatException('Missing digest');
    final uri = Uri.https('github.com', path);
    final head = await client.head(uri).timeout(timeout);
    if (head.statusCode != 200) throw HttpException('HTTP ${head.statusCode}');
    return select({
      'tag_name': tag,
      'assets': [
        {
          'name': name,
          'browser_download_url': uri.toString(),
          'digest': digest,
          'size': int.tryParse(head.headers['content-length'] ?? '') ?? 0
        }
      ]
    }, current, windows: windows);
  }

  Future<bool> valid(File file) async =>
      await file.exists() &&
      await file.length() == size &&
      (await sha256.bind(file.openRead()).first).toString() == hash;

  Future<void> download(
      http.Client client, File file, ValueChanged<double> progress) async {
    if (await valid(file)) return;
    final res = await client
        .send(http.Request('GET', url))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    final partial = File('${file.path}.part');
    final sink = partial.openWrite();
    var received = 0;
    try {
      await sink.addStream(
          res.stream.timeout(const Duration(seconds: 45)).map((chunk) {
        received += chunk.length;
        if (received > size) throw FormatException(tr('大小不符', 'Size mismatch'));
        progress(received / size);
        return chunk;
      }));
    } finally {
      await sink.close();
    }
    if (!await valid(partial)) {
      throw FormatException(tr('校验失败', 'Verification failed'));
    }
    await partial.rename(file.path);
  }
}

class UpdateService extends ChangeNotifier {
  static final instance = UpdateService._();
  UpdateService._();
  bool automatic = false, busy = false;
  String current = '', message = tr('检查更新', 'Check for updates');
  UpdateAsset? ready;
  String? _available;
  void reportAvailable(String? version) {
    _available = version;
    notifyListeners();
  }

  String? _deferred;
  static const deferredKey = 'deferredDownloadVersion';
  String? get desktopNotice =>
      availableVersion == _deferred ? null : availableVersion;
  Future<void> defer(String version) async {
    _deferred = version;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(deferredKey, version);
  }

  String? get availableVersion => ready?.version ?? _available;
  File? _file;
  Timer? _timer;
  DateTime? _checked;
  late SharedPreferences _prefs;
  Future<void> start() async {
    if (!Platform.isWindows && !Platform.isAndroid) return;
    _prefs = await SharedPreferences.getInstance();
    _deferred = _prefs.getString(deferredKey);
    automatic = _prefs.getBool('autoUpdate') ?? false;
    final spec = await rootBundle.loadString('pubspec.yaml');
    current = RegExp(r'^version:\s*(\d+\.\d+\.\d+)', multiLine: true)
        .firstMatch(spec)![1]!;
    notifyListeners();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(hours: 1), (_) => poll());
    poll();
    // The Windows installer needs four seconds to confirm startup and exit.
    unawaited(Future<void>.delayed(const Duration(seconds: 10), () async {
      try {
        await cleanInstalledPackages(await getTemporaryDirectory(), current);
      } catch (e) {
        debugPrint('Update cache: $e');
      }
    }));
  }

  static Future<void> cleanInstalledPackages(
      Directory base, String version) async {
    final cache = Directory(p.join(base.path, 'OnSchedule-updates'));
    if (await FileSystemEntity.type(cache.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      return;
    }
    await for (final dir in cache.list(followLinks: false)) {
      if (dir is! Directory) continue;
      final name = p.basename(dir.path);
      if (!RegExp(r'^\d{1,9}\.\d{1,9}\.\d{1,9}$').hasMatch(name) ||
          UpdateAsset.newer(name, version)) {
        continue;
      }
      await for (final item in dir.list(followLinks: false)) {
        final leaf = p.basename(item.path);
        if (item is File &&
            RegExp(r'^release\.(apk|zip)(\.part)?$').hasMatch(leaf)) {
          await item.delete();
        } else if (item is Directory &&
            leaf.startsWith('install-') &&
            await File(p.join(item.path, 'done')).exists()) {
          await item.delete(recursive: true);
        }
      }
      if (await dir.list().isEmpty) await dir.delete();
    }
  }

  void poll() {
    if ((Platform.isWindows || automatic) &&
        current.isNotEmpty &&
        !busy &&
        (ready == null ||
            (Platform.isWindows && ready?.version == _deferred)) &&
        (_checked == null ||
            DateTime.now().difference(_checked!).inHours >=
                (Platform.isWindows ? 1 : 6))) {
      unawaited(_check(background: true));
    }
  }

  void setAutomatic(bool value) {
    automatic = value;
    _prefs.setBool('autoUpdate', value);
    notifyListeners();
    if (value) {
      _checked = null;
      poll();
    }
  }

  void _status(String value) {
    message = value;
    notifyListeners();
  }

  Future<void> check(Future<bool> Function(UpdateAsset) confirm) =>
      _check(background: false, confirm: confirm);

  Future<void> _check(
      {required bool background,
      Future<bool> Function(UpdateAsset)? confirm}) async {
    if (busy || current.isEmpty) return;
    busy = true;
    _checked = DateTime.now();
    _status(tr('正在检查更新…', 'Checking for updates…'));
    final client = http.Client();
    try {
      final asset = await UpdateAsset.latest(client, current,
          windows: Platform.isWindows);
      if (asset != null &&
          ready != null &&
          UpdateAsset.newer(asset.version, ready!.version)) {
        ready = null;
        _file = null;
      }
      reportAvailable(asset?.version);
      if (asset == null) {
        _status(tr('已是最新版本', 'Up to date'));
        return;
      }
      _status(
          tr('发现新版 ${asset.version}', 'Version ${asset.version} available'));

      if (background) {
        if (!automatic || _prefs.getString(deferredKey) == asset.version) {
          return;
        }
      } else {
        final accepted = await confirm!(asset);
        final prefs = await SharedPreferences.getInstance();
        if (!accepted) {
          await defer(asset.version);
          _status(tr('已暂缓更新至 ${asset.version}，可随时重新检查',
              'Update deferred. Check again anytime.'));
          return;
        }
        _deferred = null;
        await prefs.remove(deferredKey);
      }
      _status(tr('正在准备下载…', 'Preparing download…'));
      final base = await getTemporaryDirectory();
      final dir = await Directory(
              p.join(base.path, 'OnSchedule-updates', asset.version))
          .create(recursive: true);
      final file = File(
          p.join(dir.path, Platform.isWindows ? 'release.zip' : 'release.apk'));
      var last = -1;
      await asset.download(client, file, (fraction) {
        final percent = (fraction * 100).floor();
        if (last != percent) {
          last = percent;
          _status(tr('正在下载 ${asset.version} · $percent%',
              'Downloading ${asset.version} · $percent%'));
        }
      });
      _file = file;
      ready = asset;
      _status(tr(
          '新版 ${asset.version} 已下载并校验', 'Version ${asset.version} verified'));
    } catch (e) {
      debugPrint('Update: $e');
      _status(e is HttpException && ['HTTP 403', 'HTTP 429'].contains(e.message)
          ? tr('GitHub 暂时限制访问，请稍后重试',
              'GitHub temporarily limited access. Try again later.')
          : e is HttpException
              ? '${tr('更新请求失败', 'Update request failed')} (${e.message})'
              : e is TimeoutException
                  ? tr('更新请求超时，请重试', 'Update timed out. Try again.')
                  : e is FormatException
                      ? tr('安装包校验失败，请重试', 'Verification failed. Try again.')
                      : tr('未能获取更新，请检查网络后重试',
                          'Download failed. Check your connection.'));
    } finally {
      client.close();
      busy = false;
      notifyListeners();
    }
  }

  Future<void> install() async {
    final file = _file, asset = ready;
    if (file == null || asset == null || busy) return;
    busy = true;
    _status(tr('正在准备安装…', 'Preparing…'));
    try {
      if (!await asset.valid(file)) {
        ready = null;
        _status(tr('安装包已过期，请重新检查', 'Package expired. Check again.'));
        return;
      }
      if (Platform.isAndroid) {
        final result = await OpenFilex.open(file.path,
            type: 'application/vnd.android.package-archive');
        _status(result.type == ResultType.done
            ? tr('请在系统界面确认安装', 'Confirm installation in Android')
            : tr('请允许如期清单安装应用后重试',
                'Allow OnSchedule to install apps and retry'));
        return;
      }
      if (!Platform.isWindows ||
          p.basename(Platform.resolvedExecutable) != 'OnSchedule.exe') {
        _status(tr('请使用正式版更新', 'Use the official release to update'));
        return;
      }
      final work = await file.parent.createTemp('install-');
      await file.copy(p.join(work.path, 'release.zip'));
      final script = await rootBundle.loadString('assets/update.ps1');
      final shell = p.join(Platform.environment['SystemRoot']!, 'System32',
          'WindowsPowerShell', 'v1.0', 'powershell.exe');
      await Process.start(
          shell,
          [
            '-NoProfile',
            '-NonInteractive',
            '-WindowStyle',
            'Hidden',
            '-Command',
            script
          ],
          workingDirectory: work.path,
          mode: ProcessStartMode.normal,
          environment: {
            'ONS_ROOT': p.dirname(Platform.resolvedExecutable),
            'ONS_WORK': work.path,
            'ONS_PID': '$pid',
            'ONS_HASH': asset.hash,
            'ONS_VERSION': asset.version,
          });
      for (var i = 0; i < 200; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        final error = File(p.join(work.path, 'error.txt'));
        if (await error.exists()) {
          final reason = (await error.readAsString()).trim();
          debugPrint('Update preparation: $reason');
          if (const {
            'Unexpected file',
            'Incomplete package',
            'Wrong version',
            'Invalid package'
          }.contains(reason)) {
            _status(tr('更新包内容与当前版本不兼容，请从 GitHub 下载新版手动安装',
                'Incompatible package. Download from GitHub.'));
            return;
          }
          break;
        }
        if (await File(p.join(work.path, 'ready')).exists()) {
          await File(p.join(work.path, 'apply'))
              .writeAsString('ok', flush: true);
          await DesktopService.instance.exitApp();
          return;
        }
      }
      _status(tr(
          '更新准备失败，请检查程序目录权限和可用空间', 'Check folder permissions and free space.'));
    } catch (e) {
      debugPrint('Install: $e');
      _status(tr('安装未完成，请重试', 'Install failed. Try again.'));
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
