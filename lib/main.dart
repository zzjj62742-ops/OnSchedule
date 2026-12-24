import 'package:onschedule/language.dart';
import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/home_screen.dart';
import 'services/update_service.dart';
import 'services/storage_paths.dart';
import 'services/desktop_service.dart';
import 'state/app_controller.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) await migrateWindowsSettings();
  final silent = Platform.isWindows &&
      await DesktopService.instance.shouldStartHidden(args);
  final isPrimary =
      await DesktopService.instance.ensureSingleInstance(wakeExisting: !silent);
  if (!isPrimary) {
    exit(0);
  }
  await migrateLocalData();
  await language.init();
  await DesktopService.instance.initWindow(silent: silent);
  runApp(const OnScheduleApp());
}

class OnScheduleApp extends StatefulWidget {
  const OnScheduleApp({super.key});

  @override
  State<OnScheduleApp> createState() => _OnScheduleAppState();
}

class _OnScheduleAppState extends State<OnScheduleApp> {
  late final _controller = AppController(
    onCompleted: () => _playDing(_ding),
    onFinish: () => _playDing(_finish),
    onAlarm: () => _playDing(_alarm),
    enableLocalApi: true,
  );
  late final Future<AudioPool?> _alarm = _loadDing('alarm.wav');
  late final Future<AudioPool?> _finish = _loadDing("finish.wav");
  late final Future<AudioPool?> _ding = _loadDing('ding.wav');

  Future<AudioPool?> _loadDing(String asset) async {
    try {
      return await AudioPool.createFromAsset(path: asset, maxPlayers: 3);
    } catch (error) {
      debugPrint('Could not load completion sound: $error');
      return null;
    }
  }

  Future<void> _playDing(Future<AudioPool?> source) async {
    try {
      final pool = await source;
      if (mounted) await pool?.start();
    } catch (error) {
      debugPrint('Could not play completion sound: $error');
    }
  }

  @override
  void initState() {
    super.initState();
    unawaited(_alarm);
    unawaited(_ding);
    unawaited(_finish);
    DesktopService.instance.beforeExit = _controller.flushEdits;
    _controller.initialize();
    unawaited(UpdateService.instance.start().catchError((Object e) {
      debugPrint('Update init: $e');
    }));
  }

  @override
  void dispose() {
    unawaited(_alarm.then((pool) async => pool?.dispose()));
    unawaited(_finish.then((pool) async => pool?.dispose()));
    unawaited(_ding.then((pool) async => pool?.dispose()));
    DesktopService.instance.beforeExit = null;
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF4772FA);

    return ValueListenableBuilder<Locale>(
        valueListenable: language,
        builder: (_, locale, __) => ValueListenableBuilder<ThemeMode>(
            valueListenable: _controller.theme,
            builder: (_, mode, child) => MaterialApp(
                  title: tr('如期清单 · OnSchedule', 'OnSchedule'),
                  debugShowCheckedModeBanner: false,
                  locale: locale,
                  supportedLocales: const [
                    Locale('zh', 'CN'),
                    Locale('en', 'US'),
                  ],
                  localizationsDelegates: const [
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  themeMode: mode,
                  theme: ThemeData(
                    useMaterial3: true,
                    colorScheme: ColorScheme.fromSeed(
                      seedColor: seed,
                      brightness: Brightness.light,
                    ),
                    scaffoldBackgroundColor: const Color(0xFFF6F7FB),
                    cardColor: Colors.white,
                    scrollbarTheme: ScrollbarThemeData(
                      thickness: WidgetStateProperty.resolveWith(
                        (states) =>
                            states.contains(WidgetState.hovered) ? 6.0 : 4.0,
                      ),
                      radius: const Radius.circular(8),
                      thumbColor: WidgetStateProperty.resolveWith(
                        (states) => states.contains(WidgetState.hovered)
                            ? Colors.black26
                            : Colors.black12,
                      ),
                      trackVisibility: const WidgetStatePropertyAll(false),
                    ),
                  ),
                  darkTheme: ThemeData(
                    useMaterial3: true,
                    colorScheme: ColorScheme.fromSeed(
                      seedColor: seed,
                      brightness: Brightness.dark,
                    ),
                    scrollbarTheme: ScrollbarThemeData(
                      thickness: WidgetStateProperty.resolveWith(
                        (states) =>
                            states.contains(WidgetState.hovered) ? 6.0 : 4.0,
                      ),
                      radius: const Radius.circular(8),
                      thumbColor: WidgetStateProperty.resolveWith(
                        (states) => states.contains(WidgetState.hovered)
                            ? Colors.white30
                            : Colors.white12,
                      ),
                      trackVisibility: const WidgetStatePropertyAll(false),
                    ),
                  ),
                  home: HomeScreen(controller: _controller),
                )));
  }
}
