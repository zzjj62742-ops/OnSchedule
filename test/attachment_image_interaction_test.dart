import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/attachment_item.dart';
import 'package:onschedule/models/task_item.dart';
import 'package:onschedule/models/task_list.dart';
import 'package:onschedule/services/attachment_service.dart';
import 'package:onschedule/services/database_service.dart';
import 'package:onschedule/services/file_drag.dart';
import 'package:onschedule/state/app_controller.dart';
import 'package:onschedule/widgets/image_viewer_page.dart';
import 'package:onschedule/widgets/task_detail_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// 1x1 transparent PNG
final _tinyPng = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test('normalizeWindowsDragPath converts forward slashes to backslashes', () {
    expect(
      normalizeWindowsDragPath('C:/Users/test/a/b.png'),
      r'C:\Users\test\a\b.png',
    );
  });

  testWidgets('TaskDetailPanel disables mouse swipe and supports side clicks',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    late Directory dir;
    late File img1;
    late File img2;
    late Database handle;
    late AppController ctrl;
    final now = DateTime.now().toUtc();
    final task = TaskItem(
      id: 'task-img-1',
      listId: TaskList.inboxId,
      title: 'Image task',
      createdAt: now,
      updatedAt: now,
    );

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('ons-img-test');
      img1 = File('${dir.path}/img1.png');
      img2 = File('${dir.path}/img2.png');
      await img1.writeAsBytes(_tinyPng, flush: true);
      await img2.writeAsBytes(_tinyPng, flush: true);
      AttachmentService.instance.setAttachmentsDirForTest(dir);

      handle =
          await DatabaseService.openStore(databaseFactoryFfi, inMemoryDatabasePath);
      final db = DatabaseService.withDatabase(handle);
      await db.upsertTask(task);
      await db.upsertAttachment(
        AttachmentItem(
          id: 'att-1',
          taskId: task.id,
          remoteName: 'img1.png',
          fileName: 'img1.png',
          fileSize: _tinyPng.length,
          isImage: true,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.upsertAttachment(
        AttachmentItem(
          id: 'att-2',
          taskId: task.id,
          remoteName: 'img2.png',
          fileName: 'img2.png',
          fileSize: _tinyPng.length,
          isImage: true,
          createdAt: now.add(const Duration(seconds: 1)),
          updatedAt: now.add(const Duration(seconds: 1)),
        ),
      );
      ctrl = AppController(database: db);
      await ctrl.initialize();
    });

    addTearDown(() async {
      dragFileOverride = null;
      AttachmentService.instance.setAttachmentsDirForTest(null);
      ctrl.dispose();
      await handle.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    String? draggedPath;
    dragFileOverride = (path) => draggedPath = path;

    tester.view.physicalSize = const Size(500, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 420,
            height: 1000,
            child: TaskDetailPanel(controller: ctrl, task: task),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(Image), findsWidgets);

    final isDesktop =
        Platform.isWindows || Platform.isMacOS || Platform.isLinux;
    final pageView = tester.widget<PageView>(find.byType(PageView));
    if (isDesktop) {
      expect(pageView.physics, isA<NeverScrollableScrollPhysics>());
    }
    expect(find.text('1 / 2'), findsOneWidget);

    if (isDesktop) {
      final center = tester.getCenter(find.byType(Image).first);
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.down(center);
      await tester.pump();
      await gesture.moveBy(const Offset(-40, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-120, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Mouse drag must NOT swipe pages.
      expect(find.text('1 / 2'), findsOneWidget);
      if (Platform.isWindows) {
        expect(draggedPath, normalizeWindowsDragPath(img1.absolute.path));
      }

      // Clicking right side arrow advances to page 2.
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('2 / 2'), findsOneWidget);

      // Clicking left side arrow returns to page 1.
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('1 / 2'), findsOneWidget);
    }

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('ImageViewerDialog disables mouse swipe and supports side clicks',
      (tester) async {
    late Directory dir;
    late File img1;
    late File img2;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('ons-viewer-test');
      img1 = File('${dir.path}/v1.png');
      img2 = File('${dir.path}/v2.png');
      await img1.writeAsBytes(_tinyPng, flush: true);
      await img2.writeAsBytes(_tinyPng, flush: true);
    });
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImageViewerDialog(
            files: [img1, img2],
            titles: const ['v1.png', 'v2.png'],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final isDesktop =
        Platform.isWindows || Platform.isMacOS || Platform.isLinux;
    final pageView = tester.widget<PageView>(find.byType(PageView));
    if (isDesktop) {
      expect(pageView.physics, isA<NeverScrollableScrollPhysics>());
    }
    expect(find.text('1 / 2'), findsOneWidget);

    if (isDesktop) {
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('2 / 2'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('1 / 2'), findsOneWidget);
    }
  });
}
