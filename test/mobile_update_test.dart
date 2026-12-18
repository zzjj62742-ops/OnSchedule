import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tickflow/state/app_controller.dart';
import 'package:tickflow/services/update_service.dart';
import 'package:tickflow/widgets/mobile_update_notice.dart';
import 'package:tickflow/widgets/update_panel.dart';

void main() {
  testWidgets(
      'ready update stays visible until dismissed, badge and settings persist',
      (tester) async {
    final ctrl = AppController();
    final updates = UpdateService.instance;
    addTearDown(() {
      ctrl.dispose();
      updates.ready = null;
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

    await render();
    expect(find.text('安装'), findsNothing);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
    updates.ready = UpdateAsset('4.1.0', '', Uri(), 100);
    // Simulate the final notification after package verification.
    // ignore: invalid_use_of_protected_member
    updates.notifyListeners();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('新版 4.1.0 已下载'), findsOneWidget);
    await tester.tap(find.text('安装'));
    await tester.pumpAndSettle();
    expect(find.text('更新到 4.1.0'), findsOneWidget);
    await tester.tap(find.text('稍后'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('收起更新提示'));
    await tester.pumpAndSettle();
    expect(find.text('安装'), findsNothing);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
    expect(find.text('安装新版 4.1.0'), findsOneWidget);
    updates.ready = UpdateAsset('4.2.0', '', Uri(), 100);
    // Simulate the final notification after package verification.
    // ignore: invalid_use_of_protected_member
    updates.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('新版 4.2.0 已下载'), findsOneWidget);
  });
}
