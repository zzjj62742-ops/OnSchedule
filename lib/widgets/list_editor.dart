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

class ColorOrbit extends StatefulWidget {
  const ColorOrbit(this.value, this.change, {super.key, this.open = false});
  final int value;
  final ValueChanged<int> change;
  final bool open;
  @override
  State<ColorOrbit> createState() => _Orbit();
}

class _Orbit extends State<ColorOrbit> {
  late bool open = widget.open;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
      duration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 400),
      curve: Curves.easeOutCubic,
      tween: Tween(begin: 0, end: open ? 1 : 0),
      builder: (context, t, _) => SizedBox(
          height: 52 + 164 * t,
          width: 216,
          child: Stack(alignment: Alignment.center, children: [
            for (var i = 0; i < palette.length; i++)
              Transform.translate(
                  offset: Offset.fromDirection(
                      i * math.pi / 6 - 1.57 - (1 - t) * math.pi, 86 * t),
                  child: Transform.scale(
                      scale: t,
                      child: IconButton(
                          tooltip: i == 11
                              ? tr('默认颜色', 'Default color')
                              : tr('颜色 ${i + 1}', 'Color ${i + 1}'),
                          onPressed: () {
                            widget.change(palette[i]);
                            setState(() => open = false);
                          },
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                              width: 42, height: 42),
                          icon: CircleAvatar(
                              radius: 16,
                              backgroundColor: palette[i] == 0
                                  ? TaskList.neutral(context)
                                  : Color(palette[i]),
                              child: widget.value == palette[i]
                                  ? const Icon(Icons.check,
                                      color: Colors.white, size: 19)
                                  : null)))),
            IconButton(
                tooltip: tr('选择颜色', 'Choose color'),
                onPressed: () => setState(() => open = !open),
                icon: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(colors: [
                          for (final c in palette.take(11)) Color(c),
                          Color(palette.first)
                        ])),
                    child: Center(
                        child: CircleAvatar(
                            radius: 11,
                            backgroundColor: widget.value == 0
                                ? TaskList.neutral(context)
                                : Color(widget.value)))))
          ])));
}

Future<void> showListEditor(BuildContext context, AppController ctrl,
    {TaskList? editing, bool colors = false}) async {
  if (editing?.id == TaskList.inboxId) return;
  var name = editing?.name ?? '', color = editing?.colorValue ?? 0;
  final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
          builder: (ctx, refresh) => AlertDialog(
                  title: Text(editing == null
                      ? tr('新建清单', 'New list')
                      : colors
                          ? tr('修改颜色', 'Change color')
                          : tr('重命名', 'Rename')),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (!colors)
                      TextFormField(
                          initialValue: name,
                          autofocus: true,
                          decoration: InputDecoration(
                              hintText: tr('清单名称', 'List name')),
                          onChanged: (v) => refresh(() => name = v)),
                    if (editing == null || colors)
                      ColorOrbit(color, (v) => refresh(() => color = v),
                          open: colors)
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
    for (final (i, label) in [
      tr('修改颜色', 'Change color'),
      tr('重命名', 'Rename'),
      tr('删除', 'Delete')
    ].indexed)
      PopupMenuItem(
          value: i,
          child: Row(children: [
            Icon(
                [
                  Icons.palette_outlined,
                  Icons.edit_outlined,
                  Icons.delete_outline
                ][i],
                color: i == 2 ? Colors.red : null),
            const SizedBox(width: 10),
            Text(label)
          ]))
  ]);
  if (!context.mounted || result == null) return;
  if (result != 2) {
    await showListEditor(context, ctrl, editing: list, colors: result == 0);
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
