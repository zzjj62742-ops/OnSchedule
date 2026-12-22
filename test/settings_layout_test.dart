import 'package:onschedule/language.dart';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/state/app_controller.dart';
import 'package:onschedule/widgets/sync_settings_dialog.dart';

void main() {
  for (final mobile in [true, false]) {
    testWidgets(
        mobile
            ? 'Android opens settings as a scrollable page'
            : 'Windows keeps settings in a dialog', (tester) async {
      language.choice = 'system';
      language.value = const Locale('zh', 'CN');
      SharedPreferences.setMockInitialValues({});
      final ctrl = AppController();
      addTearDown(ctrl.dispose);
      await tester.binding.setSurfaceSize(
          mobile ? const Size(320, 640) : const Size(1024, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData(
              platform:
                  mobile ? TargetPlatform.android : TargetPlatform.windows),
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(mobile ? 1.35 : 1)),
              child: child!),
          home: Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                      onPressed: () => openSyncSettings(context, ctrl),
                      child: const Text('open'))))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('跟随系统').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('English').last);
      await tester.pumpAndSettle();
      expect(find.text('Settings & sync'), findsOneWidget);
      expect(find.text('Support OnSchedule'), findsOneWidget);
      expect(
          (await SharedPreferences.getInstance()).getString('language'), 'en');
      await tester.tap(find.text('English').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('简体中文').last);
      await tester.pumpAndSettle();
      expect(language.value.languageCode, 'zh');
      expect(find.text('设置与同步'), findsOneWidget);
      expect(find.byType(AlertDialog), mobile ? findsNothing : findsOneWidget);
      expect(find.text('关闭'), mobile ? findsNothing : findsOneWidget);
      if (mobile) {
        expect(find.text('静默启动'), findsNothing);
        expect(find.byType(BackButton), findsOneWidget);
        expect(find.text('精确提醒'), findsOneWidget);
        expect(find.text('保存并立即同步').hitTestable(), findsNothing);
        await tester.ensureVisible(find.text('WebDAV 服务器地址'));
        await tester.pumpAndSettle();
        await tester.showKeyboard(find.byType(TextField).first);
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        expect(find.text('测试连接'), findsNothing);
        expect(find.text('保存'), findsNothing);
        await tester.enterText(
            find.byType(TextField).first, 'https://example.com/');
        await tester.pumpAndSettle();
        expect(find.text('保存'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
      } else {
        if (Platform.isWindows) {
          SharedPreferences.setMockInitialValues({});
          expect(find.text('静默启动'), findsOneWidget);
          final toggle = find.widgetWithText(SwitchListTile, '静默启动');
          await tester.ensureVisible(toggle);
          await tester.pumpAndSettle();
          for (final value in [false, true]) {
            await tester.tap(toggle);
            await tester.pumpAndSettle();
            expect(tester.widget<SwitchListTile>(toggle).value, value);
            expect(
                (await SharedPreferences.getInstance())
                    .getBool('desktop_silent_start'),
                value);
          }
          expect(tester.getTopLeft(find.text('静默启动')).dy,
              greaterThan(tester.getTopLeft(find.text('开机自动启动')).dy));
        }
        await tester.tap(find.text('关闭'));
      }
      await tester.pumpAndSettle();
      expect(find.text('设置与同步'), findsNothing);
    });
  }
}
