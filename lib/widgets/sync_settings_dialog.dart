import 'package:url_launcher/url_launcher.dart';
import 'package:onschedule/language.dart';
import '../services/backup.dart';
import '../services/attachment_service.dart';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/desktop_service.dart';
import '../services/settings_service.dart';
import '../services/webdav_client.dart';
import '../state/app_controller.dart';
import 'update_panel.dart';
import '../services/reminder_service.dart';

Future<void> openSyncSettings(
    BuildContext context, AppController controller) async {
  final platform = Theme.of(context).platform;
  final mobile =
      platform == TargetPlatform.android || platform == TargetPlatform.iOS;
  final settings =
      SyncSettingsDialog(controller: controller, fullScreen: mobile);
  if (mobile) {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => settings));
  } else {
    await showDialog<void>(context: context, builder: (_) => settings);
  }
}

class SyncSettingsDialog extends StatefulWidget {
  final AppController controller;

  final bool fullScreen;
  const SyncSettingsDialog(
      {super.key, required this.controller, this.fullScreen = false});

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
  bool _testing = false;
  String? _statusText;
  bool _syncFeedback = false;
  String? _alarmMessage;

  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    final cfg = widget.controller.webDavConfig;
    _urlCtrl = TextEditingController(text: cfg.serverUrl);
    _folderCtrl = TextEditingController(text: cfg.remoteFolder);
    _userCtrl = TextEditingController(text: cfg.username);
    _passCtrl = TextEditingController(text: cfg.password);
    _autoSync = cfg.autoSync;
    _autoStart = DesktopService.instance.autoStart;
    _silentStart = DesktopService.instance.silentStart;
    _minimizeToTray = DesktopService.instance.minimizeToTray;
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

