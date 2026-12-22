import 'package:onschedule/language.dart';
import 'package:flutter/material.dart';
import '../services/update_service.dart';
import '../state/app_controller.dart';
import 'update_panel.dart';

class UpdateBadge extends StatelessWidget {
  const UpdateBadge({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final updates = UpdateService.instance;
    return ListenableBuilder(
        listenable: updates,
        child: child,
        builder: (_, icon) {
          final ready = updates.ready != null;
          return Semantics(
              label: ready ? tr('有新版本可安装', 'Update available') : null,
              child: Badge(
                  isLabelVisible: ready,
                  smallSize: 9,
                  backgroundColor: Colors.red,
                  child: icon));
        });
  }
}

// Keep the task view mounted as progress and installation state change.
class MobileUpdateNotice extends StatefulWidget {
  const MobileUpdateNotice(
      {super.key, required this.controller, required this.child});
  final AppController controller;
  final Widget child;
  @override
  State<MobileUpdateNotice> createState() => _MobileUpdateNoticeState();
}

class _MobileUpdateNoticeState extends State<MobileUpdateNotice> {
  String? _hidden;
  @override
  Widget build(BuildContext context) {
    final updates = UpdateService.instance;
    final colors = Theme.of(context).colorScheme;
    return Column(children: [
      ListenableBuilder(
          listenable: updates,
          builder: (context, _) {
            final version = updates.ready?.version;
            if (version == null ||
                version == _hidden ||
                MediaQuery.viewInsetsOf(context).bottom > 0) {
              return const SizedBox.shrink();
            }
            return Material(
                color: colors.primaryContainer,
                child: SafeArea(
                    bottom: false,
                    child: Padding(
                        padding:
                            const EdgeInsets.only(left: 16, top: 4, bottom: 4),
                        child: Row(children: [
                          Icon(Icons.system_update_rounded,
                              color: colors.onPrimaryContainer),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Semantics(
                                  liveRegion: true,
                                  child: Text(
                                      tr('新版 $version 已下载',
                                          'Version $version downloaded'),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                              color: colors.onPrimaryContainer,
                                              fontWeight: FontWeight.bold)))),
                          const SizedBox(width: 8),
                          FilledButton(
                              style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16)),
                              onPressed: updates.busy
                                  ? null
                                  : () =>
                                      confirmUpdate(context, widget.controller),
                              child: Text(updates.busy
                                  ? tr('准备中', 'Preparing')
                                  : tr('安装', 'Install'))),
                          IconButton(
                              tooltip: tr('收起更新提示', 'Dismiss update'),
                              onPressed: () {
                                setState(() => _hidden = version);
                                ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text(tr('稍后可在「设置与同步」中安装',
                                            'Install later in Settings & sync')),
                                        duration: Duration(seconds: 3)));
                              },
                              icon: const Icon(Icons.close, size: 19),
                              color: colors.onPrimaryContainer)
                        ]))));
          }),
      Expanded(child: widget.child)
    ]);
  }
}
