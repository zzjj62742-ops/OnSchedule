import 'package:onschedule/language.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import '../services/update_service.dart';
import '../state/app_controller.dart';

Future<bool> confirmDownload(BuildContext context, UpdateAsset asset) async {
  if (!context.mounted) return false;
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr(
              '发现新版 ${asset.version}', 'Version ${asset.version} available')),
          content: SingleChildScrollView(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${(asset.size / 1048576).toStringAsFixed(1)} MB'),
              if (asset.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(asset.notes),
              ],
              const SizedBox(height: 12),
              Text(
                  Platform.isWindows
                      ? tr('请先保存编辑并结束专注计时。安装包校验通过后，应用将自动更新并重启。',
                          'Save edits and finish focus sessions first. The app will update and restart after verification.')
                      : tr('校验通过后将打开系统安装界面，请按提示确认安装。',
                          'After verification, confirm installation in Android.'),
                  style: Theme.of(ctx).textTheme.bodySmall),
            ],
          )),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tr('暂缓更新', 'Later'))),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(Platform.isWindows
                    ? tr('更新并重启', 'Update and restart')
                    : tr('安装更新', 'Install update'))),
          ],
        ),
      ) ??
      false;
}

Future<void> confirmUpdate(BuildContext context, AppController ctrl) async {
  final updates = UpdateService.instance;
  if (updates.busy) return;
  UpdateAsset? accepted;
  final ready = updates.ready;
  if (ready == null) {
    final nav = Navigator.of(context, rootNavigator: true);
    DialogRoute<void>? progress;
    try {
      await updates.check((asset) async {
        if (!await confirmDownload(context, asset)) return false;
        if (!context.mounted) return false;
        accepted = asset;
        progress = DialogRoute<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => PopScope(
                canPop: false,
                child: ListenableBuilder(
                    listenable: updates,
                    builder: (_, child) => AlertDialog(
                            content: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              Text(updates.message),
                              const SizedBox(height: 16),
                              const LinearProgressIndicator()
                            ])))));
        nav.push(progress!);
        return true;
      });
    } finally {
      final route = progress;
      if (route != null && route.isActive && nav.mounted) {
        nav.removeRoute(route);
      }
    }
  } else if (await confirmDownload(context, ready)) {
    accepted = ready;
  } else if (Platform.isWindows) {
    await updates.defer(ready.version);
    return;
  }
  if (!context.mounted ||
      accepted == null ||
      !identical(accepted, updates.ready) ||
      updates.busy) {
    return;
  }
  if (ctrl.isSyncing) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr('同步进行中，请稍后在设置里更新',
            'Sync in progress. Update later in Settings.'))));
    return;
  }
  if (Platform.isWindows) {
    final nav = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PopScope(
            canPop: false,
            child: AlertDialog(
                content: Row(children: [
              CircularProgressIndicator(),
              SizedBox(width: 18),
              Expanded(
                  child: Text(tr(
                      '正在检查安装包，完成后将自动重启…', 'Checking package before restart…')))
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

Future<void> _showInstalledNotes(BuildContext context, String version) async {
  final changes =
      installedNotes(await rootBundle.loadString('CHANGELOG.md'), version);
  if (!context.mounted) return;
  await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
            title:
                Text(tr('版本 $version 更新说明', 'Version $version release notes')),
            content: SingleChildScrollView(
                child: Text(
                    changes.isEmpty
                        ? tr('此版本暂无更新说明', 'No release notes')
                        : changes,
                    style: const TextStyle(height: 1.5))),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr('关闭', 'Close')))
            ],
          ));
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
                  title: Text(tr('自动下载更新', 'Auto-download updates')),
                  subtitle: Text(Platform.isWindows
                      ? tr('启动时和运行期间每小时检查新版。关闭自动下载仍会提示更新。',
                          'Checks at startup and hourly. Notices remain on when automatic downloads are off.')
                      : tr('开启后在后台下载新版，安装前仍需确认。手动检查时先询问。',
                          'Use current network. Ask before installing.')),
                  value: updates.automatic,
                  onChanged:
                      updates.current.isEmpty ? null : updates.setAutomatic),
              if (updates.current.isNotEmpty)
                Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                          tr('当前版本 ${updates.current}',
                              'Version ${updates.current}'),
                          style: Theme.of(context).textTheme.bodySmall),
                      TextButton(
                          onPressed: () =>
                              _showInstalledNotes(context, updates.current),
                          child: Text(tr('更新说明', 'Release notes')))
                    ]),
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
                          ? tr('正在准备安装…', 'Preparing…')
                          : tr('安装新版 ${updates.ready!.version}',
                              'Install ${updates.ready!.version}')),
                    ))
              else
                Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(updates.message,
                          style: Theme.of(context).textTheme.bodySmall),
                      TextButton(
                          onPressed: updates.busy || updates.current.isEmpty
                              ? null
                              : () => confirmUpdate(context, controller),
                          child: Text(updates.ready == null
                              ? tr('检查更新', 'Check for updates')
                              : Platform.isWindows
                                  ? tr('查看更新', 'View update')
                                  : tr('安装更新', 'Install update')))
                    ])
            ]));
  }
}
