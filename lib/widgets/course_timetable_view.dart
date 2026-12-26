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
  bool _syncingCourses = false;

  static const _dayNamesZh = ['一', '二', '三', '四', '五', '六', '日'];
  static const _dayNamesEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const double _rowHeight = 56;
  static const double _timeColWidth = 44;

  @override
  void initState() {
    super.initState();
    final cur = widget.controller.courseSettings.weekNumberForDate(DateTime.now());
    _displayWeek =
        cur.clamp(1, widget.controller.courseSettings.totalWeeks);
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
      builder: (_) => _SemesterManagerDialog(controller: widget.controller),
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
      builder: (_) => _CourseEditDialog(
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
      builder: (_) => _CourseSettingsDialog(controller: widget.controller),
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
                tooltip: tr('手动同步课表（WebDAV）', 'Sync timetable'),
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
                ],
              ),
              IconButton(
                tooltip: tr('课表与提醒设置', 'Timetable settings'),
                icon: const Icon(Icons.tune_rounded),
                onPressed: _openSettings,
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

class _CourseEditDialog extends StatefulWidget {
  const _CourseEditDialog({this.existing, required this.totalWeeks});

  final CourseItem? existing;
  final int totalWeeks;

  @override
  State<_CourseEditDialog> createState() => _CourseEditDialogState();
}

class _CourseEditDialogState extends State<_CourseEditDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _locCtrl;
  late final TextEditingController _teacherCtrl;
  late final TextEditingController _weeksCtrl;
  late int _weekday;
  late int _startSec;
  late int _endSec;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _locCtrl = TextEditingController(text: e?.location ?? '');
    _teacherCtrl = TextEditingController(text: e?.teacher ?? '');
    _weeksCtrl = TextEditingController(
      text: e != null && e.weeksLabel.isNotEmpty
          ? e.weeksLabel
          : '1-${widget.totalWeeks}周',
    );
    _weekday = e?.weekday ?? 1;
    _startSec = e?.startSection ?? 1;
    _endSec = e?.endSection ?? 2;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _locCtrl.dispose();
    _teacherCtrl.dispose();
    _weeksCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? tr('添加课程', 'Add course')
            : tr('编辑课程', 'Edit course'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(labelText: tr('课程名称', 'Course name')),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _locCtrl,
              decoration: InputDecoration(labelText: tr('教室/地点', 'Location')),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _teacherCtrl,
              decoration: InputDecoration(labelText: tr('任课教师（可选）', 'Teacher')),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _weekday,
                    decoration: InputDecoration(labelText: tr('星期', 'Day')),
                    items: [
                      for (var d = 1; d <= 7; d++)
                        DropdownMenuItem(
                          value: d,
                          child: Text('周${const ["", "一", "二", "三", "四", "五", "六", "日"][d]}'),
                        ),
                    ],
                    onChanged: (v) => setState(() => _weekday = v ?? 1),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _startSec,
                    decoration: InputDecoration(labelText: tr('开始节', 'Start')),
                    items: [
                      for (var s = 1; s <= 12; s++)
                        DropdownMenuItem(value: s, child: Text('第$s节')),
                    ],
                    onChanged: (v) {
                      final next = v ?? 1;
                      setState(() {
                        _startSec = next;
                        if (_endSec < _startSec) _endSec = _startSec;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _endSec,
                    decoration: InputDecoration(labelText: tr('结束节', 'End')),
                    items: [
                      for (var s = _startSec; s <= 12; s++)
                        DropdownMenuItem(value: s, child: Text('第$s节')),
                    ],
                    onChanged: (v) => setState(() => _endSec = v ?? _startSec),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _weeksCtrl,
              decoration: InputDecoration(
                labelText: tr('上课周次（如 1-16周 / 1-15周(单)）', 'Weeks (e.g. 1-16周)'),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameCtrl.text.trim();
            if (name.isEmpty) return;
            final weeks = CourseParser.parseWeeks(
              _weeksCtrl.text,
              defaultTotalWeeks: widget.totalWeeks,
            );
            final now = DateTime.now().toUtc();
            final item = (widget.existing ??
                    CourseItem(
                      id: 'course_${now.microsecondsSinceEpoch}',
                      name: name,
                      weekday: _weekday,
                      startSection: _startSec,
                      endSection: _endSec,
                      weeks: weeks,
                      colorValue: CourseItem.colorForName(name),
                      updatedAt: now,
                    ))
                .copyWith(
              name: name,
              location: _locCtrl.text.trim(),
              teacher: _teacherCtrl.text.trim(),
              weekday: _weekday,
              startSection: _startSec,
              endSection: _endSec,
              weeks: weeks,
              updatedAt: now,
            );
            Navigator.of(context).pop(item);
          },
          child: Text(tr('保存', 'Save')),
        ),
      ],
    );
  }
}

