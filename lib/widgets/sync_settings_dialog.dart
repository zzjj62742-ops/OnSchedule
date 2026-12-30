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

import '../models/nav_module.dart';
import '../state/app_controller.dart';
import 'module_settings_page.dart';
import 'widget_settings_page.dart';
import 'update_panel.dart';
import '../services/built_in_alarm_service.dart';
import '../services/reminder_service.dart';
import 'countdown_view.dart';

enum PrefPage {
  account,
  modules,
  widgets,
  look,
  language,
  date,
  alerts,
  holidays,
  taskSettings,
  calendarSettings,
  courseSettings,
  focusSettings,
  matrixSettings,
  habitSettings,
  noteSettings,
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
      tr('节日提醒', 'Holiday alerts'),
      tr('任务设置', 'Task settings'),
      tr('日历设置', 'Calendar settings'),
      tr('课表设置', 'Timetable settings'),
      tr('番茄钟设置', 'Focus settings'),
      tr('四象限设置', 'Matrix settings'),
      tr('习惯打卡设置', 'Habit settings'),
      tr('随笔设置', 'Notes settings'),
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

class SettingsHub extends StatefulWidget {
  final AppController ctrl;
  const SettingsHub(this.ctrl, {super.key});

  @override
  State<SettingsHub> createState() => _SettingsHubState();
}

class _SettingsHubState extends State<SettingsHub> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final cs = Theme.of(context).colorScheme;

