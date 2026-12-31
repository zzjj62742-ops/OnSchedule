import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/course_semester_store.dart';
import '../data/school_portals.dart';
import '../language.dart';
import '../models/course_item.dart';
import '../services/course_file_importer.dart';
import '../services/course_parser.dart';
import '../state/app_controller.dart';
import 'course_webview_import.dart';
import 'course_dialogs.dart';
import 'school_picker_screen.dart';

/// Collapsible banner shown at the top of the Today task list when there are
/// courses scheduled today. Keeps courses visible without cluttering tasks.
class TodayCoursesBanner extends StatefulWidget {
  const TodayCoursesBanner({
    super.key,
    required this.controller,
    required this.onOpenTimetable,
  });

  final AppController controller;
  final VoidCallback onOpenTimetable;

  @override
  State<TodayCoursesBanner> createState() => _TodayCoursesBannerState();
}

class _TodayCoursesBannerState extends State<TodayCoursesBanner> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final todayCourses = widget.controller.coursesForDate(today);
    if (todayCourses.isEmpty) return const SizedBox.shrink();

    final settings = widget.controller.courseSettings;
    final week = settings.weekNumberForDate(today);
    final cs = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant.withAlpha(128)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  Icon(Icons.school_outlined, size: 17, color: cs.primary),
                  const SizedBox(width: 6),
                  Text(
                    tr(
                      '今日课程 · 第$week周（${todayCourses.length} 节）',
                      'Today\'s classes · W$week (${todayCourses.length})',
                    ),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: cs.primary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const Spacer(),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                    ),
                    onPressed: widget.onOpenTimetable,
                    child: Text(tr('课表', 'Timetable')),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Column(
                children: [
                  for (final c in todayCourses)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Row(
                        children: [
                          Container(
                            width: 4,
                            height: 28,
                            decoration: BoxDecoration(
                              color: Color(c.colorValue),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w500),
                                ),
                                Text(
                                  [
                                    settings.timeRangeFor(c),
                                    if (c.location.isNotEmpty) c.location,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Full weekly timetable grid view (Mon–Sun × 12 sections).
class CourseTimetableView extends StatefulWidget {
  const CourseTimetableView({super.key, required this.controller});

  final AppController controller;

  @override
  State<CourseTimetableView> createState() => _CourseTimetableViewState();
}

class _CourseTimetableViewState extends State<CourseTimetableView> {
  late int _displayWeek;
  late String _lastSemesterStartKey;
  bool _syncingCourses = false;

  static const _dayNamesZh = ['一', '二', '三', '四', '五', '六', '日'];
  static const _dayNamesEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const double _rowHeight = 56;
  static const double _timeColWidth = 44;

  @override
  void initState() {
    super.initState();
    final s = widget.controller.courseSettings;
    _lastSemesterStartKey = CourseTableSettings.dateKey(s.semesterStart);
    final cur = s.weekNumberForDate(DateTime.now());
    _displayWeek = cur.clamp(1, s.totalWeeks);
    widget.controller.addListener(_onControllerChanged);
    widget.controller.syncIfDue(minInterval: const Duration(seconds: 5));
  }

  @override
  void didUpdateWidget(covariant CourseTimetableView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _onControllerChanged();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final s = widget.controller.courseSettings;
    final key = CourseTableSettings.dateKey(s.semesterStart);
    if (key != _lastSemesterStartKey) {
      _lastSemesterStartKey = key;
      final nextWeek = s.weekNumberForDate(DateTime.now()).clamp(1, s.totalWeeks);
      if (nextWeek != _displayWeek) {
        setState(() => _displayWeek = nextWeek);
      }
    } else if (_displayWeek > s.totalWeeks) {
      setState(() => _displayWeek = s.totalWeeks);
    }
  }

  Future<void> _syncCoursesManually() async {
    if (_syncingCourses) return;
    setState(() => _syncingCourses = true);
    try {
      final res = await widget.controller.syncCoursesManually();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message)),
      );
    } finally {
      if (mounted) setState(() => _syncingCourses = false);
    }
  }

  Future<void> _importFromWebView() async {
    final school = await Navigator.of(context).push<SchoolPortal>(
      MaterialPageRoute(builder: (_) => const SchoolPickerScreen()),
    );
    if (school == null || !mounted) return;
    await SchoolPortalRegistry.saveLastSchool(school);
    if (!mounted) return;

    if (Platform.isAndroid) {
      final picked = await Navigator.of(context).push<List<CourseItem>>(
        MaterialPageRoute(
          builder: (_) => CourseWebViewImportScreen(school: school),
        ),
      );
      if (picked == null || picked.isEmpty || !mounted) return;
      await _confirmAndSaveImported(picked, sourceSchool: school);
      return;
    }

    final preset = CourseSchedulePreset.byId(school.recommendedSchedulePresetId);
    final showPresetOption = preset != null &&
        !CourseSchedulePreset.sectionsEqual(
          widget.controller.courseSettings.sections,
          preset.sections,
        );
    bool applyPreset = showPresetOption;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(school.name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                school.url,
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.primary,
                    ),
              ),
              const SizedBox(height: 10),
              Text(
                tr(
                  '电脑端将使用系统浏览器打开该校教务官网（可在官网导出 .ics 或截图导入）；Android 端支持应用内自动识别抓取并通过 WebDAV 同步课表。',
                  'Desktop opens the official portal in your browser (export .ics or take a screenshot). Android supports in-app WebView extraction and WebDAV sync.',
                ),
              ),
              if (showPresetOption) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: applyPreset,
                  onChanged: (v) =>
                      setDialogState(() => applyPreset = v ?? true),
                  title: Text(
                    tr(
                      '同时套用「${preset.name}（${preset.description}）」作息时间',
                      'Also apply "${preset.name} (${preset.description})" schedule',
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(tr('取消', 'Cancel')),
            ),
            FilledButton.icon(
              onPressed: () async {
                Navigator.of(ctx).pop();
                if (showPresetOption && applyPreset) {
                  await widget.controller.updateCourseSettings(
                    widget.controller.courseSettings.copyWith(
                      sections: preset.sections,
                      updatedAt: DateTime.now().toUtc(),
                    ),
                  );
                }
                final uri = Uri.tryParse(school.url);
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text(tr('打开学校教务官网', 'Open school portal')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _importFromIcs() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['ics'],
    );
    final path = result?.files.single.path;
    if (path == null) return;
    try {
      final text = await File(path).readAsString();
      final parsed =
          CourseParser.parseIcs(text, widget.controller.courseSettings);
      if (!mounted) return;
      if (parsed.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('未在 .ics 文件中解析到课程', 'No courses found in .ics'))),
        );
        return;
      }
      await _confirmAndSaveImported(parsed);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('读取 .ics 失败：$e', 'Failed to read .ics: $e'))),
      );
    }
  }

  Future<void> _importFromExcel() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );
    final path = result?.files.single.path;
    if (path == null) return;
    try {
      final bytes = await File(path).readAsBytes();
      final parsed = CourseFileImporter.parseXlsx(
        bytes,
        defaultTotalWeeks: widget.controller.courseSettings.totalWeeks,
      );
      if (!mounted) return;
      if (parsed.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr('未在 Excel 文件中识别到课表', 'No courses found in Excel file'),
            ),
          ),
        );
        return;
      }
      await _confirmAndSaveImported(parsed);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('读取 Excel 失败：$e', 'Failed to read Excel: $e'))),
      );
    }
  }

  Future<void> _importFromWakeUp() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.any);
    final path = result?.files.single.path;
    if (path == null) return;
    try {
      final text = await File(path).readAsString();
      final parsed = CourseFileImporter.parseWakeUpSchedule(text);
      if (!mounted) return;
      if (parsed.courses.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr('未在 WakeUp 文件中解析到课程', 'No courses found in WakeUp file'),
            ),
          ),
        );
        return;
      }
      await _confirmAndSaveImported(parsed.courses, wakeUpMeta: parsed);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('读取 WakeUp 课表失败：$e', 'Failed to read WakeUp file: $e'),
          ),
        ),
      );
    }
  }

  Future<void> _openSemesterManager() async {
    await showDialog<void>(
      context: context,
      builder: (_) => SemesterManagerDialog(controller: widget.controller),
    );
    if (mounted) {
      setState(() {
        _displayWeek = _displayWeek.clamp(
          1,
          widget.controller.courseSettings.totalWeeks,
        );
      });
    }
  }

  Future<void> _confirmAndSaveImported(
    List<CourseItem> courses, {
    WakeUpImportResult? wakeUpMeta,
    SchoolPortal? sourceSchool,
  }) async {
    final activeExisting =
        widget.controller.courses.where((c) => !c.isDeleted).toList();
    final hasExisting = activeExisting.isNotEmpty;
    final hasWakeUpSettings = wakeUpMeta != null &&
        (wakeUpMeta.sections != null ||
            wakeUpMeta.semesterStart != null ||
            wakeUpMeta.totalWeeks != null ||
            (wakeUpMeta.tableName?.isNotEmpty ?? false));
    final recommendedPreset = (wakeUpMeta == null)
        ? CourseSchedulePreset.byId(sourceSchool?.recommendedSchedulePresetId)
        : null;
    final showRecommendedPreset = recommendedPreset != null &&
        !CourseSchedulePreset.sectionsEqual(
          widget.controller.courseSettings.sections,
          recommendedPreset.sections,
        );
    bool archiveBeforeReplace = true;
    bool applyWakeUpSettings = true;
    bool applyRecommendedPreset = showRecommendedPreset;

    final replace = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            tr('导入 ${courses.length} 条课程', 'Import ${courses.length} courses'),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(
                  '请选择导入方式：「覆盖现有课表」将清空旧课表后导入，「追加导入」将保留现有课程。',
                  'Choose whether to replace your existing timetable or append these courses.',
                ),
              ),
              if (hasExisting) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: archiveBeforeReplace,
                  onChanged: (v) =>
                      setDialogState(() => archiveBeforeReplace = v ?? true),
                  title: Text(
                    tr('覆盖前先归档当前课表', 'Archive current timetable before replacing'),
                  ),
                ),
              ],
              if (hasWakeUpSettings)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: applyWakeUpSettings,
                  onChanged: (v) =>
                      setDialogState(() => applyWakeUpSettings = v ?? true),
                  title: Text(
                    tr('同时导入作息时间与开学日期', 'Also import bell schedule & start date'),
                  ),
                ),
              if (showRecommendedPreset)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: applyRecommendedPreset,
                  onChanged: (v) =>
                      setDialogState(() => applyRecommendedPreset = v ?? true),
                  title: Text(
                    tr(
                      '同时套用「${recommendedPreset.name}（${recommendedPreset.description}）」作息',
                      'Also apply "${recommendedPreset.name}" bell schedule',
                    ),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(tr('取消', 'Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(tr('追加导入', 'Append')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(tr('覆盖现有课表', 'Replace')),
            ),
          ],
        ),
      ),
    );
    if (replace == null) return;

    if (replace && hasExisting && archiveBeforeReplace) {
      final curSettings = widget.controller.courseSettings;
      final archiveName = curSettings.semesterName.isNotEmpty
          ? curSettings.semesterName
          : '${curSettings.semesterStart.year}-${curSettings.semesterStart.month.toString().padLeft(2, '0')} 课表备份';
      await CourseSemesterStore.saveArchive(
        CourseSemesterArchive(
          id: 'sem_${DateTime.now().millisecondsSinceEpoch}',
          name: archiveName,
          settings: curSettings,
          courses: activeExisting,
          archivedAt: DateTime.now().toUtc(),
        ),
      );
    }

    await widget.controller.importCourses(courses, replace: replace);

    if (hasWakeUpSettings && applyWakeUpSettings) {
      final nextSettings = widget.controller.courseSettings.copyWith(
        sections: wakeUpMeta.sections,
        semesterStart: wakeUpMeta.semesterStart,
        totalWeeks: wakeUpMeta.totalWeeks,
        semesterName: wakeUpMeta.tableName ??
            widget.controller.courseSettings.semesterName,
        updatedAt: DateTime.now().toUtc(),
      );
      await widget.controller.updateCourseSettings(nextSettings);
    } else if (showRecommendedPreset && applyRecommendedPreset) {
      await widget.controller.updateCourseSettings(
        widget.controller.courseSettings.copyWith(
          sections: recommendedPreset.sections,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr('已导入 ${courses.length} 条课程', 'Imported ${courses.length} courses'),
        ),
      ),
    );
  }

  Future<void> _openCourseEditor([CourseItem? existing]) async {
    final saved = await showDialog<CourseItem?>(
      context: context,
      builder: (_) => CourseEditDialog(
        existing: existing,
        totalWeeks: widget.controller.courseSettings.totalWeeks,
      ),
    );
    if (saved == null) return;
    await widget.controller.saveCourse(saved);
  }

  Future<void> _openCourseDetail(CourseItem course) async {
    final settings = widget.controller.courseSettings;
    final dayLabel = tr('周${_dayNamesZh[course.weekday - 1]}', _dayNamesEn[course.weekday - 1]);
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: Color(course.colorValue),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      course.name,
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('$dayLabel · ${course.sectionLabel}（${settings.timeRangeFor(course)}）'),
              if (course.weeksLabel.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${tr("周次", "Weeks")}：${course.weeksLabel}'),
                ),
              if (course.location.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${tr("教室", "Room")}：${course.location}'),
                ),
              if (course.teacher.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${tr("教师", "Teacher")}：${course.teacher}'),
                ),
              if (course.notes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(course.notes),
                ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await widget.controller.deleteCourse(course.id);
                    },
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(tr('删除', 'Delete')),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _openCourseEditor(course);
                    },
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(tr('编辑', 'Edit')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    await showDialog<void>(
      context: context,
      builder: (_) => CourseSettingsDialog(controller: widget.controller),
    );
    if (mounted) {
      setState(() {
        _displayWeek = _displayWeek.clamp(
          1,
          widget.controller.courseSettings.totalWeeks,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final settings = ctrl.courseSettings;
    final cs = Theme.of(context).colorScheme;
    final today = DateTime.now();
    final currentWeek = settings.weekNumberForDate(today);
    final sections = settings.sections;
    final maxSection = sections.isEmpty ? 12 : sections.length;

    return Column(
      children: [
        // Top bar
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
          child: Row(
            children: [
              IconButton(
                tooltip: tr('上一周', 'Prev week'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: _displayWeek > 1
                    ? () => setState(() => _displayWeek--)
                    : null,
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  if (currentWeek >= 1 && currentWeek <= settings.totalWeeks) {
                    setState(() => _displayWeek = currentWeek);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        tr('第 $_displayWeek 周', 'Week $_displayWeek'),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (currentWeek != _displayWeek &&
                          currentWeek >= 1 &&
                          currentWeek <= settings.totalWeeks)
                        Text(
                          tr('点此回本周（第$currentWeek周）', 'Tap for W$currentWeek'),
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(color: cs.primary),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: tr('下一周', 'Next week'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: _displayWeek < settings.totalWeeks
                    ? () => setState(() => _displayWeek++)
                    : null,
              ),
              const Spacer(),
              IconButton(
                tooltip: tr('立即同步课表（WebDAV）', 'Sync timetable now'),
                onPressed: _syncingCourses ? null : _syncCoursesManually,
                icon: _syncingCourses
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.cloud_sync_outlined),
              ),
              PopupMenuButton<String>(
                tooltip: tr('导入 / 添加课程', 'Import / Add'),
                icon: const Icon(Icons.add_circle_outline_rounded),
                onSelected: (v) {
                  if (v == 'webview') _importFromWebView();
                  if (v == 'xlsx') _importFromExcel();
                  if (v == 'wakeup') _importFromWakeUp();
                  if (v == 'ics') _importFromIcs();
                  if (v == 'manual') _openCourseEditor();
                  if (v == 'semesters') _openSemesterManager();
                  if (v == 'settings') _openSettings();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'webview',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.school_outlined, size: 20),
                      title: Text(
                        Platform.isAndroid
                            ? tr('选择学校并自动抓取课表', 'Select school & fetch')
                            : tr(
                                '选择学校（打开教务官网）',
                                'Select school (open portal)',
                              ),
                      ),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'xlsx',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.table_chart_outlined, size: 20),
                      title: Text(tr('导入 Excel 课表（.xlsx）', 'Import Excel (.xlsx)')),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'wakeup',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.swap_horiz_rounded, size: 20),
                      title: Text(tr('导入 WakeUp 课表', 'Import WakeUp schedule')),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'ics',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.file_open_outlined, size: 20),
                      title: Text(tr('导入 .ics 课表文件', 'Import .ics file')),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'manual',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.edit_calendar_outlined, size: 20),
                      title: Text(tr('手动添加课程', 'Add course manually')),
                    ),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'semesters',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.inventory_2_outlined, size: 20),
                      title: Text(tr('多学期归档与切换', 'Semester archives')),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'settings',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.settings_outlined, size: 20),
                      title: Text(tr('课表与提醒设置', 'Timetable settings')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        // Weekday header
        Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: cs.outlineVariant.withAlpha(102)),
              bottom: BorderSide(color: cs.outlineVariant.withAlpha(102)),
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              SizedBox(
                width: _timeColWidth,
                child: Center(
                  child: Text(
                    '${settings.dateForWeekAndDay(_displayWeek, 1).month}月',
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              ),
              for (var d = 1; d <= 7; d++)
                Expanded(
                  child: Builder(builder: (_) {
                    final dt = settings.dateForWeekAndDay(_displayWeek, d);
                    final ov = settings.overrideForDate(dt);
                    final isToday = dt.year == today.year &&
                        dt.month == today.month &&
                        dt.day == today.day;
                    return Container(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      decoration: isToday
                          ? BoxDecoration(
                              color: cs.primary.withAlpha(31),
                              borderRadius: BorderRadius.circular(8),
                            )
                          : null,
                      child: Column(
                        children: [
                          Text(
                            tr(_dayNamesZh[d - 1], _dayNamesEn[d - 1]),
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  color: isToday ? cs.primary : cs.onSurface,
                                  fontWeight: isToday
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                          ),
                          Text(
                            '${dt.day}',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: isToday
                                      ? cs.primary
                                      : cs.onSurfaceVariant,
                                ),
                          ),
                          if (ov != null)
                            Container(
                              margin: const EdgeInsets.only(top: 1),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 0.5,
                              ),
                              decoration: BoxDecoration(
                                color: ov.isHoliday
                                    ? cs.errorContainer
                                    : cs.tertiaryContainer,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                ov.shortBadge,
                                style: TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w600,
                                  color: ov.isHoliday
                                      ? cs.onErrorContainer
                                      : cs.onTertiaryContainer,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                ),
            ],
          ),
        ),
        // Weekly grid
        Expanded(
          child: SingleChildScrollView(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final dayColWidth =
                    (constraints.maxWidth - _timeColWidth) / 7.0;
                final totalHeight = maxSection * _rowHeight;
                return SizedBox(
                  height: totalHeight,
                  child: Stack(
                    children: [
                      // Grid lines & section times
                      Column(
                        children: [
                          for (var i = 0; i < maxSection; i++)
                            Container(
                              height: _rowHeight,
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: cs.outlineVariant.withAlpha(64),
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: _timeColWidth,
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          '${i + 1}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium
                                              ?.copyWith(
                                                  fontWeight: FontWeight.w600),
                                        ),
                                        if (i < sections.length)
                                          Text(
                                            sections[i].startLabel,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  fontSize: 9.5,
                                                  color: cs.onSurfaceVariant,
                                                ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  for (var d = 0; d < 7; d++)
                                    Expanded(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          border: Border(
                                            left: BorderSide(
                                              color: cs.outlineVariant
                                                  .withAlpha(46),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      // Course blocks (respects day overrides / makeup classes)
                      for (var d = 1; d <= 7; d++)
                        for (final c in settings.coursesForDate(
                          settings.dateForWeekAndDay(_displayWeek, d),
                          ctrl.courses,
                        ))
                          Positioned(
                            left: _timeColWidth + (d - 1) * dayColWidth + 2,
                          top: (c.startSection - 1) * _rowHeight + 2,
                          width: dayColWidth - 4,
                          height: (c.endSection - c.startSection + 1) *
                                  _rowHeight -
                              4,
                          child: Material(
                            color: Color(c.colorValue).withAlpha(224),
                            borderRadius: BorderRadius.circular(8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _openCourseDetail(c),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.name,
                                      maxLines:
                                          (c.endSection - c.startSection) >= 1
                                              ? 3
                                              : 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        height: 1.2,
                                      ),
                                    ),
                                    if (c.location.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        '@${c.location}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white.withAlpha(230),
                                          fontSize: 10,
                                          height: 1.15,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
