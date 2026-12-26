import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'support_link.dart';
import 'package:onschedule/language.dart';
import '../services/backup.dart';
import '../services/sync_history.dart';
import '../services/attachment_service.dart';
import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/database_service.dart';
import '../services/desktop_service.dart';
import '../services/settings_service.dart';

import '../state/app_controller.dart';
import 'module_settings_page.dart';
import 'widget_settings_page.dart';
import 'update_panel.dart';
import '../services/reminder_service.dart';

enum PrefPage {
  account,
  modules,
  widgets,
  look,
  language,
  date,
  alerts,
  desktop,
  data,
  update,
  about
}

String prefLabel(PrefPage p) => [
      tr('账号管理', 'Account'),
      tr('功能模块', 'Modules'),
      tr('桌面小组件', 'Home widgets'),
      tr('外观', 'Appearance'),
      tr('语言', 'Language'),
      tr('日期与时间', 'Date & time'),
      tr('声音、提醒与通知', 'Sound & alerts'),
      tr('更多设置', 'More settings'),
      tr('同步与数据管理', 'Sync & data management'),
      tr('检查更新', 'Updates'),
      tr('关于', 'About')
    ][p.index];

Future<void> openSyncSettings(BuildContext context, AppController controller,
    {PrefPage? page}) async {
  final mobile = Theme.of(context).platform == TargetPlatform.android ||
      MediaQuery.sizeOf(context).width < 700;
  final body = page == null
      ? SettingsHub(controller)
      : SyncSettingsDialog(
          controller: controller, fullScreen: mobile, page: page);
  if (mobile) {
    await Navigator.push<void>(
        context,
        MaterialPageRoute(
            builder: (_) => page == null
                ? Scaffold(
                    appBar: AppBar(title: Text(tr('设置', 'Settings'))),
                    body: body)
                : body));
  } else if (page == null) {
    await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
            child: SizedBox(
                width: 520,
                height: 720,
                child: Column(children: [
                  ListTile(
                      title: Text(tr('设置', 'Settings'),
                          style: Theme.of(ctx).textTheme.titleLarge),
                      trailing:
                          CloseButton(onPressed: () => Navigator.pop(ctx))),
                  Expanded(child: body)
                ]))));
  } else {
    await showDialog<void>(context: context, builder: (_) => body);
  }
}

class ProfileIcon extends StatelessWidget {
  final AppController ctrl;
  final double radius;
  const ProfileIcon(this.ctrl, {super.key, this.radius = 18});
  @override
  Widget build(BuildContext context) => CircleAvatar(
      radius: radius,
      foregroundImage:
          ctrl.avatar == null ? null : FileImage(File(ctrl.avatar!)),
      onForegroundImageError: ctrl.avatar == null ? null : (_, __) {},
      child: Icon(Icons.person_rounded, size: radius * 1.25));
}

