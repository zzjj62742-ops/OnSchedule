import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/note_item.dart';
import 'package:onschedule/state/app_controller.dart';
import 'package:onschedule/widgets/note_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('NoteItem and NoteCategory round-trip JSON and merge by updatedAt', () {
    final c1 = NoteCategory(
      id: 'cat1',
      name: '日常',
      updatedAt: DateTime.utc(2026, 12, 30, 1),
    );
    expect(NoteCategory.fromJson(c1.toJson()).name, '日常');

    final n1 = NoteItem(
      id: 'n1',
      title: '散步',
      content: '今天晚霞很好看',
      categoryId: 'cat1',
      colorHue: 42.0,
      imageNames: const ['note_a.png'],
      isPinned: true,
      createdAt: DateTime.utc(2026, 12, 30, 1),
      updatedAt: DateTime.utc(2026, 12, 30, 1),
    );
    final restored = NoteItem.fromJson(n1.toJson());
    expect(restored.title, '散步');
    expect(restored.content, '今天晚霞很好看');
    expect(restored.categoryId, 'cat1');
    expect(restored.imageNames, ['note_a.png']);
    expect(restored.isPinned, isTrue);

    final newer = n1.copyWith(
      content: '更新内容',
      updatedAt: DateTime.utc(2026, 12, 30, 5),
    );
    final merged = NoteItem.merge([n1], [newer]);
    expect(merged.single.content, '更新内容');
  });

  testWidgets('NoteView renders notes, filters by category and preserves notes when deleting category',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController();
    addTearDown(ctrl.dispose);
    final now = DateTime.now().toUtc();
    await ctrl.saveNoteCategory(
      NoteCategory(id: 'c1', name: '灵感', updatedAt: now),
    );
    await ctrl.saveNote(
      NoteItem(
        id: 'n1',
        title: '灵感一条',
        content: '想写个小工具',
        categoryId: 'c1',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await ctrl.saveNote(
      NoteItem(
        id: 'n2',
        content: '未分类随笔内容',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await tester.pumpWidget(MaterialApp(home: NoteView(controller: ctrl)));
    await tester.pumpAndSettle();

    expect(find.text('灵感一条'), findsOneWidget);
    expect(find.text('未分类随笔内容'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '灵感'));
    await tester.pumpAndSettle();
    expect(find.text('灵感一条'), findsOneWidget);
    expect(find.text('未分类随笔内容'), findsNothing);

    await ctrl.deleteNoteCategory('c1');
    await tester.pumpAndSettle();
    expect(ctrl.activeNotes.any((n) => n.id == 'n1' && n.categoryId == null), isTrue);
  });
}
