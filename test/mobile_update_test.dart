import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/state/app_controller.dart';
import 'package:onschedule/services/update_service.dart';
import 'package:onschedule/widgets/mobile_update_notice.dart';
import 'package:onschedule/widgets/update_panel.dart';

void main() {
  testWidgets(
      'desktop notice persists without downloading and returns for newer releases',
      (tester) async {
    final updates = UpdateService.instance;
    final ctrl = AppController();
    addTearDown(() {
      updates.reportAvailable(null);
      ctrl.dispose();
    });

    updates.reportAvailable('4.0.1');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: MobileUpdateNotice(
                desktop: true, controller: ctrl, child: const Text('tasks')))));
    await tester.pump(const Duration(seconds: 15));
    expect(find.text('发现新版本 4.0.1'), findsOneWidget);
    expect(find.text('查看更新'), findsOneWidget);
    expect(updates.ready, isNull);
    await tester.tap(find.byTooltip('收起更新提示'));
    await tester.pumpAndSettle();
    expect(find.text('查看更新'), findsNothing);
    updates.reportAvailable('4.0.2');
    await tester.pump();
    expect(find.text('发现新版本 4.0.2'), findsOneWidget);
  });
  testWidgets('download prompt waits for explicit choice', (tester) async {
    await tester
        .pumpWidget(const MaterialApp(home: Scaffold(body: Text('start'))));
    for (final accept in [false, true]) {
      final result = confirmDownload(tester.element(find.text('start')),
          UpdateAsset('4.0.0', '', Uri(), 1048576, notes: '新版说明'));
      await tester.pumpAndSettle();
      expect(find.text('新版说明'), findsOneWidget);
      await tester.tap(find.text(accept ? '更新并安装' : '暂缓更新'));
      await tester.pumpAndSettle();
      expect(await result, accept);
    }
  });
  testWidgets(
      'deferring hides the notice and badge until a newer version arrives',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController();
    final updates = UpdateService.instance;
    addTearDown(() {
      ctrl.dispose();
      updates.ready = null;
      updates.current = '';
    });
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Future<void> render() async {
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: Scaffold(
              body: MobileUpdateNotice(
                  controller: ctrl,
                  child: Column(children: [
                    const UpdateBadge(child: Icon(Icons.menu)),
                    UpdatePanel(ctrl),
                  ])))));
      await tester.pumpAndSettle();
    }

    final spec = await rootBundle.loadString('pubspec.yaml');
    updates.current = RegExp(r'^version: (\d+\.\d+\.\d+)', multiLine: true)
        .firstMatch(spec)![1]!;
    await render();
    await tester.tap(find.text('更新说明'));
    await tester.pumpAndSettle();
    expect(
        find.text(installedNotes(
            await rootBundle.loadString('CHANGELOG.md'), updates.current)),
        findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('自动下载更新'), findsNothing);
    expect(find.text('安装'), findsNothing);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
    updates.ready =
        UpdateAsset('4.1.0', '', Uri(), 100, notes: '• 更新说明测试\n' * 60);
    // Simulate the final notification after package verification.
    // ignore: invalid_use_of_protected_member
    updates.notifyListeners();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('新版 4.1.0 已下载'), findsOneWidget);
    await tester.tap(find.text('安装'));
    await tester.pumpAndSettle();
    expect(find.text('发现新版 4.1.0'), findsOneWidget);
    expect(find.text('立即下载'), findsNothing);
    expect(find.textContaining('更新说明测试'), findsOneWidget);
    expect(find.text('暂缓更新').hitTestable(), findsOneWidget);
    await tester.tap(find.text('暂缓更新'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('收起更新提示'), findsNothing);
    expect(find.text('安装'), findsNothing);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
    expect(find.text('安装新版 4.1.0'), findsOneWidget);
    updates.ready = UpdateAsset('4.2.0', '', Uri(), 100);
    // Simulate the final notification after package verification.
    // ignore: invalid_use_of_protected_member
    updates.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('新版 4.2.0 已下载'), findsOneWidget);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
  });
}
