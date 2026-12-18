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
        const PopupMenuItem(value: 'copy', child: Text('复制')),
        if (save != null)
          const PopupMenuItem(value: 'save', child: Text('另存为…')),
      ]);
  if (!context.mounted) return;
  if (choice == 'copy') copy();
  if (choice == 'save') save?.call();
}