class _CourseSettingsDialog extends StatefulWidget {
  const _CourseSettingsDialog({required this.controller});

  final AppController controller;

  @override
  State<_CourseSettingsDialog> createState() => _CourseSettingsDialogState();
}

class _CourseSettingsDialogState extends State<_CourseSettingsDialog> {
  late final TextEditingController _semesterNameCtrl;
  late DateTime _semesterStart;
  late int _totalWeeks;
  late bool _reminderEnabled;
  late int _reminderMinutes;
  late List<CourseSectionTime> _sections;
  late Map<String, CourseDayOverride> _dayOverrides;

  @override
  void initState() {
    super.initState();
    final s = widget.controller.courseSettings;
    _semesterNameCtrl = TextEditingController(text: s.semesterName);
    _semesterStart = s.semesterStart;
    _totalWeeks = s.totalWeeks;
    _reminderEnabled = s.reminderEnabled;
    _reminderMinutes = s.reminderMinutesBefore;
    _sections = List<CourseSectionTime>.from(s.sections);
    _dayOverrides = Map<String, CourseDayOverride>.from(s.dayOverrides);
  }

  @override
  void dispose() {
    _semesterNameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final startLabel = CourseTableSettings.dateKey(_semesterStart);
    return AlertDialog(
      title: Text(tr('课表设置', 'Timetable settings')),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _semesterNameCtrl,
                decoration: InputDecoration(
                  labelText: tr('学期名称', 'Semester name'),
                  hintText: tr('例如：2026 秋季学期', 'e.g., 2026 Fall'),
                ),
              ),
              const SizedBox(height: 6),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('第 1 周周一日期', 'Semester week 1 Monday')),
                subtitle: Text(startLabel),
                trailing: const Icon(Icons.calendar_today_outlined, size: 18),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _semesterStart,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) {
                    setState(
                      () => _semesterStart = CourseTableSettings.mondayOf(picked),
                    );
                  }
                },
              ),
              Row(
                children: [
                  Expanded(child: Text(tr('学期总周数', 'Total weeks'))),
                  DropdownButton<int>(
                    value: _totalWeeks,
                    items: [
                      for (final w in [16, 18, 20, 22, 24])
                        DropdownMenuItem(value: w, child: Text('$w 周')),
                    ],
                    onChanged: (v) => setState(() => _totalWeeks = v ?? 20),
                  ),
                ],
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('作息时间设置', 'Bell schedule')),
                subtitle: Text(
                  tr(
                    '当前 ${_sections.length} 节 · 点此套用高校模板或逐节修改',
                    '${_sections.length} periods · presets or custom times',
                  ),
                ),
                trailing: const Icon(Icons.schedule_outlined, size: 18),
                onTap: () async {
                  final next = await showDialog<List<CourseSectionTime>>(
                    context: context,
                    builder: (_) =>
                        _SectionTimesEditorDialog(initialSections: _sections),
                  );
                  if (next != null && mounted) {
                    setState(() => _sections = next);
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('调休 / 停课映射', 'Holiday & makeup days')),
                subtitle: Text(
                  tr(
                    '已设置 ${_dayOverrides.length} 条日期覆盖规则',
                    '${_dayOverrides.length} date overrides',
                  ),
                ),
                trailing: const Icon(Icons.event_repeat_outlined, size: 18),
                onTap: () async {
                  final next = await showDialog<Map<String, CourseDayOverride>>(
                    context: context,
                    builder: (_) => _DayOverridesDialog(
                      initialOverrides: _dayOverrides,
                      totalWeeks: _totalWeeks,
                    ),
                  );
                  if (next != null && mounted) {
                    setState(() => _dayOverrides = next);
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('多学期归档与切换', 'Semester archives')),
                subtitle: Text(
                  tr(
                    '备份当前课表或切换到历史学期',
                    'Archive current timetable or switch semester',
                  ),
                ),
                trailing: const Icon(Icons.inventory_2_outlined, size: 18),
                onTap: () async {
                  await showDialog<void>(
                    context: context,
                    builder: (_) =>
                        _SemesterManagerDialog(controller: widget.controller),
                  );
                  if (!mounted) return;
                  final s = widget.controller.courseSettings;
                  setState(() {
                    _semesterNameCtrl.text = s.semesterName;
                    _semesterStart = s.semesterStart;
                    _totalWeeks = s.totalWeeks;
                    _reminderEnabled = s.reminderEnabled;
                    _reminderMinutes = s.reminderMinutesBefore;
                    _sections = List<CourseSectionTime>.from(s.sections);
                    _dayOverrides =
                        Map<String, CourseDayOverride>.from(s.dayOverrides);
                  });
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('课前提醒 / 同步系统闹钟', 'Pre-class reminders')),
                subtitle: Text(
                  tr(
                    '开启后，上课前自动提醒并参与 Android 系统闹钟同步',
                    'Notify before class and include in Android system alarm sync',
                  ),
                ),
                value: _reminderEnabled,
                onChanged: (v) => setState(() => _reminderEnabled = v),
              ),
              if (_reminderEnabled)
                Row(
                  children: [
                    Expanded(child: Text(tr('课前提前提醒', 'Remind before class'))),
                    DropdownButton<int>(
                      value: _reminderMinutes,
                      items: [
                        for (final m in [5, 10, 15, 20, 30])
                          DropdownMenuItem(value: m, child: Text('$m 分钟')),
                      ],
                      onChanged: (v) =>
                          setState(() => _reminderMinutes = v ?? 15),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: () async {
            final next = widget.controller.courseSettings.copyWith(
              semesterName: _semesterNameCtrl.text.trim(),
              semesterStart: _semesterStart,
              totalWeeks: _totalWeeks,
              reminderEnabled: _reminderEnabled,
              reminderMinutesBefore: _reminderMinutes,
              sections: _sections,
              dayOverrides: _dayOverrides,
              updatedAt: DateTime.now().toUtc(),
            );
            await widget.controller.updateCourseSettings(next);
            if (context.mounted) Navigator.of(context).pop();
          },
          child: Text(tr('保存', 'Save')),
        ),
      ],
    );
  }
}