class SettingsHub extends StatelessWidget {
  final AppController ctrl;
  const SettingsHub(this.ctrl, {super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget card(List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
            color: cs.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(19)),
        child: Column(children: children));
    Widget row(IconData icon, String label, VoidCallback tap, [Color? color]) =>
        ListTile(
            leading: Icon(icon, color: color ?? cs.primary),
            title: Text(label),
            trailing: Icon(Icons.chevron_right, size: 19, color: cs.outline),
            onTap: tap);
    Widget link(PrefPage p, IconData icon) =>
        row(icon, prefLabel(p), () => openSyncSettings(context, ctrl, page: p));
    return ListenableBuilder(
        listenable: ctrl,
        builder: (ctx, _) => ColoredBox(
            color: cs.surfaceContainerLow,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              ListTile(
                  contentPadding: const EdgeInsets.only(bottom: 18),
                  leading: ProfileIcon(ctrl, radius: 28),
                  title: Text(ctrl.nickname,
                      style: Theme.of(context).textTheme.titleLarge),
                  subtitle: Text(tr('累计完成 ${ctrl.completedCount} 项任务',
                      '${ctrl.completedCount} tasks completed')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      openSyncSettings(context, ctrl, page: PrefPage.account)),
              card([
                link(PrefPage.modules, Icons.widgets_outlined),
                link(PrefPage.widgets, Icons.space_dashboard_outlined),
                link(PrefPage.look, Icons.palette_outlined),
                link(PrefPage.language, Icons.translate),
                link(PrefPage.date, Icons.schedule),
                link(PrefPage.alerts, Icons.notifications_none),
                if (Platform.isWindows) link(PrefPage.desktop, Icons.tune)
              ]),
              card([link(PrefPage.data, Icons.inventory_2_outlined)]),
              card([
                row(Icons.favorite_rounded, tr('支持我们', 'Support us'),
                    () => openSupportPage(context), Colors.redAccent),
                row(
                    Icons.help_outline,
                    tr('帮助与反馈', 'Help & feedback'),
                    () => launchUrl(Uri.parse(
                        'https://github.com/zzjj62742-ops/OnSchedule/issues'))),
                link(PrefPage.update, Icons.system_update_alt),
                link(PrefPage.about, Icons.info_outline)
              ]),
              if (Platform.isWindows || Platform.isLinux || Platform.isMacOS)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 8),
                  child: Center(
                    child: Text(
                      ctrl.localApiRunning
                          ? tr('AI 本地联动：已就绪（端口 ${ctrl.localApiPort}）',
                              'AI local link: Ready (port ${ctrl.localApiPort})')
                          : tr('AI 本地联动：未启动', 'AI local link: Offline'),
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: cs.outline),
                    ),
                  ),
                ),
            ])));
  }
}

class SyncSettingsDialog extends StatefulWidget {
  final AppController controller;

  final bool fullScreen;
  final PrefPage page;
  const SyncSettingsDialog(
      {super.key,
      required this.controller,
      this.fullScreen = false,
      this.page = PrefPage.account});

  @override
  State<SyncSettingsDialog> createState() => _SyncSettingsDialogState();
}

