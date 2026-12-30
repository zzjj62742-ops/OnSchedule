import 'package:onschedule/language.dart';
import 'storage_paths.dart';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

class DesktopService with WindowListener, TrayListener {
  DesktopService._();
  static final DesktopService instance = DesktopService._();

  static const _kAutoStart = 'desktop_auto_start';
  static const _kSilentStart = 'desktop_silent_start';
  static const _kMinimizeToTray = 'desktop_minimize_to_tray';
  static const _runRegKey =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const _runValueName = 'OnSchedule';

  static const _trayArgument = '--auto-start';

  // Also accept the startup entry written by 3.4.3 and 3.4.4.
  static bool isTrayLaunch(List<String> args, {bool silentStart = true}) =>
      silentStart &&
      (args.contains(_trayArgument) || args.contains('--start-in-tray'));

  Future<bool> shouldStartHidden(List<String> args) async {
    final prefs = await SharedPreferences.getInstance();
    _silentStart = prefs.getBool(_kSilentStart) ?? true;
    return isTrayLaunch(args, silentStart: _silentStart);
  }

  Future<bool> setSilentStart(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_kSilentStart, enabled)) return false;
    _silentStart = enabled;
    return true;
  }

  static String startupCommand(String executable) =>
      '"$executable" $_trayArgument';

  bool _silentStart = true;
  bool get silentStart => _silentStart;
  bool _autoStart = true;
  bool _minimizeToTray = true;
  bool _trayReady = false;
  ServerSocket? _instanceServer;
  RandomAccessFile? _lockFile;
  Future<void> Function()? _onSyncCallback;
  VoidCallback? _onWindowShownCallback;

  bool get autoStart => _autoStart;
  bool get minimizeToTray => _minimizeToTray;

  String _generateToken() {
    final rng = Random.secure();
    return List.generate(
        16, (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  /// Ensures only one OnSchedule instance runs on Windows using an OS-level
  /// exclusive lock file + ephemeral loopback wake-up port.
  Future<bool> ensureSingleInstance({required bool wakeExisting}) async {
    if (!Platform.isWindows) return true;

    final appDir = await getApplicationDocumentsDirectory();
    final lockDir = instanceDirectory(appDir);
    if (!await lockDir.exists()) {
      await lockDir.create(recursive: true);
    }
    final lockPath = p.join(lockDir.path, 'instance.lock');
    final portPath = p.join(lockDir.path, 'instance.port');

    RandomAccessFile? raf;
    try {
      raf = File(lockPath).openSync(mode: FileMode.write);
      raf.lockSync(FileLock.exclusive);
      _lockFile = raf;

      final token = _generateToken();
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      _instanceServer = server;
      await File(portPath).writeAsString('${server.port}:$token', flush: true);

      server.listen((socket) {
        socket.listen(
          (data) {
            final msg = String.fromCharCodes(data).trim();
            if (msg == 'SHOW:$token') {
              showWindow();
            }
          },
          onDone: () => socket.destroy(),
          onError: (_) => socket.destroy(),
        );
      });
      return true;
    } on FileSystemException {
      try {
        raf?.closeSync();
      } catch (_) {}
      if (!wakeExisting) return false;
      // Another instance is already holding the lock; wake it up.
      try {
        final portFile = File(portPath);
        if (await portFile.exists()) {
          final raw = (await portFile.readAsString()).trim();
          final parts = raw.split(':');
          if (parts.length == 2) {
            final port = int.tryParse(parts[0]);
            final token = parts[1];
            if (port != null && port > 0) {
              final socket = await Socket.connect(
                InternetAddress.loopbackIPv4,
                port,
                timeout: const Duration(seconds: 1),
              );
              socket.write('SHOW:$token\n');
              await socket.flush();
              await socket.close();
            }
          }
        }
      } catch (_) {}
      return false;
    }
  }

  Future<void> initWindow({required bool silent}) async {
    if (!Platform.isWindows) return;

    final prefs = await SharedPreferences.getInstance();
    _autoStart = prefs.getBool(_kAutoStart) ?? true;
    _minimizeToTray = prefs.getBool(_kMinimizeToTray) ?? true;

    if (isTemporaryInstall(
        Platform.resolvedExecutable, Directory.systemTemp.path)) {
      _autoStart = false;
    } else {
      await _applyAutoStartRegistry(_autoStart);
    }

    await windowManager.ensureInitialized();
    final options = WindowOptions(
      size: Size(1120, 740),
      minimumSize: Size(680, 500),
      center: true,
      title: tr('如期清单 · OnSchedule', 'OnSchedule'),
      titleBarStyle: TitleBarStyle.normal,
    );

    await windowManager.waitUntilReadyToShow(options);
    await windowManager.setPreventClose(true);
    if (!silent) await showWindow();
  }

  Future<void> initTray({
    required Future<void> Function() onSync,
    VoidCallback? onWindowShown,
  }) async {
    if (!Platform.isWindows || _trayReady) return;
    _onSyncCallback = onSync;
    _onWindowShownCallback = onWindowShown;

    windowManager.addListener(this);
    trayManager.addListener(this);

    try {
      // Explorer may not yet be accepting icons during login.
      for (var attempt = 0;; attempt++) {
        try {
          await trayManager.setIcon('assets/app_icon.ico');
          break;
        } catch (_) {
          if (attempt >= 30) rethrow;
          await Future<void>.delayed(Duration(seconds: attempt < 5 ? 1 : 5));
        }
      }
      await _localizeTray();
      language.addListener(_localizeTray);
      _trayReady = true;
    } catch (_) {
      // Relaunching the shortcut can still restore the hidden window.
      debugPrint('Tray initialization failed');
    }
  }

  Future<void> _localizeTray() async {
    try {
      await windowManager.setTitle(tr('如期清单 · OnSchedule', 'OnSchedule'));
      await trayManager.setToolTip(tr('如期清单 · OnSchedule', 'OnSchedule'));
      await trayManager.setContextMenu(
        Menu(
          items: [
            MenuItem(key: 'show', label: tr('打开如期清单', 'Open OnSchedule')),
            MenuItem(key: 'sync', label: tr('立即同步（坚果云）', 'Sync now')),
            MenuItem.separator(),
            MenuItem(key: 'exit', label: tr('退出程序', 'Quit')),
          ],
        ),
      );
    } catch (e) {
      debugPrint('Tray labels: $e');
    }
  }

  static bool isTemporaryInstall(String exe, String temp) {
    final paths = p.Context(style: p.Style.windows);
    return paths.isWithin(paths.normalize(temp), paths.normalize(exe));
  }

  bool get temporaryInstall =>
      Platform.isWindows &&
      isTemporaryInstall(
          Platform.resolvedExecutable, Directory.systemTemp.path);
  Future<void> setAutoStart(bool enabled) async {
    if (temporaryInstall) return;
    _autoStart = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoStart, enabled);
    if (Platform.isWindows) {
      await _applyAutoStartRegistry(enabled);
    }
  }

  Future<void> setMinimizeToTray(bool enabled) async {
    _minimizeToTray = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kMinimizeToTray, enabled);
    if (Platform.isWindows) {
      await windowManager.setPreventClose(true);
    }
  }

  Future<void> _applyAutoStartRegistry(bool enabled) async {
    if (!Platform.isWindows) return;
    try {
      if (enabled) {
        final exePath = Platform.resolvedExecutable;
        final result = await Process.run('reg', [
          'add',
          _runRegKey,
          '/v',
          _runValueName,
          '/t',
          'REG_SZ',
          '/d',
          startupCommand(exePath),
          '/f',
        ]);
        if (result.exitCode != 0) return;
      } else {
        await Process.run('reg', [
          'delete',
          _runRegKey,
          '/v',
          _runValueName,
          '/f',
        ]);
      }
      await Process.run('reg', ['delete', _runRegKey, '/v', legacyBrand, '/f']);
    } catch (_) {
      // Ignore registry access failures
    }
  }

  Future<void> showWindow() async {
    if (!Platform.isWindows) return;
    if (await windowManager.isMinimized()) {
      await windowManager.restore();
    }
    await windowManager.show();
    await windowManager.focus();
    _onWindowShownCallback?.call();
  }

  bool _miniMode = false;
  Rect? _savedBounds;
  bool get isMiniMode => _miniMode;

  Future<void> enterMiniFocusMode() async {
    if (!Platform.isWindows || _miniMode) return;
    _miniMode = true;
    try {
      _savedBounds = await windowManager.getBounds();
      await windowManager.setMinimumSize(const Size(300, 58));
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      await windowManager.setSize(const Size(360, 68));
      await windowManager.setAlwaysOnTop(true);
    } catch (_) {}
  }

  Future<void> exitMiniFocusMode() async {
    if (!Platform.isWindows || !_miniMode) return;
    _miniMode = false;
    try {
      await windowManager.setAlwaysOnTop(false);
      await windowManager.setTitleBarStyle(TitleBarStyle.normal);
      await windowManager.setMinimumSize(const Size(680, 500));
      if (_savedBounds != null) {
        await windowManager.setBounds(_savedBounds!);
      } else {
        await windowManager.setSize(const Size(1120, 740));
        await windowManager.center();
      }
    } catch (_) {}
  }

  Future<bool> Function()? beforeExit;
  Future<void> exitApp() async {
    if (!Platform.isWindows) return;
    if (beforeExit != null && !await beforeExit!()) {
      await showWindow();
      return;
    }
    windowManager.removeListener(this);
    trayManager.removeListener(this);
    // Hide the window immediately so exit feels instant
    try {
      await windowManager.hide();
    } catch (_) {}
    // Clean up tray icon and single-instance socket in parallel (bounded wait)
    try {
      await Future.wait([
        trayManager.destroy(),
        if (_instanceServer != null) _instanceServer!.close(),
      ]).timeout(const Duration(milliseconds: 400));
    } catch (_) {}
    _instanceServer = null;
    try {
      _lockFile?.unlockSync();
      _lockFile?.closeSync();
    } catch (_) {}
    _lockFile = null;
    exit(0);
  }

  @override
  void onWindowClose() async {
    if (_minimizeToTray) {
      await windowManager.hide();
    } else {
      await exitApp();
    }
  }

  @override
  void onTrayIconMouseDown() async {
    if (await windowManager.isVisible()) {
      await windowManager.hide();
    } else {
      await showWindow();
    }
  }

  @override
  void onTrayIconRightMouseDown() async {
    await trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    switch (menuItem.key) {
      case 'show':
        await showWindow();
        break;
      case 'sync':
        if (_onSyncCallback != null) {
          await _onSyncCallback!();
        }
        break;
      case 'exit':
        await exitApp();
        break;
    }
  }
}