class _SectionTimesEditorDialog extends StatefulWidget {
  const _SectionTimesEditorDialog({required this.initialSections});

  final List<CourseSectionTime> initialSections;

  @override
  State<_SectionTimesEditorDialog> createState() =>
      _SectionTimesEditorDialogState();
}

class _SectionTimesEditorDialogState extends State<_SectionTimesEditorDialog> {
  late List<CourseSectionTime> _sections;

  @override
  void initState() {
    super.initState();
    _sections = widget.initialSections.isNotEmpty
        ? List<CourseSectionTime>.from(widget.initialSections)
        : List<CourseSectionTime>.from(CourseSectionTime.defaultSections);
  }

  void _setCount(int count) {
    final target = count.clamp(8, 14);
    setState(() {
      if (target < _sections.length) {
        _sections = _sections.sublist(0, target);
      } else {
        while (_sections.length < target) {
          final prev = _sections.last;
          final startTotal = prev.endHour * 60 + prev.endMinute + 10;
          final endTotal = startTotal + 45;
          _sections.add(
            CourseSectionTime(
              section: _sections.length + 1,
              startHour: (startTotal ~/ 60).clamp(0, 23),
              startMinute: startTotal % 60,
              endHour: (endTotal ~/ 60).clamp(0, 23),
              endMinute: endTotal % 60,
            ),
          );
        }
      }
    });
  }

