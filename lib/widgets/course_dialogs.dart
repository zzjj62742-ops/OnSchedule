import 'package:flutter/material.dart';

import '../data/course_semester_store.dart';
import '../language.dart';
import '../models/course_item.dart';
import '../services/course_parser.dart';
import '../state/app_controller.dart';

class CourseEditDialog extends StatefulWidget {
  const CourseEditDialog({
    super.key,
    this.existing,
    required this.totalWeeks,
  });

  final CourseItem? existing;
  final int totalWeeks;

  @override
  State<CourseEditDialog> createState() => _CourseEditDialogState();
}

class _CourseEditDialogState extends State<CourseEditDialog> {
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

class CourseSettingsDialog extends StatefulWidget {
  const CourseSettingsDialog({super.key, required this.controller});

  final AppController controller;

  @override
  State<CourseSettingsDialog> createState() => _CourseSettingsDialogState();
}

class _CourseSettingsDialogState extends State<CourseSettingsDialog> {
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
                        SectionTimesEditorDialog(initialSections: _sections),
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
                    builder: (_) => DayOverridesDialog(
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
                        SemesterManagerDialog(controller: widget.controller),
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

class SectionTimesEditorDialog extends StatefulWidget {
  const SectionTimesEditorDialog({super.key, required this.initialSections});

  final List<CourseSectionTime> initialSections;

  @override
  State<SectionTimesEditorDialog> createState() =>
      _SectionTimesEditorDialogState();
}

class _SectionTimesEditorDialogState extends State<SectionTimesEditorDialog> {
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

class DayOverridesDialog extends StatefulWidget {
  const DayOverridesDialog({
    super.key,
    required this.initialOverrides,
    required this.totalWeeks,
  });

  final Map<String, CourseDayOverride> initialOverrides;
  final int totalWeeks;

  @override
  State<DayOverridesDialog> createState() => _DayOverridesDialogState();
}

class _DayOverridesDialogState extends State<DayOverridesDialog> {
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

class SemesterManagerDialog extends StatefulWidget {
  const SemesterManagerDialog({super.key, required this.controller});

  final AppController controller;

  @override
  State<SemesterManagerDialog> createState() => _SemesterManagerDialogState();
}

class _SemesterManagerDialogState extends State<SemesterManagerDialog> {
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
      widget.controller.scheduleCourseSync();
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
                                        widget.controller.scheduleCourseSync();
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
