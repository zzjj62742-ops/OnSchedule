import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../language.dart';
import '../models/task_list.dart';
import '../state/app_controller.dart';

const palette = [
  0xffec525c,
  0xfff58b36,
  0xffeab321,
  0xff89bf45,
  0xff28b880,
  0xff13b2bf,
  0xff428df4,
  0xff5665eb,
  0xff9662de,
  0xffd653bd,
  0xffac7964,
  0
];

Widget _colorDot(BuildContext context, int value,
    {bool selected = false, bool rainbow = false}) {
  final color = value == 0 ? TaskList.neutral(context) : Color(value);
  final size = rainbow ? 40.0 : 34.0;
  if (rainbow) {
    Widget blend(Alignment center, Color hue) => DecoratedBox(
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
                center: center, radius: .86, colors: [hue, hue.withAlpha(0)])));
    return SizedBox.square(
        dimension: size,
        child: Stack(fit: StackFit.expand, children: [
          const DecoratedBox(
              decoration: BoxDecoration(
                  shape: BoxShape.circle, color: Color(0xff9460fe))),
          blend(const Alignment(-.68, .56), const Color(0xff08dcca)),
          blend(const Alignment(-.73, -.43), const Color(0xff368bff)),
          blend(const Alignment(.64, .68), const Color(0xffffe855)),
          blend(const Alignment(.65, -.5), const Color(0xffff546e)),
          blend(const Alignment(0, -.78), const Color(0xffeb63ff)),
        ]));
  }
  return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      child: selected
          ? const Icon(Icons.check_rounded, color: Colors.white, size: 22)
          : null);
}

Future<int?> _pickColor(BuildContext context, int value) => showDialog<int>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => Center(
        child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox.square(
                dimension: 264,
                child: TweenAnimationBuilder<double>(
                    duration: Duration(
                        milliseconds:
                            MediaQuery.disableAnimationsOf(ctx) ? 0 : 400),
                    curve: Curves.easeOutCubic,
                    tween: Tween(begin: 0, end: 1),
                    builder: (context, t, _) =>
                        Stack(alignment: Alignment.center, children: [
                          for (final (i, c) in palette.indexed)
                            Transform.translate(
                                offset: Offset.fromDirection(
                                    i * 2 * math.pi / palette.length -
                                        math.pi / 2 -
                                        (1 - t) * math.pi,
                                    104 * t),
                                child: Transform.scale(
                                    scale: t,
                                    child: Material(
                                        type: MaterialType.transparency,
                                        child: IconButton(
                                            tooltip: c == 0
                                                ? tr('默认颜色', 'Default color')
                                                : tr('颜色 ${i + 1}',
                                                    'Color ${i + 1}'),
                                            padding: EdgeInsets.zero,
                                            constraints:
                                                const BoxConstraints.tightFor(
                                                    width: 48, height: 48),
                                            onPressed: () =>
                                                Navigator.pop(ctx, c),
                                            icon: _colorDot(ctx, c,
                                                selected: c == value))))),
                          Material(
                              type: MaterialType.transparency,
                              child: IconButton(
                                  tooltip: tr('取消', 'Cancel'),
                                  onPressed: () => Navigator.pop(ctx),
                                  icon: _colorDot(ctx, value, rainbow: true)))
                        ]))))));

Future<void> showListEditor(BuildContext context, AppController ctrl,
    {TaskList? editing, bool colors = false}) async {
  if (editing?.id == TaskList.inboxId) return;
  var name = editing?.name ?? '', color = editing?.colorValue ?? 0;
  if (colors && editing != null) {
    final picked = await _pickColor(context, color);
    if (picked != null && picked != color) {
      await ctrl.updateList(editing, name, picked);
    }
    return;
  }
  final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
          builder: (ctx, refresh) => AlertDialog(
                  title: Text(editing == null
                      ? tr('新建清单', 'New list')
                      : tr('重命名', 'Rename')),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextFormField(
                        initialValue: name,
                        autofocus: true,
                        decoration:
                            InputDecoration(hintText: tr('清单名称', 'List name')),
                        onChanged: (v) => refresh(() => name = v)),
                    if (editing == null)
                      IconButton(
                          tooltip: tr('选择颜色', 'Choose color'),
                          icon: _colorDot(ctx, color, rainbow: color == 0),
                          onPressed: () async {
                            FocusScope.of(ctx).unfocus();
                            final picked = await _pickColor(ctx, color);
                            if (ctx.mounted && picked != null) {
                              refresh(() => color = picked);
                            }
                          })
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(tr('取消', 'Cancel'))),
                    FilledButton(
                        onPressed: name.trim().isEmpty
                            ? null
                            : () => Navigator.pop(ctx, true),
                        child: Text(tr('保存', 'Save')))
                  ])));
  if (ok == true) {
    if (editing == null) {
      await ctrl.addList(name.trim(), color);
    } else {
      await ctrl.updateList(editing, name.trim(), color);
    }
  }
}

Future<void> listMenu(BuildContext context, AppController ctrl, TaskList list,
    Offset point) async {
  if (list.id == TaskList.inboxId) return;
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final pos = RelativeRect.fromRect(
      overlay.globalToLocal(point) & Size.zero, Offset.zero & overlay.size);
  final result = await showMenu<int>(context: context, position: pos, items: [
    for (final (i, label)
        in [tr('重命名', 'Rename'), tr('样式', 'Style'), tr('删除', 'Delete')].indexed)
      PopupMenuItem(
          value: i,
          child: Row(children: [
            if (i == 1)
              SizedBox.square(
                  dimension: IconTheme.of(context).size ?? 24,
                  child: Center(
                      child: SizedBox.square(
                          dimension: 18,
                          child: _colorDot(context, 0, rainbow: true))))
            else
              Icon(i == 0 ? Icons.edit_outlined : Icons.delete_outline,
                  color: i == 2 ? Colors.red : const Color(0xFF4772FA)),
            const SizedBox(width: 10),
            Text(label)
          ]))
  ]);
  if (!context.mounted || result == null) return;
  if (result != 2) {
    await showListEditor(context, ctrl, editing: list, colors: result == 1);
    return;
  }
  final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
              title: Text(tr('删除「${list.name}」？', 'Delete ${list.name}?')),
              content: Text(
                  tr('其中的任务将移到默认清单。', 'Tasks will move to the default list.')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(tr('取消', 'Cancel'))),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(tr('删除', 'Delete')))
              ]));
  if (ok == true) await ctrl.deleteList(list.id);
}
