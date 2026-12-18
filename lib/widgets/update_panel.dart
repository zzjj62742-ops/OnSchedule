import 'dart:io';
import 'package:flutter/material.dart';
import '../services/update_service.dart';
import '../state/app_controller.dart';

Future<void> confirmUpdate(BuildContext context, AppController ctrl) async {
  final updates = UpdateService.instance;
  if (updates.ready == null || updates.busy) return;
  final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
              title: Text('更新到 ${updates.ready!.version}'),
              content: Text(Platform.isWindows
                  ? '如期清单将关闭并重新打开。请先保存未提交的编辑并结束专注计时。'
                  : '将打开系统安装界面，请确认安装。若系统提示需要允许此来源，请按系统提示操作后重试。'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('稍后')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(Platform.isWindows ? '重启更新' : '安装更新')),
              ]));
  if (!context.mounted || ok != true) return;
  if (ctrl.isSyncing) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('同步进行中，请稍后在设置里更新')));
    return;
  }
  if (Platform.isWindows) {
    final nav = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
            canPop: false,
            child: AlertDialog(
                content: Row(children: [
              CircularProgressIndicator(),
              SizedBox(width: 18),
              Expanded(child: Text('正在检查安装包，完成后将自动重启…'))
            ]))));
    try {
      await updates.install();
    } finally {
      if (nav.mounted) nav.pop();
    }
  } else {
    await updates.install();
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(updates.message)));
  }
}

class UpdatePanel extends StatelessWidget {
  final AppController controller;
  const UpdatePanel(this.controller, {super.key});
  @override
  Widget build(BuildContext context) {
    final updates = UpdateService.instance;
    return ListenableBuilder(
        listenable: updates,
        builder: (_, child) => Column(children: [
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('自动下载更新'),
                  subtitle: Text('当前版本 ${updates.current} · 使用当前网络下载，安装前确认'),
                  value: updates.automatic,
                  onChanged:
                      updates.current.isEmpty ? null : updates.setAutomatic),
              if (Theme.of(context).platform == TargetPlatform.android &&
                  updates.ready != null)
                SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: updates.busy
                          ? null
                          : () => confirmUpdate(context, controller),
                      icon: const Icon(Icons.system_update_rounded),
                      label: Text(updates.busy
                          ? '正在准备安装…'
                          : '安装新版 ${updates.ready!.version}'),
                    ))
              else
                Row(children: [
                  Expanded(
                      child: Text(updates.message,
                          style: Theme.of(context).textTheme.bodySmall)),
                  TextButton(
                      onPressed: updates.busy || updates.current.isEmpty
                          ? null
                          : updates.ready == null
                              ? updates.check
                              : () => confirmUpdate(context, controller),
                      child: Text(updates.ready == null
                          ? '检查更新'
                          : Platform.isWindows
                              ? '重启更新'
                              : '安装更新'))
                ])
            ]));
  }
}
