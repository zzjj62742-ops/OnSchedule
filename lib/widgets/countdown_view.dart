import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../language.dart';
import '../models/countdown_item.dart';
import '../state/app_controller.dart';
import 'countdown_date_picker.dart';
import 'countdown_detail_page.dart';

class CountdownView extends StatefulWidget {
  final AppController controller;
  final bool wide;

  const CountdownView({
    super.key,
    required this.controller,
    this.wide = false,
  });

  @override
  State<CountdownView> createState() => _CountdownViewState();
}

class _CountdownViewState extends State<CountdownView> {
  String _filter = 'all'; // 'all' | 'week' | 'tag:<name>'

  Future<void> _openHolidaySettings(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: widget.controller,
        builder: (ctx, _) => AlertDialog(
          title: Text(tr('节日提醒设置', 'Holiday settings')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('允许节假日提醒吗？', 'Show public holidays?')),
                subtitle: Text(
                  tr(
                    '元旦、除夕、春节、清明、劳动、端午、中秋、国庆',
                    'New Year, Spring, Qingming, Labor, Dragon Boat, Mid-Autumn, National Day',
                  ),
                ),
                value: widget.controller.showPublicHolidays,
                onChanged: (v) => widget.controller.setShowPublicHolidays(v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  tr('允许重要节日提醒吗？（非假日）', 'Show non-holiday festivals?'),
                ),
                subtitle: Text(
                  tr(
                    '元宵、情人节、儿童节、七夕、重阳、圣诞',
                    'Lantern, Valentine, Children, Qixi, Double Ninth, Christmas',
                  ),
                ),
                value: widget.controller.showImportantFestivals,
                onChanged: (v) =>
                    widget.controller.setShowImportantFestivals(v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(tr('完成', 'Done')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openEditor(BuildContext context, [CountdownItem? existing]) async {
    final saved = await showDialog<CountdownItem>(
      context: context,
      builder: (_) => _CountdownEditDialog(existing: existing),
    );
    if (saved != null) {
      await widget.controller.saveCountdown(saved);
    }
  }

  Future<bool> _confirmDelete(BuildContext context, CountdownItem item) async {
    if (item.isBuiltIn) {
      await _openHolidaySettings(context);
      return false;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('删除倒数日', 'Delete countdown')),
        content: Text(
          tr('确定删除「${item.title}」吗？', 'Delete "${item.title}"?'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('取消', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('删除', 'Delete')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.deleteCountdown(item.id);
      return true;
    }
    return false;
  }

  void _openDetail(BuildContext context, CountdownItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CountdownDetailPage(
          controller: widget.controller,
          countdownId: item.id,
          onEdit: (current) => _openEditor(context, current),
          onDelete: (current) => _confirmDelete(context, current),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final allItems = widget.controller.countdowns;
        final tagSet = <String>{};
        for (final item in allItems) {
          tagSet.addAll(item.tags);
        }
        final tags = tagSet.toList()..sort();
        if (_filter.startsWith('tag:') &&
            !tags.contains(_filter.substring(4))) {
          _filter = 'all';
        }

        final filtered = allItems.where((item) {
          if (_filter == 'week') {
            final d = item.daysDelta(now);
            return d >= 0 && d <= 7;
          }
          if (_filter.startsWith('tag:')) {
            return item.tags.contains(_filter.substring(4));
          }
          return true;
        }).toList();

        final hero = filtered.isNotEmpty ? filtered.first : null;
        final rest = filtered.length > 1
            ? filtered.sublist(1)
            : const <CountdownItem>[];
        final restUpcoming =
            rest.where((c) => c.daysDelta(now) >= 0).toList();
        final restPast = rest.where((c) => c.daysDelta(now) < 0).toList();

        return Scaffold(
          backgroundColor: cs.surfaceContainerLow,
          appBar: AppBar(
            backgroundColor: cs.surfaceContainerLow,
            title: Text(tr('倒数纪念日', 'Countdowns')),
            actions: [
              IconButton(
                tooltip: tr('节日提醒设置', 'Holiday settings'),
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => _openHolidaySettings(context),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            shape: const CircleBorder(),
            backgroundColor: const Color(0xFF4772FA),
            foregroundColor: Colors.white,
            tooltip: tr('添加倒数日', 'Add countdown'),
            onPressed: () => _openEditor(context),
            child: const Icon(Icons.add, size: 30),
          ),
          body: allItems.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.event_available_outlined,
                          size: 48,
                          color: cs.outline,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          tr(
                            '还没有倒数纪念日，点右下角 + 添加一个吧',
                            'No countdowns yet. Tap + to add one.',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                        const SizedBox(height: 18),
                        OutlinedButton.icon(
                          onPressed: () => _openHolidaySettings(context),
                          icon: const Icon(Icons.tune_rounded, size: 18),
                          label: Text(
                            tr('开启节假日 / 节日提醒', 'Holiday settings'),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 48,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(tr('全部', 'All')),
                                  selected: _filter == 'all',
                                  onSelected: (_) =>
                                      setState(() => _filter = 'all'),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(tr('7天内', 'Next 7 days')),
                                  selected: _filter == 'week',
                                  onSelected: (_) =>
                                      setState(() => _filter = 'week'),
                                ),
                              ),
                              for (final tag in tags)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(tag),
                                    selected: _filter == 'tag:$tag',
                                    onSelected: (_) =>
                                        setState(() => _filter = 'tag:$tag'),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: filtered.isEmpty
                              ? Center(
                                  child: Text(
                                    tr(
                                      '当前筛选下没有倒数日',
                                      'No countdowns match this filter',
                                    ),
                                    style:
                                        TextStyle(color: cs.onSurfaceVariant),
                                  ),
                                )
                              : ListView(
                                  padding: const EdgeInsets.fromLTRB(
                                      16, 8, 16, 96),
                                  children: [
                                    if (hero != null)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 12),
                                        child: _CountdownHeroCard(
                                          item: hero,
                                          now: now,
                                          onTap: () =>
                                              _openDetail(context, hero),
                                          onLongPress: () =>
                                              _confirmDelete(context, hero),
                                        ),
                                      ),
                                    for (final item in restUpcoming)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 10),
                                        child: _CountdownCard(
                                          item: item,
                                          now: now,
                                          onTap: () =>
                                              _openDetail(context, item),
                                          onLongPress: () =>
                                              _confirmDelete(context, item),
                                        ),
                                      ),
                                    if (restPast.isNotEmpty) ...[
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            4, 8, 4, 8),
                                        child: Text(
                                          tr('已过去', 'Past'),
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelLarge
                                              ?.copyWith(color: cs.outline),
                                        ),
                                      ),
                                      for (final item in restPast)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 10),
                                          child: _CountdownCard(
                                            item: item,
                                            now: now,
                                            onTap: () =>
                                                _openDetail(context, item),
                                            onLongPress: () =>
                                                _confirmDelete(context, item),
                                          ),
                                        ),
                                    ],
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _CountdownHeroCard extends StatelessWidget {
  final CountdownItem item;
  final DateTime now;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _CountdownHeroCard({
    required this.item,
    required this.now,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = item.resolveAccentColor(cs.brightness, cs.primary);
    final bg = item.resolveContainerColor(cs);
    final delta = item.daysDelta(now);
    final phaseText = delta > 0
        ? tr('还有', 'Left')
        : delta == 0
            ? tr('就是今天', 'Today')
            : tr('已过去', 'Elapsed');
    final displayNumber = delta == 0 ? tr('今天', 'Today') : '${delta.abs()}';
    final lunarLabel = item.lunarDisplayLabel(now);
    final dateText = item.hasTime
        ? '${item.effectiveDateLabel(now)} ${item.timeLabel}'
        : item.effectiveDateLabel(now);
    final subtitle = lunarLabel != null ? '$dateText · $lunarLabel' : dateText;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: accent.withValues(alpha: 0.24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      item.emoji,
                      style: const TextStyle(fontSize: 25),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (item.isPinned) ...[
                              Icon(Icons.push_pin, size: 14, color: accent),
                              const SizedBox(width: 4),
                            ],
                            Flexible(
                              child: Text(
                                item.title.isEmpty
                                    ? tr('未命名倒数日', 'Untitled')
                                    : item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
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
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      phaseText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: item.tags.isEmpty
                        ? Text(
                            item.repeatYearly
                                ? (item.isLunar
                                    ? tr('每年农历重复', 'Yearly lunar')
                                    : tr('每年重复', 'Yearly'))
                                : tr('点击查看精确计时', 'Tap for live clock'),
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          )
                        : Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final tag in item.tags.take(3))
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    tag,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: accent,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        displayNumber,
                        style: TextStyle(
                          fontSize: delta == 0 ? 34 : 46,
                          height: 1.0,
                          fontWeight: FontWeight.w800,
                          color: accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (delta != 0) ...[
                        const SizedBox(width: 4),
                        Text(
                          tr('天', 'd'),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: accent.withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountdownCard extends StatelessWidget {
  final CountdownItem item;
  final DateTime now;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _CountdownCard({
    required this.item,
    required this.now,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = item.resolveAccentColor(cs.brightness, cs.primary);
    final delta = item.daysDelta(now);
    final isToday = delta == 0;
    final isFuture = delta > 0;
    final displayNumber = isToday ? tr('今天', 'Today') : '${delta.abs()}';
    final statusLabel = isToday
        ? tr('就是今天', 'Today')
        : isFuture
            ? tr('剩余天数', 'Days left')
            : tr('已过去', 'Days ago');
    final lunarLabel = item.lunarDisplayLabel(now);
    final dateText = item.hasTime
        ? '${item.effectiveDateLabel(now)} ${item.timeLabel}'
        : item.effectiveDateLabel(now);
    final subtitle = lunarLabel != null ? '$dateText · $lunarLabel' : dateText;

    return Material(
      color: cs.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  item.emoji,
                  style: const TextStyle(fontSize: 22),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (item.isPinned) ...[
                          Icon(Icons.push_pin, size: 14, color: accent),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    if (item.tags.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final tag in item.tags.take(3))
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: accent,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    displayNumber,
                    style: TextStyle(
                      fontSize: isToday ? 22 : 28,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                      color: isFuture || isToday ? accent : cs.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    statusLabel,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: isFuture || isToday
                              ? accent.withValues(alpha: 0.8)
                              : cs.outline,
                          fontSize: 11,
                        ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountdownEditDialog extends StatefulWidget {
  final CountdownItem? existing;

  const _CountdownEditDialog({this.existing});

  @override
  State<_CountdownEditDialog> createState() => _CountdownEditDialogState();
}

class _CountdownEditDialogState extends State<_CountdownEditDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _tagCtrl;

  late DateTime _targetDate;
  late bool _hasTime;
  late TimeOfDay _time;

  late bool _isLunar;
  late int _lunarYear;
  late int _lunarMonth;
  late int _lunarDay;
  late bool _lunarLeap;

  late String _emoji;
  bool _showAllEmojis = false;
  double? _colorHue;
  late List<String> _tags;
  late bool _repeatYearly;
  late bool _isPinned;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final now = DateTime.now();
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _tagCtrl = TextEditingController();
    _targetDate = e?.targetDate ?? DateTime(now.year, now.month, now.day + 30);
    _hasTime = e?.hasTime ?? false;
    _time = TimeOfDay(
      hour: e?.targetHour ?? 9,
      minute: e?.targetMinute ?? 0,
    );
    _isLunar = e?.isLunar ?? false;
    final lunarInfo = CountdownItem.solarToLunar(_targetDate);
    _lunarYear = lunarInfo.year;
    _lunarMonth = e?.lunarMonth ?? lunarInfo.month;
    _lunarDay = e?.lunarDay ?? lunarInfo.day;
    _lunarLeap = e?.lunarLeap ?? lunarInfo.leap;
    _emoji = e?.emoji ?? '📅';
    _colorHue = e?.colorHue;
    _tags = List<String>.from(e?.tags ?? const []);
    _repeatYearly = e?.repeatYearly ?? false;
    _isPinned = e?.isPinned ?? false;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _tagCtrl.dispose();
    super.dispose();
  }

  void _syncSolarFromLunar() {
    final leapOfYear = CountdownItem.lunarLeapMonthOfYear(_lunarYear);
    if (_lunarLeap && leapOfYear != _lunarMonth) {
      _lunarLeap = false;
    }
    final maxDay = CountdownItem.lunarDaysInMonth(
      _lunarYear,
      _lunarMonth,
      leap: _lunarLeap,
    );
    if (_lunarDay > maxDay) {
      _lunarDay = maxDay;
    }
    final converted = CountdownItem.lunarToSolar(
      _lunarYear,
      _lunarMonth,
      _lunarDay,
      leap: _lunarLeap,
    );
    if (converted != null) {
      _targetDate = converted;
    }
  }

  CountdownItem _buildDraft({String? id}) {
    final now = DateTime.now().toUtc();
    return CountdownItem(
      id: id ?? widget.existing?.id ?? const Uuid().v4(),
      title: _titleCtrl.text.trim(),
      targetDate: DateTime(
        _targetDate.year,
        _targetDate.month,
        _targetDate.day,
      ),
      targetHour: _hasTime ? _time.hour : null,
      targetMinute: _hasTime ? _time.minute : null,
      lunarMonth: _isLunar ? _lunarMonth : null,
      lunarDay: _isLunar ? _lunarDay : null,
      lunarLeap: _isLunar ? _lunarLeap : false,
      emoji: _emoji,
      colorHue: _colorHue,
      tags: List<String>.from(_tags),
      repeatYearly: _repeatYearly,
      isPinned: _isPinned,
      notes: _notesCtrl.text.trim(),
      updatedAt: now,
    );
  }

  void _addCustomTag() {
    final t = _tagCtrl.text.trim();
    if (t.isEmpty) return;
    setState(() {
      if (!_tags.contains(t) && _tags.length < 8) {
        _tags.add(t);
      }
      _tagCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final draft = _buildDraft(id: 'preview');
    final lunarInfo = CountdownItem.solarToLunar(_targetDate);
    final leapMonth = CountdownItem.lunarLeapMonthOfYear(_lunarYear);
    final monthChoices = <({int month, bool leap, String label})>[
      for (var m = 1; m <= 12; m++) ...[
        (
          month: m,
          leap: false,
          label: CountdownItem.lunarMonthNames[m - 1],
        ),
        if (leapMonth == m)
          (
            month: m,
            leap: true,
            label: '闰${CountdownItem.lunarMonthNames[m - 1]}',
          ),
      ],
    ];
    final maxLunarDay = CountdownItem.lunarDaysInMonth(
      _lunarYear,
      _lunarMonth,
      leap: _lunarLeap,
    );
    final selectedMonthKey = _lunarLeap ? -_lunarMonth : _lunarMonth;

    return AlertDialog(
      title: Text(
        widget.existing == null
            ? tr('添加倒数日', 'Add countdown')
            : tr('编辑倒数日', 'Edit countdown'),
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Live preview card at top
              _CountdownHeroCard(item: draft, now: now),
              const SizedBox(height: 14),
              TextField(
                controller: _titleCtrl,
                autofocus: widget.existing == null,
                maxLength: 60,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: tr('名称', 'Title'),
                  hintText: tr('例如：春节、期末考试、纪念日', 'e.g. Spring Festival'),
                  border: const OutlineInputBorder(),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 14),
              // Solar / Lunar toggle
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(tr('公历', 'Solar')),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(tr('农历', 'Lunar')),
                    ),
                  ],
                  selected: {_isLunar},
                  onSelectionChanged: (sel) {
                    final lunar = sel.first;
                    setState(() {
                      _isLunar = lunar;
                      if (lunar) {
                        final info = CountdownItem.solarToLunar(_targetDate);
                        _lunarYear = info.year;
                        _lunarMonth = info.month;
                        _lunarDay = info.day;
                        _lunarLeap = info.leap;
                      }
                    });
                  },
                ),
              ),
              const SizedBox(height: 8),
              if (!_isLunar)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: Text(tr('目标日期', 'Target date')),
                  subtitle: Text(
                    '${draft.dateLabel} · ${lunarInfo.label}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final picked = await showCountdownDatePicker(
                      context: context,
                      initialDate: _targetDate,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      setState(() => _targetDate = picked);
                    }
                  },
                )
              else ...[
                Row(
                  children: [
                    Expanded(
                      flex: 11,
                      child: DropdownButtonFormField<int>(
                        value: _lunarYear.clamp(now.year - 10, now.year + 20),
                        decoration: InputDecoration(
                          labelText: tr('农历年', 'Year'),
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          for (var y = now.year - 10; y <= now.year + 20; y++)
                            DropdownMenuItem(value: y, child: Text('$y')),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() {
                            _lunarYear = v;
                            _syncSolarFromLunar();
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 11,
                      child: DropdownButtonFormField<int>(
                        value: selectedMonthKey,
                        decoration: InputDecoration(
                          labelText: tr('月', 'Month'),
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          for (final mc in monthChoices)
                            DropdownMenuItem(
                              value: mc.leap ? -mc.month : mc.month,
                              child: Text(mc.label),
                            ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() {
                            _lunarLeap = v < 0;
                            _lunarMonth = v.abs();
                            _syncSolarFromLunar();
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 10,
                      child: DropdownButtonFormField<int>(
                        value: _lunarDay.clamp(1, maxLunarDay),
                        decoration: InputDecoration(
                          labelText: tr('日', 'Day'),
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          for (var d = 1; d <= maxLunarDay; d++)
                            DropdownMenuItem(
                              value: d,
                              child: Text(CountdownItem.lunarDayNames[d - 1]),
                            ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() {
                            _lunarDay = v;
                            _syncSolarFromLunar();
                          });
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  tr(
                    '对应公历：${draft.dateLabel}',
                    'Solar date: ${draft.dateLabel}',
                  ),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('指定具体时间', 'Specific time')),
                subtitle: Text(
                  _hasTime
                      ? '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}'
                      : tr('全天（00:00）', 'All day (00:00)'),
                ),
                value: _hasTime,
                onChanged: (v) => setState(() => _hasTime = v),
              ),
              if (_hasTime)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.access_time_outlined),
                  title: Text(tr('选择时刻', 'Select time')),
                  trailing: Text(
                    '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: _time,
                    );
                    if (picked != null) {
                      setState(() => _time = picked);
                    }
                  },
                ),
              const SizedBox(height: 8),
              Text(
                tr('图标', 'Icon'),
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              Builder(
                builder: (context) {
                  final rowIcons = List<String>.from(
                    CountdownItem.quickEmojiPresets,
                  );
                  if (!rowIcons.contains(_emoji)) {
                    rowIcons[rowIcons.length - 1] = _emoji;
                  }
                  final extraIcons = CountdownItem.emojiPresets
                      .where((em) => !rowIcons.contains(em))
                      .toList();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final em in rowIcons)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(
                                    em,
                                    style: const TextStyle(fontSize: 16),
                                  ),
                                  selected: _emoji == em,
                                  showCheckmark: false,
                                  onSelected: (_) =>
                                      setState(() => _emoji = em),
                                ),
                              ),
                            ActionChip(
                              avatar: Icon(
                                _showAllEmojis
                                    ? Icons.expand_less_rounded
                                    : Icons.more_horiz_rounded,
                                size: 18,
                              ),
                              label: Text(
                                _showAllEmojis
                                    ? tr('收起', 'Less')
                                    : tr('更多', 'More'),
                              ),
                              onPressed: () => setState(
                                () => _showAllEmojis = !_showAllEmojis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_showAllEmojis) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final em in extraIcons)
                              ChoiceChip(
                                label: Text(
                                  em,
                                  style: const TextStyle(fontSize: 16),
                                ),
                                selected: _emoji == em,
                                showCheckmark: false,
                                onSelected: (_) => setState(() {
                                  _emoji = em;
                                  _showAllEmojis = false;
                                }),
                              ),
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Text(
                tr('主题色（自适应深浅色）', 'Accent hue (adaptive)'),
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _colorHue = null),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: cs.primary,
                        shape: BoxShape.circle,
                        border: _colorHue == null
                            ? Border.all(color: cs.onSurface, width: 2.5)
                            : null,
                      ),
                      child: _colorHue == null
                          ? const Icon(Icons.check,
                              size: 15, color: Colors.white)
                          : null,
                    ),
                  ),
                  for (final hue in CountdownItem.huePresets)
                    GestureDetector(
                      onTap: () => setState(() => _colorHue = hue),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: CountdownItem.accentFromHue(
                            hue,
                            cs.brightness,
                            cs.primary,
                          ),
                          shape: BoxShape.circle,
                          border: _colorHue == hue
                              ? Border.all(color: cs.onSurface, width: 2.5)
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                tr('标签', 'Tags'),
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tag in {
                    ...CountdownItem.tagPresets,
                    ..._tags,
                  })
                    FilterChip(
                      label: Text(tag),
                      selected: _tags.contains(tag),
                      onSelected: (sel) {
                        setState(() {
                          if (sel) {
                            if (!_tags.contains(tag)) _tags.add(tag);
                          } else {
                            _tags.remove(tag);
                          }
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _tagCtrl,
                      decoration: InputDecoration(
                        hintText: tr('自定义标签', 'Custom tag'),
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _addCustomTag(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: tr('添加标签', 'Add tag'),
                    onPressed: _addCustomTag,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _isLunar
                      ? tr('每年农历重复', 'Repeat yearly (lunar)')
                      : tr('每年重复', 'Repeat yearly'),
                ),
                subtitle: Text(
                  tr('适合生日、节日和纪念日', 'Great for birthdays and holidays'),
                ),
                value: _repeatYearly,
                onChanged: (v) => setState(() => _repeatYearly = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('置顶显示', 'Pin to top')),
                value: _isPinned,
                onChanged: (v) => setState(() => _isPinned = v),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _notesCtrl,
                maxLines: 3,
                minLines: 2,
                decoration: InputDecoration(
                  labelText: tr('备注（仅详情页显示）', 'Notes (detail view only)'),
                  border: const OutlineInputBorder(),
                ),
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
          onPressed: () {
            final title = _titleCtrl.text.trim();
            if (title.isEmpty) return;
            Navigator.of(context).pop(_buildDraft());
          },
          child: Text(tr('保存', 'Save')),
        ),
      ],
    );
  }
}
