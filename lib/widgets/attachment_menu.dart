import 'package:onschedule/language.dart';
import 'package:flutter/material.dart';

Future<void> attachmentMenu(
    BuildContext context, Offset position, VoidCallback copy,
    {VoidCallback? save}) async {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final point = overlay.globalToLocal(position);
  final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
          point & const Size(1, 1), Offset.zero & overlay.size),
      items: [
        PopupMenuItem(value: 'copy', child: Text(tr('复制', 'Copy'))),
        if (save != null)
          PopupMenuItem(value: 'save', child: Text(tr('另存为…', 'Save as…'))),
      ]);
  if (!context.mounted) return;
  if (choice == 'copy') copy();
  if (choice == 'save') save?.call();
}