  Future<void> _pickTime(int index, {required bool isStart}) async {
    final cur = _sections[index];
    final initial = TimeOfDay(
      hour: isStart ? cur.startHour : cur.endHour,
      minute: isStart ? cur.startMinute : cur.endMinute,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    setState(() {
      _sections[index] = isStart
          ? cur.copyWith(startHour: picked.hour, startMinute: picked.minute)
          : cur.copyWith(endHour: picked.hour, endMinute: picked.minute);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('作息时间与模板', 'Bell schedule & presets')),
      content: SizedBox(
        width: 380,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in CourseSchedulePreset.presets)
                  ActionChip(
                    label: Text('${p.name}（${p.description}）'),
                    onPressed: () => setState(() {
                      _sections = List<CourseSectionTime>.from(p.sections);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: Text(tr('每日总节数', 'Periods per day'))),
                DropdownButton<int>(
                  value: _sections.length.clamp(8, 14),
                  items: [
                    for (final n in [8, 9, 10, 11, 12, 13, 14])
                      DropdownMenuItem(value: n, child: Text('$n 节')),
                  ],
                  onChanged: (v) {
                    if (v != null) _setCount(v);
                  },
                ),
              ],
            ),
            const Divider(height: 12),
            Expanded(
              child: ListView.builder(
                itemCount: _sections.length,
                itemBuilder: (_, i) {
                  final s = _sections[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 56,
                          child: Text(
                            '第 ${s.section} 节',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _pickTime(i, isStart: true),
                            child: Text(s.startLabel),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Text('—'),
                        ),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _pickTime(i, isStart: false),
                            child: Text(s.endLabel),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_sections),
          child: Text(tr('应用', 'Apply')),
        ),
      ],
    );
  }
}

class _DayOverridesDialog extends StatefulWidget {
  const _DayOverridesDialog({
    required this.initialOverrides,
    required this.totalWeeks,
  });

  final Map<String, CourseDayOverride> initialOverrides;
  final int totalWeeks;

  @override
  State<_DayOverridesDialog> createState() => _DayOverridesDialogState();
}

class _DayOverridesDialogState extends State<_DayOverridesDialog> {
  static const _dayNamesZh = ['一', '二', '三', '四', '五', '六', '日'];
  late Map<String, CourseDayOverride> _overrides;

  @override
  void initState() {
    super.initState();
    _overrides = Map<String, CourseDayOverride>.from(widget.initialOverrides);
  }

  Future<void> _addOverride() async {
    final created = await showDialog<CourseDayOverride>(
      context: context,
      builder: (_) => _AddOverrideDialog(totalWeeks: widget.totalWeeks),
    );
    if (created == null || !mounted) return;
    setState(() => _overrides[created.date] = created);
  }

  @override
  Widget build(BuildContext context) {
    final entries = _overrides.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return AlertDialog(
      title: Text(tr('调休 / 停课映射', 'Holiday & makeup days')),
      content: SizedBox(
        width: 360,
        height: 340,
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: _addOverride,
                icon: const Icon(Icons.add, size: 18),
                label: Text(tr('添加调休 / 停课', 'Add override')),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Text(
                        tr(
                          '暂无规则。节假日停课或「周六补周三课」可在此设置。',
                          'No overrides yet. Add holidays or makeup class days.',
                        ),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  : ListView.builder(
                      itemCount: entries.length,
                      itemBuilder: (_, i) {
                        final ov = entries[i];
                        final desc = ov.isHoliday
                            ? tr('放假停课', 'Holiday (no class)')
                            : '按${ov.substituteWeek != null ? "第${ov.substituteWeek}周" : "当周"}周${_dayNamesZh[ov.substituteWeekday! - 1]}课表上课';
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${ov.date} · $desc'),
                          subtitle: ov.note.isNotEmpty ? Text(ov.note) : null,
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, size: 18),
                            onPressed: () =>
                                setState(() => _overrides.remove(ov.date)),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_overrides),
          child: Text(tr('完成', 'Done')),
        ),
      ],
    );
  }
}

class _AddOverrideDialog extends StatefulWidget {
  const _AddOverrideDialog({required this.totalWeeks});

  final int totalWeeks;

  @override
  State<_AddOverrideDialog> createState() => _AddOverrideDialogState();
}

class _AddOverrideDialogState extends State<_AddOverrideDialog> {
  static const _dayNamesZh = ['一', '二', '三', '四', '五', '六', '日'];
  DateTime _date = DateTime.now();
  bool _isHoliday = false;
  int _substituteWeekday = 1;
  int? _substituteWeek;
  final TextEditingController _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dateLabel = CourseTableSettings.dateKey(_date);
    return AlertDialog(
      title: Text(tr('添加调休 / 停课', 'Add override')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('目标日期', 'Date')),
            subtitle: Text(dateLabel),
            trailing: const Icon(Icons.calendar_today_outlined, size: 18),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2020),
                lastDate: DateTime(2035),
              );
              if (picked != null && mounted) setState(() => _date = picked);
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('放假停课', 'Holiday (no class)')),
            value: _isHoliday,
            onChanged: (v) => setState(() => _isHoliday = v),
          ),
          if (!_isHoliday) ...[
            Row(
              children: [
                Expanded(child: Text(tr('补哪天课表', 'Follow weekday'))),
                DropdownButton<int>(
                  value: _substituteWeekday,
                  items: [
                    for (var d = 1; d <= 7; d++)
                      DropdownMenuItem(
                        value: d,
                        child: Text('周${_dayNamesZh[d - 1]}'),
                      ),
                  ],
                  onChanged: (v) =>
                      setState(() => _substituteWeekday = v ?? 1),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(child: Text(tr('来源周次', 'Source week'))),
                DropdownButton<int?>(
                  value: _substituteWeek,
                  items: [
                    DropdownMenuItem<int?>(
                      value: null,
                      child: Text(tr('按当周', 'Same week')),
                    ),
                    for (var w = 1; w <= widget.totalWeeks; w++)
                      DropdownMenuItem<int?>(
                        value: w,
                        child: Text('第 $w 周'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _substituteWeek = v),
                ),
              ],
            ),
          ],
          TextField(
            controller: _noteCtrl,
            decoration: InputDecoration(
              labelText: tr('备注（可选）', 'Note (optional)'),
              hintText: tr('如：国庆调休', 'e.g., Holiday makeup'),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(context).pop(
              CourseDayOverride(
                date: dateLabel,
                substituteWeekday: _isHoliday ? null : _substituteWeekday,
                substituteWeek: _isHoliday ? null : _substituteWeek,
                note: _noteCtrl.text.trim(),
              ),
            );
          },
          child: Text(tr('保存', 'Save')),
        ),
      ],
    );
  }
}

