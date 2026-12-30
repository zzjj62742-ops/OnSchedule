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
      await tester.tap(find.text('语言'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('跟随系统').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('English').last);
      await tester.pumpAndSettle();
      expect(find.text('Language'), findsOneWidget);

      expect(
          (await SharedPreferences.getInstance()).getString('language'), 'en');
      await tester.tap(find.text('English').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('简体中文').last);
      await tester.pumpAndSettle();
      expect(language.value.languageCode, 'zh');
      expect(find.text('语言'), findsWidgets);
      Future<void> page(String name) async {
        if (mobile) {
          await tester.pageBack();
        } else {
          await tester.tap(find.text('关闭'));
        }
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text(name), 200,
            scrollable: find.descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
      }

      await page('声音、提醒与通知');
      if (mobile) {
        expect(find.text('精确提醒'), findsOneWidget);
        await tester.pageBack();
      } else {
        if (Platform.isWindows) await page('更多设置');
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
      final data = find.text('同步与数据管理');
      await tester.ensureVisible(data);
      await tester.pumpAndSettle();
      await tester.tap(data);
      await tester.pumpAndSettle();
      expect(find.text('WebDAV 服务器地址'), findsOneWidget);
      expect(find.text('昵称'), findsNothing);
      expect(find.text('保存设置'), findsOneWidget);
      expect(find.text('导出本地备份'), findsOneWidget);
      expect(find.text('导入备份并恢复'), findsOneWidget);
      if (mobile) {
        await tester.pageBack();
      } else {
        await tester.tap(find.text('关闭'));
      }
      await tester.pumpAndSettle();
      final profile = find.byType(ProfileIcon);
      await tester.scrollUntilVisible(profile, -200,
          scrollable: find.descendant(
              of: find.byType(ListView), matching: find.byType(Scrollable)));
      await tester.pumpAndSettle();
      await tester.tap(profile);
      await tester.pumpAndSettle();
      expect(find.text('昵称'), findsOneWidget);
      expect(find.text('保存设置'), findsOneWidget);
      expect(find.text('WebDAV 服务器地址'), findsNothing);
    });
  }
}
