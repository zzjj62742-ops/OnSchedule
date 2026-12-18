import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tickflow/state/app_controller.dart';
import 'package:tickflow/widgets/sync_settings_dialog.dart';

void main() {
  for (final mobile in [true, false]) {
    testWidgets(
        mobile
            ? 'Android opens settings as a scrollable page'
            : 'Windows keeps settings in a dialog', (tester) async {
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
      expect(find.text('设置与同步'), findsOneWidget);
      expect(find.byType(AlertDialog), mobile ? findsNothing : findsOneWidget);
      expect(find.text('关闭'), mobile ? findsNothing : findsOneWidget);
      if (mobile) {
        expect(find.byType(BackButton), findsOneWidget);
        expect(find.text('精确提醒'), findsOneWidget);
        expect(find.text('保存并立即同步').hitTestable(), findsNothing);
        await tester.ensureVisible(find.text('WebDAV 服务器地址'));
        await tester.pumpAndSettle();
        await tester.showKeyboard(find.byType(TextField).first);
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('测试连接'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('测试连接'));
        await tester.pumpAndSettle();
        expect(find.text('请先填完服务器地址、账号和应用密码'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
      } else {
        await tester.tap(find.text('关闭'));
      }
      await tester.pumpAndSettle();
      expect(find.text('设置与同步'), findsNothing);
    });
  }
}