class _SemesterManagerDialog extends StatefulWidget {
  const _SemesterManagerDialog({required this.controller});

  final AppController controller;

  @override
  State<_SemesterManagerDialog> createState() => _SemesterManagerDialogState();
}

class _SemesterManagerDialogState extends State<_SemesterManagerDialog> {
  List<CourseSemesterArchive> _archives = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final list = await CourseSemesterStore.loadAll();
    if (!mounted) return;
    setState(() => _archives = list);
  }

  String _currentDisplayName() {
    final s = widget.controller.courseSettings;
    if (s.semesterName.isNotEmpty) return s.semesterName;
    return '${s.semesterStart.year}-${s.semesterStart.month.toString().padLeft(2, '0')} 学期';
  }

  Future<String?> _promptSemesterName(String title, String initial) async {
    final ctrl = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: tr('学期名称', 'Semester name'),
            hintText: tr('如：2026 春季学期', 'e.g., 2026 Spring'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('取消', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              final text = ctrl.text.trim();
              if (text.isEmpty) return;
              Navigator.of(ctx).pop(text);
            },
            child: Text(tr('确定', 'OK')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return result;
  }

  Future<void> _archiveCurrent() async {
    final active =
        widget.controller.courses.where((c) => !c.isDeleted).toList();
    if (active.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('当前课表为空，无需归档', 'Current timetable is empty'))),
      );
      return;
    }
    final name = await _promptSemesterName(
      tr('归档当前课表', 'Archive current timetable'),
      _currentDisplayName(),
    );
    if (name == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await CourseSemesterStore.saveArchive(
        CourseSemesterArchive(
          id: 'sem_${DateTime.now().millisecondsSinceEpoch}',
          name: name,
          settings: widget.controller.courseSettings.copyWith(semesterName: name),
          courses: active,
          archivedAt: DateTime.now().toUtc(),
        ),
      );
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('已归档「$name」', 'Archived "$name"'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createBlankSemester() async {
    final name = await _promptSemesterName(
      tr('新建空白学期', 'New blank semester'),
      '',
    );
    if (name == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final active =
          widget.controller.courses.where((c) => !c.isDeleted).toList();
      if (active.isNotEmpty) {
        await CourseSemesterStore.saveArchive(
          CourseSemesterArchive(
            id: 'sem_${DateTime.now().millisecondsSinceEpoch}',
            name: _currentDisplayName(),
            settings: widget.controller.courseSettings,
            courses: active,
            archivedAt: DateTime.now().toUtc(),
          ),
        );
      }
      await widget.controller.importCourses(const [], replace: true);
      await widget.controller.updateCourseSettings(
        widget.controller.courseSettings.copyWith(
          semesterName: name,
          semesterStart: CourseTableSettings.mondayOf(DateTime.now()),
          dayOverrides: const {},
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      await _reload();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _switchToArchive(CourseSemesterArchive archive) async {
    setState(() => _busy = true);
    try {
      final active =
          widget.controller.courses.where((c) => !c.isDeleted).toList();
      if (active.isNotEmpty) {
        await CourseSemesterStore.saveArchive(
          CourseSemesterArchive(
            id: 'sem_${DateTime.now().millisecondsSinceEpoch}',
            name: _currentDisplayName(),
            settings: widget.controller.courseSettings,
            courses: active,
            archivedAt: DateTime.now().toUtc(),
          ),
        );
      }
      final now = DateTime.now().toUtc();
      final restored = archive.courses
          .map((c) => c.copyWith(isDeleted: false, updatedAt: now))
          .toList();
      await widget.controller.importCourses(restored, replace: true);
      await widget.controller.updateCourseSettings(
        archive.settings.copyWith(
          semesterName: archive.name,
          updatedAt: now,
        ),
      );
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('已切换到「${archive.name}」', 'Switched to "${archive.name}"'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeCount =
        widget.controller.courses.where((c) => !c.isDeleted).length;
    return AlertDialog(
      title: Text(tr('多学期归档与切换', 'Semester archives')),
      content: SizedBox(
        width: 380,
        height: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                '当前：${_currentDisplayName()}（$activeCount 条课程）',
                'Current: ${_currentDisplayName()} ($activeCount courses)',
              ),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _archiveCurrent,
                  icon: const Icon(Icons.archive_outlined, size: 18),
                  label: Text(tr('归档当前课表', 'Archive current')),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _createBlankSemester,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr('新建空白学期', 'New blank semester')),
                ),
              ],
            ),
            const Divider(height: 20),
            Expanded(
              child: _archives.isEmpty
                  ? Center(
                      child: Text(
                        tr('暂无历史学期归档', 'No archived semesters yet'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  : ListView.builder(
                      itemCount: _archives.length,
                      itemBuilder: (_, i) {
                        final a = _archives[i];
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(a.name),
                          subtitle: Text(
                            '${a.courses.length} 门课 · 开学 ${CourseTableSettings.dateKey(a.settings.semesterStart)}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _switchToArchive(a),
                                child: Text(tr('切换', 'Switch')),
                              ),
                              IconButton(
                                tooltip: tr('删除', 'Delete'),
                                icon: const Icon(Icons.delete_outline, size: 18),
                                onPressed: _busy
                                    ? null
                                    : () async {
                                        final next = await CourseSemesterStore
                                            .deleteArchive(a.id);
                                        if (!mounted) return;
                                        setState(() => _archives = next);
                                      },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('关闭', 'Close')),
        ),
      ],
    );
  }
}