    Widget sectionLabel(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
          ),
        );

    Widget card(List<Widget> children) => Container(
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(19),
          ),
          child: Column(children: children),
        );

    Widget row(
      IconData icon,
      String label,
      VoidCallback tap, {
      Color? color,
      String? subtitle,
    }) =>
        ListTile(
          leading: Icon(icon, color: color ?? cs.primary),
          title: Text(label),
          subtitle: subtitle != null
              ? Text(
                  subtitle,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                )
              : null,
          trailing: Icon(Icons.chevron_right, size: 19, color: cs.outline),
          onTap: tap,
        );

    Widget link(PrefPage p, IconData icon) =>
        row(icon, prefLabel(p), () => openSyncSettings(context, ctrl, page: p));

    final searchItems = <({
      PrefPage page,
      IconData icon,
      String category,
      String keywords,
    })>[
      (
        page: PrefPage.account,
        icon: Icons.person_outline,
        category: tr('同步与数据', 'Sync & data'),
        keywords: '账号 昵称 头像 account profile nickname avatar',
      ),
      (
        page: PrefPage.modules,
        icon: Icons.widgets_outlined,
        category: tr('外观与模块', 'Appearance & modules'),
        keywords: '功能模块 导航 排序 隐藏 课表 番茄钟 四象限 倒数纪念日 modules nav reorder',
      ),
      (
        page: PrefPage.widgets,
        icon: Icons.space_dashboard_outlined,
        category: tr('外观与模块', 'Appearance & modules'),
        keywords: '桌面小组件 手机 widget home screen countdown pin',
      ),
      (
        page: PrefPage.look,
        icon: Icons.palette_outlined,
        category: tr('外观与模块', 'Appearance & modules'),
        keywords: '外观 主题 深色 浅色 夜间 跟随系统 theme dark light appearance',
      ),
      (
        page: PrefPage.language,
        icon: Icons.translate,
        category: tr('外观与模块', 'Appearance & modules'),
        keywords: '语言 中文 英文 language english chinese',
      ),
      (
        page: PrefPage.alerts,
        icon: Icons.alarm_outlined,
        category: tr('闹钟与提醒', 'Alarms & alerts'),
        keywords:
            '声音 提醒 通知 闹钟 任务闹钟 课表闹钟 全屏 响铃 铃声 震动 测试响铃 精确提醒 省电 白名单 alarm sound ringtone fullscreen test exact battery',
      ),
      (
        page: PrefPage.holidays,
        icon: Icons.celebration_outlined,
        category: tr('各模块设置', 'Module settings'),
        keywords:
            '节日 法定节假日 常见节日 农历 节气 倒数日 提前7天 提前3天 收纳 holiday festival lunar countdown',
      ),
      (
        page: PrefPage.taskSettings,
        icon: Icons.check_box_outlined,
        category: tr('各模块设置', 'Module settings'),
        keywords: '任务设置 礼花 特效 睡前 心情 复盘 周报 月报 年报 闹钟 task confetti evening review mood',
      ),
      (
        page: PrefPage.calendarSettings,
        icon: Icons.calendar_month_outlined,
        category: tr('各模块设置', 'Module settings'),
        keywords: '日历设置 周视图 月视图 农历 倒数 calendar weekly lunar',
      ),
      (
        page: PrefPage.courseSettings,
        icon: Icons.school_outlined,
        category: tr('各模块设置', 'Module settings'),
        keywords: '课表设置 课前闹钟 今日课表 横幅 course timetable banner',
      ),
      (
        page: PrefPage.focusSettings,
        icon: Icons.timer_outlined,
        category: tr('各模块设置', 'Module settings'),
        keywords: '番茄钟设置 专注时长 短休息 自动休息 正计时 focus break stopwatch',
      ),
      (
        page: PrefPage.matrixSettings,
        icon: Icons.grid_view_rounded,
        category: tr('各模块设置', 'Module settings'),
        keywords: '四象限设置 默认范围 今天 本周 全部 matrix range',
      ),
      (
        page: PrefPage.habitSettings,
        icon: Icons.track_changes_rounded,
        category: tr('各模块设置', 'Module settings'),
        keywords: '习惯打卡设置 每日提醒 habit reminder',
      ),
      (
        page: PrefPage.noteSettings,
        icon: Icons.sticky_note_2_outlined,
        category: tr('各模块设置', 'Module settings'),
        keywords: '随笔设置 便签 双列 单列 卡片排版 notes two column',
      ),
      (
        page: PrefPage.date,
        icon: Icons.schedule,
        category: tr('闹钟与提醒', 'Alarms & alerts'),
        keywords: '日期 时间 自动提醒 默认提醒 早上 date time morning default hour',
      ),
      (
        page: PrefPage.data,
        icon: Icons.inventory_2_outlined,
        category: tr('同步与数据', 'Sync & data'),
        keywords:
            '同步 数据 WebDAV 坚果云 备份 恢复 导出 导入 冲突 日志 sync backup restore zip webdav conflict',
      ),
      if (Platform.isWindows)
        (
          page: PrefPage.desktop,
          icon: Icons.tune,
          category: tr('系统与关于', 'System & about'),
          keywords: '更多设置 开机自启 静默启动 托盘 桌面 startup silent tray windows',
        ),
      (
        page: PrefPage.update,
        icon: Icons.system_update_alt,
        category: tr('系统与关于', 'System & about'),
        keywords: '检查更新 版本 升级 update version',
      ),
      (
        page: PrefPage.about,
        icon: Icons.info_outline,
        category: tr('系统与关于', 'System & about'),
        keywords: '关于 许可 开源 about license',
      ),
    ];

    final q = _query.trim().toLowerCase();
    final matched = q.isEmpty
        ? const <({
            PrefPage page,
            IconData icon,
            String category,
            String keywords,
          })>[]
        : searchItems
            .where((item) =>
                prefLabel(item.page).toLowerCase().contains(q) ||
                item.category.toLowerCase().contains(q) ||
                item.keywords.toLowerCase().contains(q))
            .toList();

    return ListenableBuilder(
      listenable: ctrl,
      builder: (ctx, _) => ColoredBox(
        color: cs.surfaceContainerLow,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: cs.surfaceContainerLowest,
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  hintText: tr('搜索设置项…', 'Search settings...'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: tr('清除', 'Clear'),
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                ),
              ),
            ),
            Expanded(
              child: q.isNotEmpty
                  ? (matched.isEmpty
                      ? Center(
                          child: Text(
                            tr('未找到匹配的设置项', 'No matching settings'),
                            style: TextStyle(color: cs.onSurfaceVariant),
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            card([
                              for (final item in matched)
                                row(
                                  item.icon,
                                  prefLabel(item.page),
                                  () => openSyncSettings(
                                    context,
                                    ctrl,
                                    page: item.page,
                                  ),
                                  subtitle: item.category,
                                ),
                            ]),
                          ],
                        ))
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        ListTile(
                          contentPadding: const EdgeInsets.only(bottom: 14),
                          leading: ProfileIcon(ctrl, radius: 28),
                          title: Text(
                            ctrl.nickname,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          subtitle: Text(
                            tr('累计完成 ${ctrl.completedCount} 项任务',
                                '${ctrl.completedCount} tasks completed'),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => openSyncSettings(
                            context,
                            ctrl,
                            page: PrefPage.account,
                          ),
                        ),
                        sectionLabel(tr('外观与模块', 'Appearance & modules')),
                        card([
                          link(PrefPage.modules, Icons.widgets_outlined),
                          link(
                              PrefPage.widgets, Icons.space_dashboard_outlined),
                          link(PrefPage.look, Icons.palette_outlined),
                          link(PrefPage.language, Icons.translate),
                        ]),
                        sectionLabel(tr('闹钟与提醒', 'Alarms & alerts')),
                        card([
                          link(PrefPage.alerts, Icons.alarm_outlined),
                          link(PrefPage.date, Icons.schedule),
                        ]),
                        sectionLabel(tr('同步与数据', 'Sync & data')),
                        card([
                          link(PrefPage.data, Icons.inventory_2_outlined),
                        ]),
                        sectionLabel(tr('各模块设置', 'Module settings')),
                        card([
                          for (final m in ctrl.enabledModules)
                            if (m == NavModule.tasks)
                              link(PrefPage.taskSettings,
                                  Icons.check_box_outlined)
                            else if (m == NavModule.calendar)
                              link(PrefPage.calendarSettings,
                                  Icons.calendar_month_outlined)
                            else if (m == NavModule.courses)
                              link(PrefPage.courseSettings,
                                  Icons.school_outlined)
                            else if (m == NavModule.focus)
                              link(PrefPage.focusSettings, Icons.timer_outlined)
                            else if (m == NavModule.matrix)
                              link(PrefPage.matrixSettings,
                                  Icons.grid_view_rounded)
                            else if (m == NavModule.countdown)
                              link(PrefPage.holidays,
                                  Icons.celebration_outlined)
                            else if (m == NavModule.habits)
                              link(PrefPage.habitSettings,
                                  Icons.track_changes_rounded)
                            else if (m == NavModule.notes)
                              link(PrefPage.noteSettings,
                                  Icons.sticky_note_2_outlined),
                        ]),
                        sectionLabel(tr('系统与关于', 'System & about')),
                        card([
                          if (Platform.isWindows)
                            link(PrefPage.desktop, Icons.tune),
                          row(
                            Icons.favorite_rounded,
                            tr('支持我们', 'Support us'),
                            () => openSupportPage(context),
                            color: Colors.redAccent,
                          ),
                          row(
                            Icons.help_outline,
                            tr('帮助与反馈', 'Help & feedback'),
                            () => launchUrl(Uri.parse(
                                'https://github.com/zzjj62742-ops/OnSchedule/issues')),
                          ),
                          link(PrefPage.update, Icons.system_update_alt),
                          link(PrefPage.about, Icons.info_outline),
                        ]),
                        if (Platform.isWindows ||
                            Platform.isLinux ||
                            Platform.isMacOS)
                          Padding(
                            padding: const EdgeInsets.only(top: 4, bottom: 8),
                            child: Center(
                              child: Text(
                                ctrl.localApiRunning
                                    ? tr('AI 本地联动：已就绪（端口 ${ctrl.localApiPort}）',
                                        'AI local link: Ready (port ${ctrl.localApiPort})')
                                    : tr('AI 本地联动：未启动',
                                        'AI local link: Offline'),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: cs.outline),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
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
      unawaited(widget.controller.refreshBuiltInAlarmsNow());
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
        if (p == PrefPage.holidays)
          HolidaySettingsContent(controller: widget.controller),
        if (p == PrefPage.taskSettings) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('完成任务礼花特效', 'Completion confetti')),
            subtitle: Text(tr('勾选完成任务时播放轻量礼花', 'Show confetti when completing tasks')),
            value: widget.controller.syncedPrefs.taskConfettiEnabled,
            onChanged: (v) => widget.controller.updateSyncedPrefs(
              widget.controller.syncedPrefs.copyWith(taskConfettiEnabled: v),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('任务完成音效', 'Completion sound')),
            subtitle: Text(tr('勾选完成任务及全部完成时播放提示音', 'Play sound when completing tasks')),
            value: widget.controller.soundEnabled,
            onChanged: widget.controller.setSound,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('睡前极简收尾 & 1键心情', 'Evening check-in')),
            subtitle: Text(tr('在任务更多菜单中显示「睡前收尾」入口', 'Quick 1-tap mood check-in entry')),
            value: widget.controller.syncedPrefs.eveningCheckInEnabled,
            onChanged: (v) => widget.controller.updateSyncedPrefs(
              widget.controller.syncedPrefs.copyWith(eveningCheckInEnabled: v),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('周 / 月 / 年自动复盘', 'Periodic review')),
            subtitle: Text(tr('关闭后隐藏复盘统计入口', 'Toggle periodic summary entry')),
            value: widget.controller.syncedPrefs.periodicReviewEnabled,
            onChanged: (v) => widget.controller.updateSyncedPrefs(
              widget.controller.syncedPrefs.copyWith(periodicReviewEnabled: v),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('任务闹钟', 'Task alarms')),
            value: widget.controller.taskAlarmEnabled,
            onChanged: (v) => widget.controller.setTaskAlarmEnabled(v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('锁屏全屏响铃页', 'Full-screen alarm screen')),
            value: widget.controller.fullScreenAlarmEnabled,
            onChanged: (v) => widget.controller.setFullScreenAlarmEnabled(v),
          ),
        ],
        if (p == PrefPage.calendarSettings) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('默认进入周历视图', 'Default to week view')),
            value: widget.controller.syncedPrefs.calendarDefaultWeekly,
            onChanged: (v) => widget.controller.updateSyncedPrefs(
              widget.controller.syncedPrefs.copyWith(calendarDefaultWeekly: v),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('月历显示农历 / 节气 / 倒数日', 'Show lunar & countdowns')),
            value: widget.controller.holidayPrefs.showCalendarDecorations,
            onChanged: (v) => widget.controller.updateHolidayPrefs(
              widget.controller.holidayPrefs
                  .copyWith(showCalendarDecorations: v),
            ),
          ),
        ],
        if (p == PrefPage.courseSettings) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('课程表课前闹钟', 'Class alarms')),
            value: widget.controller.courseAlarmEnabled,
            onChanged: (v) => widget.controller.setCourseAlarmEnabled(v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('在「今天」顶部显示今日课表', 'Show today classes banner')),
            value: widget.controller.syncedPrefs.showTodayCoursesBanner,
            onChanged: (v) => widget.controller.updateSyncedPrefs(
              widget.controller.syncedPrefs.copyWith(showTodayCoursesBanner: v),
            ),
          ),
        ],
        if (p == PrefPage.focusSettings) ...[
          Text(tr('默认专注时长（分钟）', 'Default focus duration (min)'),
              style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final m in [15, 25, 35, 45, 60])
                ChoiceChip(
                  label: Text('$m'),
                  selected:
                      widget.controller.syncedPrefs.focusDurationSeconds ==
                          m * 60,
                  onSelected: (_) => widget.controller.updateSyncedPrefs(
                    widget.controller.syncedPrefs
                        .copyWith(focusDurationSeconds: m * 60),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(tr('短休息时长（分钟）', 'Short break duration (min)'),
              style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final m in [3, 5, 10, 15])
                ChoiceChip(
                  label: Text('$m'),
                  selected:
                      widget.controller.syncedPrefs.breakDurationSeconds ==
                          m * 60,
                  onSelected: (_) => widget.controller.updateSyncedPrefs(
                    widget.controller.syncedPrefs
                        .copyWith(breakDurationSeconds: m * 60),
                  ),
                ),
          ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('专注结束自动衔接短休息', 'Auto-start short break')),
            value: widget.controller.syncedPrefs.autoStartBreak,
            onChanged: (v) => widget.controller.updateSyncedPrefs(
              widget.controller.syncedPrefs.copyWith(autoStartBreak: v),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('默认使用正计时模式', 'Default to stopwatch mode')),
            value: widget.controller.syncedPrefs.focusStopwatchDefault,
            onChanged: (v) => widget.controller.updateSyncedPrefs(
              widget.controller.syncedPrefs.copyWith(focusStopwatchDefault: v),
            ),
          ),
        ],
        if (p == PrefPage.matrixSettings) ...[
          Text(tr('默认时间筛选范围', 'Default time range'),
              style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final opt in [
                ('today', tr('今天', 'Today')),
                ('week', tr('本周', 'Week')),
                ('all', tr('全部', 'All')),
              ])
                ChoiceChip(
                  label: Text(opt.$2),
                  selected:
                      widget.controller.syncedPrefs.matrixDefaultRange ==
                          opt.$1,
                  onSelected: (_) => widget.controller.updateSyncedPrefs(
                    widget.controller.syncedPrefs
                        .copyWith(matrixDefaultRange: opt.$1),
                  ),
                ),
            ],
          ),
        ],
        if (p == PrefPage.noteSettings) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('双列卡片排版', 'Two-column grid')),
            subtitle: Text(tr('关闭后切换为单列卡片列表', 'Switch to single-column list when off')),
            value: widget.controller.syncedPrefs.noteTwoColumn,
            onChanged: (v) => widget.controller.updateSyncedPrefs(
              widget.controller.syncedPrefs.copyWith(noteTwoColumn: v),
            ),
          ),
        ],
        if (p == PrefPage.habitSettings) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('习惯每日提醒', 'Daily habit reminder')),
            subtitle: Text(tr('每天固定时间温和提醒未打卡习惯', 'Gentle daily nudge')),
            value: widget.controller.syncedPrefs.habitReminderEnabled,
            onChanged: (v) => widget.controller.updateSyncedPrefs(
              widget.controller.syncedPrefs.copyWith(habitReminderEnabled: v),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('提醒时间', 'Reminder time')),
            trailing: Text(
              '${widget.controller.syncedPrefs.habitReminderHour.toString().padLeft(2, '0')}:'
              '${widget.controller.syncedPrefs.habitReminderMinute.toString().padLeft(2, '0')}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            onTap: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(
                  hour: widget.controller.syncedPrefs.habitReminderHour,
                  minute: widget.controller.syncedPrefs.habitReminderMinute,
                ),
              );
              if (picked != null) {
                await widget.controller.updateSyncedPrefs(
                  widget.controller.syncedPrefs.copyWith(
                    habitReminderHour: picked.hour,
                    habitReminderMinute: picked.minute,
                  ),
                );
              }
            },
          ),
        ],
        if (p == PrefPage.alerts) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('任务闹钟', 'Task alarms')),
            subtitle: Text(tr(
              '开启后，明确设置了「提醒时间」的任务使用内置闹钟响铃；未设提醒时间、仅设了日期的任务仅发普通通知。',
              'Tasks with explicit reminder times use built-in ringing alarms; date-only tasks use normal notifications.',
            )),
            value: widget.controller.taskAlarmEnabled,
            onChanged: (v) async {
              await widget.controller.setTaskAlarmEnabled(v);
              if (mounted) setState(() {});
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('课程表课前闹钟', 'Class alarms')),
            subtitle: Text(tr(
              '开启后，已开启课前提醒的课程使用内置闹钟响铃。',
              'Upcoming classes with reminders enabled use built-in ringing alarms.',
            )),
            value: widget.controller.courseAlarmEnabled,
            onChanged: (v) async {
              await widget.controller.setCourseAlarmEnabled(v);
              if (mounted) setState(() {});
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('锁屏全屏响铃页', 'Full-screen ring screen')),
            subtitle: Text(tr(
              '开启时到点自动亮屏弹全屏响铃页（关闭 / 稍后5或10分钟）；关闭时改为高优先级持续响铃通知。',
              'Show full-screen lockscreen alarm with Dismiss & Snooze 5/10m; otherwise use a high-priority notification.',
            )),
            value: widget.controller.fullScreenAlarmEnabled,
            onChanged: (v) async {
              await widget.controller.setFullScreenAlarmEnabled(v);
              if (mounted) setState(() {});
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.notifications_active_outlined),
            title: Text(tr('测试响铃', 'Test alarm')),
            subtitle: Text(tr(
              '使用系统默认闹钟铃声试听响铃、震动与全屏页效果',
              'Preview ringtone, vibration, and full-screen ring UI',
            )),
            trailing: const Icon(Icons.play_arrow_rounded),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final ok = await widget.controller.triggerTestAlarm();
              if (!mounted) return;
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    ok
                        ? tr('已触发测试响铃', 'Test alarm started')
                        : tr('当前设备不支持触发测试闹钟', 'Test alarm unavailable'),
                  ),
                ),
              );
            },
          ),
          if (mobile && Theme.of(context).platform == TargetPlatform.android) ...[
            const Divider(height: 20),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('精确提醒', 'Exact alarms')),
              subtitle: Text(_alarmMessage ??
                  tr('允许「闹钟和提醒」可确保内置闹钟准点响铃。',
                      'Allow exact alarms so built-in alarms fire on time.')),
              trailing: const Icon(Icons.alarm),
              onTap: () async {
                final ok = await ReminderService.instance
                    .requestExact(widget.controller.allTasks);
                await widget.controller.refreshBuiltInAlarmsNow();
                if (!mounted) return;
                setState(() {
                  _alarmMessage = ok
                      ? tr('已启用精确提醒', 'Exact alarms enabled')
                      : tr('精确提醒未启用，继续使用普通提醒', 'Using standard reminders');
                });
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('全屏响铃权限（Android 14+）', 'Full-screen alarm permission')),
              subtitle: Text(
                widget.controller.canUseFullScreenIntent
                    ? tr('已允许锁屏全屏弹出响铃界面。', 'Allowed to show full-screen alarm.')
                    : tr('点此允许「全屏通知」，确保锁屏时能自动亮屏弹出响铃页。',
                        'Tap to allow full-screen intents for lockscreen ringing.'),
              ),
              trailing: Icon(
                widget.controller.canUseFullScreenIntent
                    ? Icons.check_circle_outline
                    : Icons.open_in_new,
                color: widget.controller.canUseFullScreenIntent
                    ? Colors.green
                    : null,
              ),
              onTap: () async {
                await ReminderService.instance.openFullScreenIntentSettings();
                await Future<void>.delayed(const Duration(milliseconds: 500));
                await widget.controller.refreshBuiltInAlarmsNow();
                if (mounted) setState(() {});
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('省电白名单（无限制）', 'Battery optimization exemption')),
              subtitle: Text(
                _ignoringBatteryOpt
                    ? tr('已加入白名单：后台闹钟不会被系统冻结。',
                        'Exempted: background alarms stay active.')
                    : tr('未开启：国产机型可能冻结后台闹钟。点此设为「无限制」。',
                        'Tap to allow unrestricted background battery usage.'),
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
              title: Text(tr('自启动与后台权限', 'Autostart & background settings')),
              subtitle: Text(tr(
                '小米/OPPO/vivo/华为等机型建议开启「自启动」，保证重启后闹钟自动恢复。',
                'Enable Autostart on OEM ROMs so alarms restore after reboot.',
              )),
              trailing: const Icon(Icons.open_in_new),
              onTap: () async {
                await ReminderService.instance.openAppDetailsSettings();
              },
            ),
          ],
          const Divider(height: 20),
          ListenableBuilder(
            listenable: widget.controller,
            builder: (ctx, _) {
              final cs = Theme.of(ctx).colorScheme;
              final now = DateTime.now();
              final todayKey = BuiltInAlarmService.dateKey(now);
              final entries = widget.controller.windowAlarms;
              final todayItems =
                  entries.where((e) => e.date == todayKey).toList();
              final tomorrowItems =
                  entries.where((e) => e.date != todayKey).toList();

              Widget group(String title, List<BuiltInAlarmEntry> list) {
                if (list.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 4),
                      child: Text(
                        title,
                        style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                              color: cs.primary,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    for (final item in list)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          item.status == AlarmStatus.fired
                              ? Icons.alarm_off_rounded
                              : item.status == AlarmStatus.snoozed
                                  ? Icons.snooze_rounded
                                  : Icons.alarm_on_rounded,
                          size: 19,
                          color: item.status == AlarmStatus.fired
                              ? cs.outline
                              : cs.primary,
                        ),
                        title: Text(
                          '${item.formattedTime} · ${item.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${item.source == AlarmSource.course ? tr("课表", "Class") : tr("任务", "Task")} · ${switch (item.status) {
                            AlarmStatus.scheduled => tr("已生效 · 待响铃", "Scheduled"),
                            AlarmStatus.snoozed => tr("稍后提醒中", "Snoozed"),
                            AlarmStatus.fired => tr("已响过", "Fired"),
                          }}',
                        ),
                      ),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tr('今明托管闹钟一览', 'Today & tomorrow alarms'),
                          style: Theme.of(ctx)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: widget.controller.refreshBuiltInAlarmsNow,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: Text(tr('巡检刷新', 'Refresh')),
                      ),
                    ],
                  ),
                  if (widget.controller.builtInAlarmLastSummary != null)
                    Text(
                      widget.controller.builtInAlarmLastSummary!,
                      style: Theme.of(ctx)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  if (entries.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        tr('今明两天暂无托管闹钟', 'No alarms in today/tomorrow window'),
                        style: TextStyle(color: cs.outline, fontSize: 13),
                      ),
                    )
                  else ...[
                    group(tr('今天', 'Today'), todayItems),
                    group(tr('明天', 'Tomorrow'), tomorrowItems),
                  ],
                ],
              );
            },
          ),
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