  Future<void> _testConnection() async {
    _syncFeedback = true;
    final cfg = _buildConfig();
    if (!cfg.isConfigured) {
      setState(() {
        _statusText = tr(
            '请先填完服务器地址、账号和应用密码', 'Enter server URL, account and app password');
        _statusIsError = true;
      });
      return;
    }
    setState(() {
      _testing = true;
      _statusText = tr('正在测试连接…', 'Testing…');
      _statusIsError = false;
    });

    final client = WebDavClient(
      baseUrl: cfg.serverUrl,
      username: cfg.username,
      password: cfg.password,
    );
    try {
      await client.testConnection();
      if (!mounted) return;
      setState(() {
        _statusText = tr('连接成功！可以直接保存并同步。', 'Connected. Save to sync.');
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusText = '$e';
        _statusIsError = true;
      });
    } finally {
      client.close();
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _saveAndSync() async {
    final cfg = _buildConfig();
    _syncFeedback = true;
    _folderCtrl.text = cfg.remoteFolder;
    setState(() {
      _testing = true;
      _statusText = tr('正在保存…', 'Saving…');
      _statusIsError = false;
    });
    try {
      await widget.controller.saveWebDavConfig(cfg);
      if (!mounted) return;
      if (!cfg.isConfigured) {
        Navigator.of(context).pop();
        return;
      }
      setState(
          () => _statusText = tr('正在同步任务与附件…', 'Syncing tasks and files…'));
      final res = await widget.controller.syncNow();
      if (!mounted) return;
      setState(() {
        _statusText = res.message;
        _statusIsError = !res.success;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusText = tr('保存或同步失败，$e', 'Save or sync failed: $e');
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _testing = false);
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
        _syncFeedback = false;
        _statusText = tr('本地备份已导出：$fileName', 'Backup exported: $fileName');
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _syncFeedback = false;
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
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;

      final file = picked.files.first;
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
        _syncFeedback = false;
        _statusText = msg;
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _syncFeedback = false;
        _statusText = tr('恢复失败：$e', 'Restore failed: $e');
        _statusIsError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lastSync = widget.controller.webDavConfig.lastSyncAt;
    final lastSyncStr = lastSync != null
        ? DateFormat('yyyy-MM-dd HH:mm:ss').format(lastSync.toLocal())
        : tr('尚未同步', 'Never synced');

    final mobile = widget.fullScreen;
    final actions = <Widget>[
      OutlinedButton(
        onPressed: _testing ? null : _testConnection,
        child: Text(tr('测试连接', 'Test')),
      ),
      FilledButton.icon(
        onPressed: _testing ? null : _saveAndSync,
        icon: _testing
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.sync, size: 18),
        label: Text(tr('保存并立即同步', 'Save & sync')),
      ),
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
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
            isExpanded: true,
            decoration: InputDecoration(
                labelText: tr('截止日默认提醒', 'Due date reminder'),
                helperText: tr('仅用于未单独设提醒的任务。早于选定时间截止，或当天错过该时段后新建的任务，会在截止时提醒。',
                    'Only for tasks without reminders. Earlier deadlines and tasks added later use the due time.'),
                helperMaxLines: mobile ? 8 : 4),
            value: ReminderService.instance.defaultHour,
            items: [
              DropdownMenuItem(value: 6, child: Text(tr('早上 06:00', '06:00'))),
              DropdownMenuItem(value: 7, child: Text(tr('早上 07:00', '07:00'))),
              DropdownMenuItem(value: 8, child: Text(tr('早上 08:00', '08:00'))),
              DropdownMenuItem(value: -1, child: Text(tr('关闭自动提醒', 'Off'))),
            ],
            onChanged: (v) {
              if (v != null) widget.controller.setDueHour(v);
            }),
        if (mobile && Theme.of(context).platform == TargetPlatform.android)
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
        UpdatePanel(widget.controller),
        ListTile(
            leading: const Icon(Icons.favorite_border),
            title: Text(tr('支持如期清单', 'Support OnSchedule')),
            trailing: const Icon(Icons.open_in_new),
            onTap: () async {
              final uri = Uri.https('zzjj62742-ops.github.io', '/OnSchedule/', {
                'lang': language.value.languageCode
              }).replace(fragment: 'support');
              try {
                if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
                  return;
                }
              } catch (_) {}
              if (context.mounted) {
                showDialog<void>(
                    context: context,
                    builder: (_) =>
                        AlertDialog(content: SelectableText(uri.toString())));
              }
            }),
        const Divider(),
        if (mobile)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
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
          decoration: InputDecoration(
            labelText: tr('WebDAV 服务器地址', 'WebDAV URL'),
            hintText: 'https://dav.jianguoyun.com/dav/',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _folderCtrl,
          decoration: InputDecoration(
            labelText: tr('同步文件夹名', 'Sync folder'),
            hintText: WebDavConfig.defaultFolder,
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _userCtrl,
          decoration: InputDecoration(
            labelText: tr('坚果云账号（邮箱）', 'Account / email'),
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _passCtrl,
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
          subtitle: Text(tr('上次成功：$lastSyncStr', 'Last success: $lastSyncStr')),
          value: _autoSync,
          onChanged: (v) => setState(() => _autoSync = v),
        ),
        if (mobile) ...[
          if (_syncFeedback) ...feedback,
          const SizedBox(height: 8),
          OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 10,
              overflowSpacing: 8,
              children: actions),
          const SizedBox(height: 10),
        ],
        ListenableBuilder(
            listenable: Listenable.merge(
                [widget.controller, widget.controller.syncChanges]),
            builder: (context, _) {
              final ctrl = widget.controller;
              final history = ctrl.history;
              final versions = history?.versions ?? [];
              return Column(children: [
                ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(tr('同步记录', 'Sync history')),
                    subtitle: Text(ctrl.isSyncing
                        ? tr('正在同步…', 'Syncing…')
                        : ctrl.syncStatusMessage ?? tr('最近 30 次', 'Last 30')),
                    children: [
                      for (final line in history?.events ?? <String>[])
                        ListTile(dense: true, title: Text(line))
                    ]),
                if (versions.isNotEmpty)
                  ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(tr('冲突版本 · ${versions.length}',
                          'Conflicts · ${versions.length}')),
                      children: [
                        for (final t in versions)
                          ListTile(
                              title: Text(t.title),
                              subtitle: Text(
                                  '${DateFormat("MM-dd HH:mm").format(t.updatedAt.toLocal())}  ${t.notes}',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis),
                              trailing: TextButton(
                                  onPressed: () async {
                                    await ctrl.restoreVersion(t);
                                    if (mounted) {
                                      setState(() {
                                        _syncFeedback = false;
                                        _statusText = tr('已恢复为新任务，原任务保持不变',
                                            'Restored a separate copy');
                                        _statusIsError = false;
                                      });
                                    }
                                  },
                                  child: Text(tr('恢复副本', 'Restore copy'))))
                      ])
              ]);
            }),
        if (!mobile && Platform.isWindows) ...[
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
        const Divider(),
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
              onPressed: _testing ? null : _exportBackup,
              icon: const Icon(Icons.download_outlined, size: 18),
              label: Text(tr('导出本地备份', 'Export backup')),
            ),
            OutlinedButton.icon(
              onPressed: _testing ? null : _importBackup,
              icon: const Icon(Icons.upload_outlined, size: 18),
              label: Text(tr('从备份恢复', 'Restore backup')),
            ),
          ],
        ),
        if (!mobile || !_syncFeedback) ...feedback,
      ],
    );
    if (mobile) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('设置与同步', 'Settings & sync'))),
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
          Icon(Icons.cloud_sync_outlined),
          SizedBox(width: 8),
          Expanded(child: Text(tr('设置与同步', 'Settings & sync'))),
        ],
      ),
      content: SizedBox(width: 460, child: SingleChildScrollView(child: form)),
      actions: [
        TextButton(
            onPressed: _testing ? null : () => Navigator.of(context).pop(),
            child: Text(tr('关闭', 'Close'))),
        ...actions,
      ],
    );
  }
}
