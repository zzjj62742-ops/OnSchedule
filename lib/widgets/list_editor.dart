import 'package:flutter/material.dart';
import '../state/app_controller.dart';
import '../models/task_list.dart';

const _listPalette = [
  0xFF4772FA,
  0xFFFF8F00,
  0xFF26A69A,
  0xFFE53935,
  0xFF8E24AA,
  0xFF43A047,
  0xFF546E7A,
];

Future<void> showListEditor(BuildContext context, AppController controller,
    {TaskList? editing}) async {
  var listName = editing?.name ?? '';
  var selectedColor = editing?.colorValue ?? _listPalette.first;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlgState) => AlertDialog(
        title: Text(editing == null ? '新建清单' : '编辑清单'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              initialValue: listName,
              onChanged: (value) => listName = value,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '例如：学习、购物、项目资料',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: _listPalette.map((colorVal) {
                final active = colorVal == selectedColor;
                return GestureDetector(
                  onTap: () => setDlgState(() => selectedColor = colorVal),
                  child: CircleAvatar(
                    radius: 14,
                    backgroundColor: Color(colorVal),
                    child: active
                        ? const Icon(Icons.check, size: 16, color: Colors.white)
                        : null,
                  ),
                );
              }).toList(),
            ),
          ],
        ),
        actions: [
          if (editing != null && editing.id != TaskList.inboxId)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: ctx,
                  builder: (c) => AlertDialog(
                    title: const Text('删除清单'),
                    content: Text(
                      '确定删除清单「${editing.name}」吗？（该清单下的任务会自动移回「收集箱」，不会丢失）',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(c).pop(false),
                        child: const Text('取消'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                        ),
                        onPressed: () => Navigator.of(c).pop(true),
                        child: const Text('确认删除'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await controller.deleteList(editing.id);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                }
              },
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('删除清单'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              if (listName.trim().isEmpty) return;
              if (editing == null) {
                await controller.addList(listName, selectedColor);
              } else {
                await controller.updateList(editing, listName, selectedColor);
              }
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: Text(editing == null ? '创建' : '保存'),
          ),
        ],
      ),
    ),
  );
}
