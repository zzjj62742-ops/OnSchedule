import 'package:flutter/material.dart';

Future<void> attachmentMenu(
    BuildContext context, Offset position, VoidCallback copy,
    {VoidCallback? open}) async {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final point = overlay.globalToLocal(position);
  final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
          point & const Size(1, 1), Offset.zero & overlay.size),
      items: [
        if (open != null) const PopupMenuItem(value: 'open', child: Text('打开')),
        const PopupMenuItem(value: 'copy', child: Text('复制')),
      ]);
  if (!context.mounted) return;
  if (choice == 'copy') copy();
  if (choice == 'open') open?.call();
}