class _SyncSettingsDialogState extends State<SyncSettingsDialog> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _folderCtrl;
  late final TextEditingController _userCtrl;
  late final TextEditingController _passCtrl;
  late bool _autoSync;
  late bool _autoStart;
  late bool _silentStart;
  bool _savingStartup = false;
  late bool _minimizeToTray;
  bool _obscurePassword = true;
  bool _saving = false;
  String? _statusText;
  late String name;
  String? image;
  Future<void> pickAvatar() async {
    final selected = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = selected?.files.single.path;
    if (path == null) return;
    final dir = await getApplicationSupportDirectory();
    final file = await File(path)
        .copy('${dir.path}/avatar-${DateTime.now().microsecondsSinceEpoch}');
    if (mounted) setState(() => image = file.path);
  }

  String? _alarmMessage;
  bool _runningRollover = false;
  String? _rolloverMessage;
  bool _canOverlay = false;
  bool _ignoringBatteryOpt = false;

  bool _statusIsError = false;
  bool _resolving = false;
  Future<void> _resolve(
      SyncHistory history, ConflictVersion version, bool restore) async {
    if (_resolving) return;
    setState(() => _resolving = true);
    var copied = false;
    try {
      final missing =
          restore ? await widget.controller.restoreVersion(version) : 0;
      copied = restore;
      await history.resolve(version);
      if (!mounted) return;
      _statusIsError = false;
      _statusText = !restore
          ? tr('已保留当前任务', 'Kept current task')
          : missing > 0
              ? tr('任务已恢复，部分附件原件缺失', 'Restored task. Some files unavailable.')
              : tr('已恢复为新任务，原任务保持不变', 'Restored a separate copy');
    } catch (_) {
      if (!mounted) return;
      _statusIsError = true;
      _statusText = copied
          ? tr('已生成副本，但未能保存处理状态', 'Copy created, but decision was not saved')
          : tr('处理失败，请重试', 'Could not process conflict. Try again.');
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    name = widget.controller.nickname;
    final cfg = widget.controller.webDavConfig;
    _urlCtrl = TextEditingController(text: cfg.serverUrl);
    _folderCtrl = TextEditingController(text: cfg.remoteFolder);
    _userCtrl = TextEditingController(text: cfg.username);
    _passCtrl = TextEditingController(text: cfg.password);
    _autoSync = cfg.autoSync;
    _autoStart = DesktopService.instance.autoStart;
    _silentStart = DesktopService.instance.silentStart;
    _minimizeToTray = DesktopService.instance.minimizeToTray;
    if (Platform.isAndroid && widget.page == PrefPage.alerts) {
      unawaited(widget.controller.refreshNightlyStatusFromNative());
      unawaited(ReminderService.instance.canDrawOverlays().then((ok) {
        if (mounted) setState(() => _canOverlay = ok);
      }));
      unawaited(
        ReminderService.instance.isIgnoringBatteryOptimizations().then((ok) {
          if (mounted) setState(() => _ignoringBatteryOpt = ok);
        }),
      );
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _folderCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  WebDavConfig _buildConfig() {
    return widget.controller.webDavConfig.copyWith(
      serverUrl: _urlCtrl.text.trim(),
      remoteFolder: WebDavConfig.folderOrDefault(_folderCtrl.text),
      username: _userCtrl.text.trim(),
      password: _passCtrl.text.trim(),
      autoSync: _autoSync,
    );
  }

  bool get _changed {
    final a = _buildConfig(), b = widget.controller.webDavConfig;
    return a.serverUrl != b.serverUrl ||
        a.remoteFolder != b.remoteFolder ||
        a.username != b.username ||
        a.password != b.password ||
        a.autoSync != b.autoSync;
  }

  Future<void> _save() async {
    final cfg = _buildConfig();
    if (widget.page == PrefPage.data &&
        _changed &&
        !WebDavConfig.safeEndpoint(cfg.serverUrl)) {
      setState(() {
        _statusIsError = true;
        _statusText =
            tr('请使用 HTTPS 地址（本机调试除外）', 'Use HTTPS except on localhost');
      });
      return;
    }
    setState(() {
      _saving = true;

      _statusText = null;
    });
    try {
      if (widget.page == PrefPage.account) {
        await widget.controller.profile(name.trim(), image);
      } else if (widget.page == PrefPage.data && _changed) {
        await widget.controller.saveWebDavConfig(cfg);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _statusText =
              tr('无法安全保存配置，请检查系统凭据存储', 'Check your system credential storage');
          _statusIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _exportBackup() async {
    try {
      final jsonStr = await widget.controller.exportBackupJson();
      final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final fileName = 'OnSchedule_backup_$stamp.zip';
      final bytes =
          await Backup.pack(jsonStr, AttachmentService.instance.getLocalFile);

      final outputPath = await FilePicker.platform.saveFile(
        dialogTitle: tr('导出如期清单本地备份', 'Export OnSchedule backup'),
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['zip'],
        bytes: bytes,
      );
      if (outputPath == null) return;

      if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
        await File(outputPath).writeAsBytes(bytes, flush: true);
      }
      if (!mounted) return;
      setState(() {
        _statusText = tr('本地备份已导出：$fileName', 'Backup exported: $fileName');
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusText = tr('导出失败：$e', 'Export failed: $e');
        _statusIsError = true;
      });
    }
  }

  Future<void> _importBackup() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        dialogTitle:
            tr('选择如期清单备份文件 (.json / .zip)', 'Choose a backup (.json or .zip)'),
        type: FileType.custom,
        allowedExtensions: const ['json', 'zip'],
        withData: false,
      );
      if (picked == null || picked.files.isEmpty) return;

      final file = picked.files.first;
      if (file.size > Backup.limit + 1024 * 1024) {
        throw const FormatException('Backup too large');
      }
      final bytes = file.bytes ?? await File(file.path!).readAsBytes();
      final zipped = file.name.toLowerCase().endsWith('.zip');
      final backup = Backup.read(bytes, zipped: zipped);
      final count = backup.count, n = backup.files.length;
      final info = zipped
          ? tr('包含 $n 个附件原件。', 'Includes $n files. ')
          : tr('旧版 JSON 不含附件原件。', 'Legacy JSON excludes files. ');
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('确认从备份恢复', 'Restore backup')),
          content: Text(tr(
              '确定要从「${file.name}」恢复 $count 条任务吗？$info同 ID 的任务会被更新为备份内容。',
              'Restore $count tasks from “${file.name}”? $info Matching IDs will be overwritten.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(tr('取消', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(tr('确认恢复', 'Restore')),
            ),
          ],
        ),
      );
      if (confirmed != true) return;

      final msg = await widget.controller.importBackup(backup);
      if (!mounted) return;
      setState(() {
        _statusText = msg;
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusText = tr('恢复失败：$e', 'Restore failed: $e');
        _statusIsError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.page;
    final syncHistory = widget.controller.history;
    final mobile = widget.fullScreen;
    final actions = <Widget>[
      if (p == PrefPage.account || p == PrefPage.data)
        FilledButton(
            onPressed: _saving || (p == PrefPage.account && name.trim().isEmpty)
                ? null
                : _save,
            child: Text(tr('保存设置', 'Save settings')))
    ];
    final feedback = <Widget>[
      if (_statusText != null) ...[
        const SizedBox(height: 6),
        Text(
          _statusText!,
          style: TextStyle(
            fontSize: 12,
            color: _statusIsError ? Colors.redAccent : Colors.green,
          ),
        ),
      ],
    ];
    final form = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (p == PrefPage.account) ...[
          Center(
              child: Column(children: [
            image == null
                ? ProfileIcon(widget.controller, radius: 38)
                : CircleAvatar(
                    radius: 38, backgroundImage: FileImage(File(image!))),
            TextButton(
                onPressed: pickAvatar, child: Text(tr('更换头像', 'Change photo')))
          ])),
          TextFormField(
              initialValue: name,
              onChanged: (v) => setState(() => name = v),
              decoration: InputDecoration(labelText: tr('昵称', 'Nickname'))),
          const SizedBox(height: 16),
          if (mobile) Center(child: Wrap(children: actions))
        ],
        if (p == PrefPage.data) ...[
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(tr('云同步', 'Sync'),
                  style: Theme.of(context).textTheme.titleMedium)),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withAlpha(20),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              tr('坚果云配置说明：登录坚果云网页版 → 右上角账号 → 账户信息 → 安全选项 → 第三方应用管理 → 添加应用密码（不要填登录密码）。',
                  'Nutstore web → Account → Security → Third-party apps. Create an app password for WebDAV.'),
              style: TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _urlCtrl,
            enabled: !_saving,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: tr('WebDAV 服务器地址', 'WebDAV URL'),
              hintText: 'https://dav.jianguoyun.com/dav/',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _userCtrl,
            enabled: !_saving,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: tr('账号（邮箱）', 'Account / email'),
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _passCtrl,
            enabled: !_saving,
            onChanged: (_) => setState(() {}),
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              labelText: tr('WebDAV 应用密码', 'WebDAV app password'),
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('修改任务后自动后台同步', 'Sync after edits')),
            value: _autoSync,
            onChanged: _saving ? null : (v) => setState(() => _autoSync = v),
          ),
          if (syncHistory != null && syncHistory.allowCompatibility)
            ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('已允许兼容写入', 'Compatibility writes allowed')),
                trailing: TextButton(
                    onPressed: () async {
                      try {
                        await syncHistory.setCompatibility(false);
                        if (mounted) setState(() {});
                      } catch (_) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(tr(
                                '撤销失败，请重试', 'Could not revoke. Try again.'))));
                      }
                    },
                    child: Text(tr('撤销授权', 'Revoke')))),
          if (mobile) Center(child: Wrap(children: actions)),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withAlpha(110),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('同步诊断与存储', 'Sync diagnostics & storage'),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 4),
                if (DatabaseService.instance.currentDbPath != null)
                  SelectableText(
                    'DB: ${DatabaseService.instance.currentDbPath}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (syncHistory != null) ...[
                  Text(
                    tr(
                      '待处理冲突：${syncHistory.pending.length} 条',
                      'Pending conflicts: ${syncHistory.pending.length}',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  for (final ev in syncHistory.events.take(3))
                    Text(
                      ev,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ],
            ),
          ),
          const Divider(height: 32),
          Text(tr('备份与恢复', 'Backup & restore'),
              style: Theme.of(context).textTheme.titleMedium),
        ],
        if (p == PrefPage.modules)
          ModuleSettingsPage(controller: widget.controller),
        if (p == PrefPage.widgets)
          WidgetSettingsPage(controller: widget.controller),
        if (p == PrefPage.language)
          DropdownButtonFormField<String>(
              value: language.choice,
              decoration: InputDecoration(
                  labelText: tr('语言 / Language', 'Language / 语言')),
              items: [
                DropdownMenuItem(
                    value: 'system', child: Text(tr('跟随系统', 'System'))),
                const DropdownMenuItem(value: 'zh', child: Text('简体中文')),
                const DropdownMenuItem(value: 'en', child: Text('English'))
              ],
              onChanged: (v) {
                if (v != null) {
                  language.select(v);
                  setState(() {});
                }
              }),
        if (p == PrefPage.look)
          DropdownButtonFormField<ThemeMode>(
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('外观', 'Appearance')),
              value: widget.controller.theme.value,
              items: [
                DropdownMenuItem(
                    value: ThemeMode.system, child: Text(tr('跟随系统', 'System'))),
                DropdownMenuItem(
                    value: ThemeMode.light, child: Text(tr('浅色', 'Light'))),
                DropdownMenuItem(
                    value: ThemeMode.dark, child: Text(tr('深色', 'Dark'))),
              ],
              onChanged: (v) {
                if (v != null) widget.controller.setTheme(v);
              }),
        if (p == PrefPage.date) ...[
          DropdownButtonFormField<int>(
              isExpanded: true,
              decoration: InputDecoration(
                  labelText: tr('截止日默认提醒', 'Due date reminder'),
                  helperText: tr(
                      '仅用于未单独设提醒的任务。早于选定时间截止，或当天错过该时段后新建的任务，会在截止时提醒。',
                      'Only for tasks without reminders. Earlier deadlines and tasks added later use the due time.'),
                  helperMaxLines: mobile ? 8 : 4),
              value: ReminderService.instance.defaultHour,
              items: [
                DropdownMenuItem(
                    value: 6, child: Text(tr('早上 06:00', '06:00'))),
                DropdownMenuItem(
                    value: 7, child: Text(tr('早上 07:00', '07:00'))),
                DropdownMenuItem(
                    value: 8, child: Text(tr('早上 08:00', '08:00'))),
                DropdownMenuItem(value: -1, child: Text(tr('关闭自动提醒', 'Off'))),
              ],
              onChanged: (v) {
                if (v != null) widget.controller.setDueHour(v);
              }),
        ],
        if (p == PrefPage.alerts) ...[
          SwitchListTile(
              title: Text(tr('完成任务提示音', 'Completion sound')),
              value: widget.controller.soundEnabled,
              onChanged: (v) {
                widget.controller.setSound(v);
                setState(() {});
              }),
          if (mobile && Theme.of(context).platform == TargetPlatform.android) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('精确提醒', 'Exact alarms')),
              subtitle: Text(_alarmMessage ??
                  tr('允许「闹钟和提醒」可减少延迟。未授权时仍使用普通提醒。',
                      'Allow alarms to reduce delays. Standard reminders work without permission.')),
              trailing: const Icon(Icons.alarm),
              onTap: () async {
                final ok = await ReminderService.instance
                    .requestExact(widget.controller.allTasks);
                if (!mounted) return;
                setState(() {
                  _alarmMessage = ok
                      ? tr('已启用精确提醒', 'Exact alarms enabled')
                      : tr('精确提醒未启用，继续使用普通提醒', 'Using standard reminders');
                });
              },
            ),
            const Divider(height: 20),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr(
                  '每晚 ${widget.controller.nightlyRolloverTimeLabel} 同步明日系统闹钟',
                  'Daily ${widget.controller.nightlyRolloverTimeLabel} system alarm sync')),
              subtitle: Text(tr(
                '每天定时提醒清理昨日由如期清单设定的系统闹钟，并按明日日程更新闹钟（仅处理带“如期 · ”标记的闹钟）。',
                'Daily prompt to clear yesterday\'s OnSchedule alarms and set tomorrow\'s.',
              )),
              value: widget.controller.nightlyRolloverEnabled,
              onChanged: (v) async {
                await widget.controller.setNightlyRolloverEnabled(v);
                if (mounted) setState(() {});
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: widget.controller.nightlyRolloverEnabled,
              title: Text(tr('每晚同步时间', 'Daily sync time')),
              subtitle: Text(tr(
                '默认 20:00，点击可改成 21:00、22:00 或任意时刻',
                'Default 20:00. Tap to pick any time.',
              )),
              trailing: Text(
                widget.controller.nightlyRolloverTimeLabel,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: widget.controller.nightlyRolloverEnabled
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outline,
                    ),
              ),
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(
                    hour: widget.controller.nightlyRolloverHour,
                    minute: widget.controller.nightlyRolloverMinute,
                  ),
                );
                if (picked == null) return;
                await widget.controller
                    .setNightlyRolloverTime(picked.hour, picked.minute);
                if (mounted) setState(() {});
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('后台自动设置权限', 'Background alarm permission')),
              subtitle: Text(
                _canOverlay
                    ? tr(
                        '已开启：到点将直接在后台清理旧闹钟并设定明日系统闹钟（无需点击通知）。',
                        'Enabled: system alarms roll over automatically in the background.',
                      )
                    : tr(
                        '未开启：Android 10+ 会拦截后台拉起系统闹钟。点此开启「显示在其他应用上层」即可全自动执行。',
                        'Off: tap to allow overlay permission so alarms roll over automatically without tapping notifications.',
                      ),
              ),
              trailing: Icon(
                _canOverlay ? Icons.check_circle_outline : Icons.open_in_new,
                color: _canOverlay ? Colors.green : null,
              ),
              onTap: () async {
                await ReminderService.instance.openOverlaySettings();
                await Future<void>.delayed(const Duration(milliseconds: 600));
                final ok = await ReminderService.instance.canDrawOverlays();
                if (mounted) setState(() => _canOverlay = ok);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('省电白名单（无限制）', 'Battery optimization exemption')),
              subtitle: Text(
                _ignoringBatteryOpt
                    ? tr(
                        '已加入白名单：系统不会冻结 20:00 后台定时同步。',
                        'Exempted: system will not freeze background alarm sync.',
                      )
                    : tr(
                        '未开启：国产机型可能冻结后台定时任务。点此设为「无限制」以保证按时自动设闹钟。',
                        'Not exempted: tap to allow unrestricted background battery usage.',
                      ),
              ),
              trailing: Icon(
                _ignoringBatteryOpt
                    ? Icons.check_circle_outline
                    : Icons.battery_saver_outlined,
                color: _ignoringBatteryOpt ? Colors.green : null,
              ),
              onTap: () async {
                await ReminderService.instance
                    .requestIgnoreBatteryOptimizations();
                await Future<void>.delayed(const Duration(milliseconds: 600));
                final ok = await ReminderService.instance
                    .isIgnoringBatteryOptimizations();
                if (mounted) setState(() => _ignoringBatteryOpt = ok);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                tr('自启动与后台弹出界面（国产机型必开）', 'Autostart & background popup'),
              ),
              subtitle: Text(
                tr(
                  '小米/HyperOS、OPPO、vivo、华为等请点此进入应用信息，同时开启「自启动」与「后台弹出界面」权限。',
                  'On MIUI/HyperOS, ColorOS, OriginOS, or EMUI, open app info and enable Autostart and Background pop-up.',
                ),
              ),
              trailing: const Icon(Icons.open_in_new),
              onTap: () async {
                await ReminderService.instance.openAppDetailsSettings();
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: !_runningRollover,
              title: Text(tr('立即同步今明系统闹钟', 'Sync today & tomorrow alarms now')),
              subtitle: Text(
                _rolloverMessage ??
                    widget.controller.nightlyLastSummary ??
                    tr(
                      '当前托管 ${widget.controller.nightlyManagedCount} 个闹钟（含今日剩余与明日任务）',
                      '${widget.controller.nightlyManagedCount} managed alarms (today remaining & tomorrow)',
                    ),
              ),
              trailing: _runningRollover
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync),
              onTap: () async {
                setState(() => _runningRollover = true);
                try {
                  final res = await widget.controller
                      .runNightlyRollover(includeToday: true);
                  if (!mounted) return;
                  setState(() {
                    _rolloverMessage = res.errors.isEmpty
                        ? tr(
                            '已清理 ${res.dismissed} 个旧闹钟，新设 ${res.created} 个今明闹钟（保留 ${res.skippedExisting} 个）',
                            'Cleared ${res.dismissed}, set ${res.created} (${res.skippedExisting} kept)',
                          )
                        : tr(
                            '已清理 ${res.dismissed} 个，新设 ${res.created} 个，${res.errors.length} 个未完成',
                            'Cleared ${res.dismissed}, set ${res.created}, ${res.errors.length} failed',
                          );
                  });
                } finally {
                  if (mounted) setState(() => _runningRollover = false);
                }
              },
            ),
          ],
        ],
        if (p == PrefPage.update) UpdatePanel(widget.controller),
        if (p == PrefPage.about) ...[
          Text('如期清单 · OnSchedule 4.1.2'),
          Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => showLicensePage(
                    context: context, applicationName: 'OnSchedule'),
                child: Text(tr('第三方许可', 'Third-party licenses')),
              )),
        ],
        if (p == PrefPage.data)
          ListenableBuilder(
              listenable: Listenable.merge(
                  [widget.controller, widget.controller.syncChanges]),
              builder: (context, _) {
                final ctrl = widget.controller;
                final history = ctrl.history;
                final versions = history?.pending ?? <ConflictVersion>[];
                return Column(children: [
                  if (versions.isNotEmpty)
                    ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(tr('冲突版本 · ${versions.length}',
                            'Conflicts · ${versions.length}')),
                        children: [
                          for (final v in versions)
                            Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(v.task.title),
                                      subtitle: Text(
                                          "${DateFormat('MM-dd HH:mm').format(v.task.updatedAt.toLocal())}  ${v.task.notes}",
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis)),
                                  Wrap(children: [
                                    TextButton(
                                        onPressed: _resolving
                                            ? null
                                            : () =>
                                                _resolve(history!, v, false),
                                        child: Text(tr('不恢复', 'Skip'))),
                                    TextButton(
                                        onPressed: _resolving
                                            ? null
                                            : () => _resolve(history!, v, true),
                                        child: Text(tr('恢复副本', 'Restore copy')))
                                  ])
                                ])
                        ])
                ]);
              }),
        if (p == PrefPage.desktop && Platform.isWindows) ...[
          const Divider(),
          Padding(
            padding: EdgeInsets.only(top: 4, bottom: 2),
            child: Text(
              tr('Windows 桌面设置', 'Windows desktop'),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('开机自动启动', 'Launch at login')),
            subtitle: Text(DesktopService.instance.temporaryInstall
                ? tr('请先将程序解压到固定目录', 'Extract to a permanent folder first')
                : tr('登录 Windows 时自动运行如期清单', 'Run OnSchedule at login')),
            value: _autoStart,
            onChanged:
                _savingStartup || DesktopService.instance.temporaryInstall
                    ? null
                    : (v) async {
                        setState(() => _savingStartup = true);
                        try {
                          await DesktopService.instance.setAutoStart(v);
                          if (mounted) setState(() => _autoStart = v);
                        } finally {
                          if (mounted) setState(() => _savingStartup = false);
                        }
                      },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('静默启动', 'Start hidden')),
            subtitle: Text(!_autoStart
                ? tr('开启「开机自动启动」后可设置', 'Enable launch at login first')
                : _silentStart
                    ? tr('开机时只显示托盘图标，后台同步和提醒照常运行',
                        'Start in tray with reminders and sync')
                    : tr('开机时显示主窗口', 'Show window at login')),
            value: _autoStart && _silentStart,
            onChanged: !_autoStart || _savingStartup
                ? null
                : (v) async {
                    setState(() => _savingStartup = true);
                    try {
                      final saved =
                          await DesktopService.instance.setSilentStart(v);
                      if (!saved) throw StateError('Save failed');
                      if (mounted) setState(() => _silentStart = v);
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(tr('静默启动设置保存失败，请重试',
                                'Could not save startup setting'))));
                      }
                    } finally {
                      if (mounted) setState(() => _savingStartup = false);
                    }
                  },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('关闭窗口时最小化到系统托盘', 'Minimize to tray on close')),
            subtitle: Text(tr(
                '点右上角 × 不退出，右键托盘图标可彻底退出', 'Right-click the tray icon to quit')),
            value: _minimizeToTray,
            onChanged: (v) async {
              setState(() => _minimizeToTray = v);
              await DesktopService.instance.setMinimizeToTray(v);
            },
          ),
        ],
        if (p == PrefPage.data) ...[
          Padding(
            padding: EdgeInsets.only(top: 4, bottom: 8),
            child: Text(
              tr('完整备份（ZIP，含附件，最大 128 MiB）',
                  'ZIP backup with files (128 MiB max)'),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          OverflowBar(
            spacing: 10,
            overflowSpacing: 8,
            alignment: MainAxisAlignment.start,
            overflowAlignment: OverflowBarAlignment.start,
            children: [
              OutlinedButton.icon(
                onPressed: _saving ? null : _exportBackup,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: Text(tr('导出本地备份', 'Export backup')),
              ),
              OutlinedButton.icon(
                onPressed: _saving ? null : _importBackup,
                icon: const Icon(Icons.upload_outlined, size: 18),
                label: Text(tr('导入备份并恢复', 'Import and restore')),
              ),
            ],
          ),
        ],
        ...feedback,
      ],
    );
    if (mobile) {
      return Scaffold(
        appBar: AppBar(title: Text(prefLabel(p))),
        body: SafeArea(
            top: false,
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              child: Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: form)),
            )),
      );
    }
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.tune),
          SizedBox(width: 8),
          Expanded(child: Text(prefLabel(p))),
        ],
      ),
      content: SizedBox(width: 460, child: SingleChildScrollView(child: form)),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: Text(tr('关闭', 'Close'))),
        ...actions,
      ],
    );
  }
}
