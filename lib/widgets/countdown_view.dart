import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../language.dart';
import '../models/countdown_item.dart';
import '../models/holiday_engine.dart';
import '../state/app_controller.dart';
import 'countdown_date_picker.dart';
import 'countdown_detail_page.dart';

Future<void> openHolidaySettingsDialog(
  BuildContext context,
  AppController controller,
) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('节日提醒设置', 'Holiday settings')),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: HolidaySettingsContent(controller: controller),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(tr('完成', 'Done')),
        ),
      ],
    ),
  );
}

class HolidaySettingsContent extends StatelessWidget {
  final AppController controller;

  const HolidaySettingsContent({super.key, required this.controller});

  Future<void> _addCustomLeadDay(
    BuildContext context,
    List<int> current,
    ValueChanged<List<int>> onChanged,
  ) async {
    final textCtrl = TextEditingController();
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('自定义提前天数', 'Custom lead days')),
        content: TextField(
          controller: textCtrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: tr('输入 0–90（0 表示当天）', 'Enter 0–90 (0 = on day)'),
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (v) {
            final parsed = int.tryParse(v.trim());
            if (parsed != null && parsed >= 0 && parsed <= 90) {
              Navigator.of(ctx).pop(parsed);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('取消', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(textCtrl.text.trim());
              if (parsed != null && parsed >= 0 && parsed <= 90) {
                Navigator.of(ctx).pop(parsed);
              }
            },
            child: Text(tr('添加', 'Add')),
          ),
        ],
      ),
    );
    textCtrl.dispose();
    if (picked == null) return;
    final next = {...current, picked}.toList()..sort((a, b) => b.compareTo(a));
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (ctx, _) {
        final prefs = controller.holidayPrefs;
        final cs = Theme.of(ctx).colorScheme;

        Widget buildCategoryGroup(HolidayCategory category) {
          final enabled = prefs.isCategoryEnabled(category);
          final specs = HolidayEngine.specsForCategory(category);
          return ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(left: 12),
            initiallyExpanded: enabled,
            title: Text(
              category.label,
              style: Theme.of(ctx)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              tr('${specs.length} 个', '${specs.length} items'),
              style: Theme.of(ctx)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(
                  value: enabled,
                  onChanged: (v) {
                    final next = switch (category) {
                      HolidayCategory.publicHoliday =>
                        prefs.copyWith(showPublicHolidays: v),
                      HolidayCategory.commonFestival =>
                        prefs.copyWith(showCommonFestivals: v),
                    };
                    controller.updateHolidayPrefs(next);
                  },
                ),
                const Icon(Icons.expand_more, size: 18),
              ],
            ),
            children: [
              for (final spec in specs)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  enabled: enabled,
                  value: !prefs.disabledIds.contains(spec.id),
                  title: Text('${spec.emoji} ${spec.title}'),
                  onChanged: enabled
                      ? (checked) {
                          final nextDisabled =
                              Set<String>.from(prefs.disabledIds);
                          if (checked == true) {
                            nextDisabled.remove(spec.id);
                          } else {
                            nextDisabled.add(spec.id);
                          }
                          controller.updateHolidayPrefs(
                            prefs.copyWith(disabledIds: nextDisabled),
                          );
                        }
                      : null,
                ),
            ],
          );
        }

        Widget buildLeadChips({
          required String label,
          required List<int> selected,
          required ValueChanged<List<int>> onChanged,
        }) {
          final allOptions = {7, 3, 1, 0, ...selected}.toList()
            ..sort((a, b) => b.compareTo(a));
          return Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(ctx)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final days in allOptions)
                      FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          days == 0
                              ? tr('当天', 'On day')
                              : tr('提前$days天', '${days}d before'),
                        ),
                        selected: selected.contains(days),
                        onSelected: (sel) {
                          final next = Set<int>.from(selected);
                          if (sel) {
                            next.add(days);
                          } else {
                            next.remove(days);
                          }
                          onChanged(
                            next.toList()..sort((a, b) => b.compareTo(a)),
                          );
                        },
                      ),
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.add, size: 15),
                      label: Text(tr('自定义', 'Custom')),
                      onPressed: () =>
                          _addCustomLeadDay(ctx, selected, onChanged),
                    ),
                  ],
                ),
              ],
            ),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            buildCategoryGroup(HolidayCategory.publicHoliday),
            buildCategoryGroup(HolidayCategory.commonFestival),
            const Divider(height: 20),
            Text(
              tr('通知提醒', 'Notifications'),
              style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('开启节日系统通知提醒', 'Send holiday notifications')),
              subtitle: Text(tr(
                '法定节假日默认提前 7 天，常见节日默认提前 3 天',
                'Defaults: 7 days before public holidays, 3 days before festivals',
              )),
              value: prefs.notifyHolidays,
              onChanged: (v) => controller.updateHolidayPrefs(
                prefs.copyWith(notifyHolidays: v),
              ),
            ),
            if (prefs.notifyHolidays) ...[
              buildLeadChips(
                label: tr('法定节假日提醒提前量', 'Public holiday lead days'),
                selected: prefs.publicHolidayLeadDays,
                onChanged: (next) => controller.updateHolidayPrefs(
                  prefs.copyWith(publicHolidayLeadDays: next),
                ),
              ),
              buildLeadChips(
                label: tr('常见节日提醒提前量', 'Common festival lead days'),
                selected: prefs.commonFestivalLeadDays,
                onChanged: (next) => controller.updateHolidayPrefs(
                  prefs.copyWith(commonFestivalLeadDays: next),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('日常提醒时刻', 'Alert time')),
                trailing: Text(
                  prefs.notifyTimeLabel,
                  style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: ctx,
                    initialTime: TimeOfDay(
                      hour: prefs.notifyHour,
                      minute: prefs.notifyMinute,
                    ),
                  );
                  if (picked == null) return;
                  await controller.updateHolidayPrefs(
                    prefs.copyWith(
                      notifyHour: picked.hour,
                      notifyMinute: picked.minute,
                    ),
                  );
                },
              ),
            ],
            const Divider(height: 20),
            Text(
              tr('展示与月历', 'Display & Calendar'),
              style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('收纳折叠多余节假日', 'Stack extra holidays')),
              subtitle: Text(tr(
                '「全部」页展示最近 2 个节假日，其余收进下方叠卡收纳箱',
                'Show the next 2 holidays on All tab; stack the rest below',
              )),
              value: prefs.compactHolidayList,
              onChanged: (v) => controller.updateHolidayPrefs(
                prefs.copyWith(compactHolidayList: v),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                tr('焦点与小组件优先个人倒数日', 'Prefer personal items for hero & widget'),
              ),
              value: prefs.preferPersonalForHeroAndWidget,
              onChanged: (v) => controller.updateHolidayPrefs(
                prefs.copyWith(preferPersonalForHeroAndWidget: v),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                tr('月历显示农历、节气、节日与倒数日', 'Show lunar, festivals & countdowns in Calendar'),
              ),
              value: prefs.showCalendarDecorations,
              onChanged: (v) => controller.updateHolidayPrefs(
                prefs.copyWith(showCalendarDecorations: v),
              ),
            ),
          ],
        );
      },
    );
  }
}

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
  String _filter = 'all'; // 'all' | 'personal' | 'holidays' | 'week' | 'tag:<name>'
  Timer? _ticker;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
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

  Future<void> _togglePin(CountdownItem item) async {
    if (item.isBuiltIn) {
      await widget.controller.setBuiltInHolidayOverride(
        item.id,
        isPinned: !item.isPinned,
      );
    } else {
      await widget.controller.saveCountdown(
        item.copyWith(isPinned: !item.isPinned),
      );
    }
  }

  Future<bool> _confirmDelete(BuildContext context, CountdownItem item) async {
    if (item.isBuiltIn) {
      await openHolidaySettingsDialog(context, widget.controller);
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
    final now = _now;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final allItems = widget.controller.countdowns;
        final holidayPrefs = widget.controller.holidayPrefs;
        final hasBuiltIns = allItems.any((c) => c.isBuiltIn);
        final tagSet = <String>{};
        for (final item in allItems) {
          tagSet.addAll(item.tags);
        }
        final tags = tagSet.toList()..sort();
        if (_filter.startsWith('tag:') &&
            !tags.contains(_filter.substring(4))) {
          _filter = 'all';
        }
        if (_filter == 'holidays' && !hasBuiltIns) {
          _filter = 'all';
        }

        final collapsedHolidays = <CountdownItem>[];
        final filtered = () {
          if (_filter == 'personal') {
            return allItems.where((item) => !item.isBuiltIn).toList();
          }
          if (_filter == 'holidays') {
            return allItems.where((item) => item.isBuiltIn).toList();
          }
          if (_filter == 'week') {
            return allItems.where((item) {
              final d = item.daysDelta(now);
              return d >= 0 && d <= 7;
            }).toList();
          }
          if (_filter.startsWith('tag:')) {
            final tag = _filter.substring(4);
            return allItems.where((item) => item.tags.contains(tag)).toList();
          }
          if (!holidayPrefs.compactHolidayList) return allItems;
          final kept = <CountdownItem>[];
          var shownHolidays = 0;
          for (final item in allItems) {
            if (!item.isBuiltIn || item.isPinned) {
              kept.add(item);
              continue;
            }
            if (shownHolidays < 2) {
              kept.add(item);
              shownHolidays++;
            } else {
              collapsedHolidays.add(item);
            }
          }
          return kept;
        }();

        // Order spotlight candidates: personal/pinned first when preference is enabled
        final ordered = List<CountdownItem>.from(filtered);
        if (_filter == 'all' && holidayPrefs.preferPersonalForHeroAndWidget) {
          ordered.sort((a, b) {
            final aPref = a.isPinned || !a.isBuiltIn;
            final bPref = b.isPinned || !b.isBuiltIn;
            if (aPref != bPref) return aPref ? -1 : 1;
            return 0;
          });
        }

        // Top 1 featured horizontal hero card; remaining items use compact cards
        final hero = ordered.isNotEmpty ? ordered.first : null;
        final rest = ordered.length > 1
            ? ordered.sublist(1)
            : const <CountdownItem>[];
        final restUpcoming = rest.where((c) => c.daysDelta(now) >= 0).toList();
        final restPast = rest.where((c) => c.daysDelta(now) < 0).toList();

        return Scaffold(
          backgroundColor: cs.surfaceContainerLow,
          appBar: AppBar(
            backgroundColor: cs.surfaceContainerLow,
            title: Text(tr('倒数纪念日', 'Countdowns')),
            actions: [
              IconButton(
                tooltip: tr('添加倒数日', 'Add countdown'),
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _openEditor(context),
              ),
              IconButton(
                tooltip: tr('节日提醒设置', 'Holiday settings'),
                icon: const Icon(Icons.settings_outlined),
                onPressed: () =>
                    openHolidaySettingsDialog(context, widget.controller),
              ),
            ],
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
                            '还没有倒数纪念日，点右上角 + 添加一个吧',
                            'No countdowns yet. Tap + to add one.',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                        const SizedBox(height: 18),
                        OutlinedButton.icon(
                          onPressed: () => openHolidaySettingsDialog(
                              context, widget.controller),
                          icon: const Icon(Icons.tune_rounded, size: 18),
                          label: Text(tr('开启节假日提醒', 'Holiday settings')),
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
                                  label: Text(tr('我的', 'Personal')),
                                  selected: _filter == 'personal',
                                  onSelected: (_) =>
                                      setState(() => _filter = 'personal'),
                                ),
                              ),
                              if (hasBuiltIns)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(tr('节假日', 'Holidays')),
                                    selected: _filter == 'holidays',
                                    onSelected: (_) =>
                                        setState(() => _filter = 'holidays'),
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
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 6, 16, 28),
                                  children: [
                                    if (hero != null)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 12),
                                        child: _CountdownHeroCard(
                                          item: hero,
                                          now: now,
                                          onTogglePin: () => _togglePin(hero),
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
                                          onTogglePin: () => _togglePin(item),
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
                                            onTogglePin: () => _togglePin(item),
                                            onTap: () =>
                                                _openDetail(context, item),
                                            onLongPress: () =>
                                                _confirmDelete(context, item),
                                          ),
                                        ),
                                    ],
                                    if (collapsedHolidays.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: _HolidayDeckCard(
                                          holidays: collapsedHolidays,
                                          onTap: () => setState(
                                            () => _filter = 'holidays',
                                          ),
                                        ),
                                      ),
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

class _HolidayDeckCard extends StatelessWidget {
  final List<CountdownItem> holidays;
  final VoidCallback onTap;

  const _HolidayDeckCard({
    required this.holidays,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final backLayers = (holidays.length - 1).clamp(0, 2);
    final previewNames = holidays.take(3).map((h) => h.title).join(' · ');
    final previewEmojis = holidays.take(3).map((h) => h.emoji).join(' ');

    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var layer = backLayers; layer >= 1; layer--)
          Positioned(
            left: layer * 10.0,
            right: layer * 10.0,
            top: layer * 7.0,
            bottom: -layer * 7.0,
            child: Container(
              decoration: BoxDecoration(
                color: cs.surfaceContainerLowest.withValues(
                  alpha: layer == 1 ? 0.85 : 0.65,
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: cs.outlineVariant.withValues(
                    alpha: layer == 1 ? 0.45 : 0.28,
                  ),
                ),
              ),
            ),
          ),
        Material(
          color: cs.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      previewEmojis,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(
                            '还有 ${holidays.length} 个节假日',
                            '${holidays.length} more holidays',
                          ),
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          previewNames,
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
                  Text(
                    tr('展开', 'View'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: cs.primary,
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: cs.primary),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CountdownHeroCard extends StatelessWidget {
  final CountdownItem item;
  final DateTime now;
  final VoidCallback? onTogglePin;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _CountdownHeroCard({
    required this.item,
    required this.now,
    this.onTogglePin,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = item.resolveAccentColor(cs.brightness, cs.primary);
    final bg = item.resolveContainerColor(cs);
    final delta = item.daysDelta(now);
    final isPublicToday =
        delta == 0 && HolidayEngine.isPublicHolidayId(item.id);
    final phaseText = isPublicToday
        ? tr('就是今天 · 享受假期吧', 'Today · Enjoy!')
        : delta > 0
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
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: accent.withValues(alpha: 0.24)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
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
                  style: const TextStyle(fontSize: 24),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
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
                      const SizedBox(height: 6),
                      Wrap(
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
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          phaseText,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ),
                      if (onTogglePin != null) ...[
                        const SizedBox(width: 2),
                        IconButton(
                          tooltip: item.isPinned
                              ? tr('取消置顶', 'Unpin')
                              : tr('置顶', 'Pin'),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 28, minHeight: 28),
                          icon: Icon(
                            item.isPinned
                                ? Icons.push_pin_rounded
                                : Icons.push_pin_outlined,
                            size: 16,
                            color: item.isPinned ? accent : cs.outline,
                          ),
                          onPressed: onTogglePin,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        displayNumber,
                        style: TextStyle(
                          fontSize: delta == 0 ? 24 : 34,
                          height: 1.0,
                          fontWeight: FontWeight.w800,
                          color: accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (delta != 0) ...[
                        const SizedBox(width: 3),
                        Text(
                          tr('天', 'd'),
                          style: TextStyle(
                            fontSize: 13,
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
  final VoidCallback? onTogglePin;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _CountdownCard({
    required this.item,
    required this.now,
    this.onTogglePin,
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
    final isPublicToday = isToday && HolidayEngine.isPublicHolidayId(item.id);
    final displayNumber = isToday ? tr('今天', 'Today') : '${delta.abs()}';
    final statusLabel = isPublicToday
        ? tr('享受假期吧', 'Enjoy!')
        : isToday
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  item.emoji,
                  style: const TextStyle(fontSize: 21),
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
                          Icon(Icons.push_pin_rounded, size: 13, color: accent),
                          const SizedBox(width: 3),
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
                    const SizedBox(height: 2),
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
                      const SizedBox(height: 4),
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
              if (onTogglePin != null)
                IconButton(
                  tooltip:
                      item.isPinned ? tr('取消置顶', 'Unpin') : tr('置顶', 'Pin'),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 30, minHeight: 30),
                  icon: Icon(
                    item.isPinned
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                    size: 16,
                    color: item.isPinned ? accent : cs.outline,
                  ),
                  onPressed: onTogglePin,
                ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    displayNumber,
                    style: TextStyle(
                      fontSize: isToday ? 20 : 26,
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
                              ? accent.withValues(alpha: 0.85)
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
  static const _uuid = Uuid();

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
  double? _colorHue;
  late List<String> _tags;
  late CountdownRepeatMode _repeatMode;
  late int _repeatIntervalDays;
  late final TextEditingController _intervalCtrl;
  int? _reminderDaysBefore;
  late bool _isPinned;
  bool _showAllEmojis = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final now = DateTime.now();
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _tagCtrl = TextEditingController();
    _targetDate = e?.targetDate ?? DateTime(now.year, now.month, now.day);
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
    _repeatMode = e?.effectiveRepeatMode ?? CountdownRepeatMode.none;
    _repeatIntervalDays = (e?.repeatIntervalDays ?? 30) < 1
        ? 30
        : e!.repeatIntervalDays!;
    _intervalCtrl = TextEditingController(text: '$_repeatIntervalDays');
    _reminderDaysBefore = e?.reminderDaysBefore;
    _isPinned = e?.isPinned ?? false;
    if (_isLunar) {
      _syncSolarFromLunar();
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _tagCtrl.dispose();
    _intervalCtrl.dispose();
    super.dispose();
  }

  void _syncSolarFromLunar() {
    final maxDay = CountdownItem.lunarDaysInMonth(
      _lunarYear,
      _lunarMonth,
      leap: _lunarLeap,
    );
    if (_lunarDay > maxDay) _lunarDay = maxDay;
    final leapOfYear = CountdownItem.lunarLeapMonthOfYear(_lunarYear);
    if (_lunarLeap && leapOfYear != _lunarMonth) {
      _lunarLeap = false;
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
      id: id ?? widget.existing?.id ?? _uuid.v4(),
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
      repeatYearly: _repeatMode == CountdownRepeatMode.yearly,
      repeatMode: _repeatMode,
      repeatIntervalDays: _repeatMode == CountdownRepeatMode.everyNDays
          ? (_repeatIntervalDays < 1 ? 1 : _repeatIntervalDays)
          : null,
      reminderDaysBefore: _reminderDaysBefore,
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
        (month: m, leap: false, label: CountdownItem.lunarMonthNames[m - 1]),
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
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(tr('公历', 'Solar'))),
                    ButtonSegment(value: true, label: Text(tr('农历', 'Lunar'))),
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
                  subtitle: Text('${draft.dateLabel} · ${lunarInfo.label}'),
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
                  tr('对应公历：${draft.dateLabel}',
                      'Solar date: ${draft.dateLabel}'),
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
              Text(tr('图标', 'Icon'),
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              Builder(builder: (context) {
                final rowIcons =
                    List<String>.from(CountdownItem.quickEmojiPresets);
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
                                label: Text(em,
                                    style: const TextStyle(fontSize: 16)),
                                selected: _emoji == em,
                                showCheckmark: false,
                                onSelected: (_) => setState(() => _emoji = em),
                              ),
                            ),
                          ActionChip(
                            avatar: Icon(
                              _showAllEmojis
                                  ? Icons.expand_less_rounded
                                  : Icons.more_horiz_rounded,
                              size: 18,
                            ),
                            label: Text(_showAllEmojis
                                ? tr('收起', 'Less')
                                : tr('更多', 'More')),
                            onPressed: () => setState(
                                () => _showAllEmojis = !_showAllEmojis),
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
                              label: Text(em,
                                  style: const TextStyle(fontSize: 16)),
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
              }),
              const SizedBox(height: 12),
              Text(tr('主题色（自适应深浅色）', 'Accent hue (adaptive)'),
                  style: Theme.of(context).textTheme.labelLarge),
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
              Text(tr('标签', 'Tags'),
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tag in {...CountdownItem.tagPresets, ..._tags})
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
              const SizedBox(height: 10),
              Text(tr('重复周期', 'Repeat'),
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final opt in [
                    (CountdownRepeatMode.none, tr('不重复', 'Never')),
                    (
                      CountdownRepeatMode.yearly,
                      _isLunar ? tr('每年农历', 'Yearly (lunar)') : tr('每年', 'Yearly')
                    ),
                    (CountdownRepeatMode.monthly, tr('每月', 'Monthly')),
                    (CountdownRepeatMode.everyNDays, tr('每 N 天', 'Every N d')),
                  ])
                    ChoiceChip(
                      label: Text(opt.$2),
                      selected: _repeatMode == opt.$1,
                      onSelected: (_) => setState(() => _repeatMode = opt.$1),
                    ),
                ],
              ),
              if (_repeatMode == CountdownRepeatMode.everyNDays) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(tr('每', 'Every')),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 80,
                      child: TextField(
                        controller: _intervalCtrl,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) {
                          final n = int.tryParse(v.trim());
                          if (n != null && n >= 1) {
                            _repeatIntervalDays = n.clamp(1, 3650);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(tr('天重复（续费 / 维护）', 'days')),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Text(tr('提前提醒通知', 'Reminder alert'),
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final opt in [
                    (null, tr('不提醒', 'Off')),
                    (0, tr('当天', 'On day')),
                    (1, tr('提前 1 天', '1d before')),
                    (3, tr('提前 3 天', '3d before')),
                    (7, tr('提前 7 天', '7d before')),
                  ])
                    ChoiceChip(
                      label: Text(opt.$2),
                      selected: _reminderDaysBefore == opt.$1,
                      onSelected: (_) =>
                          setState(() => _reminderDaysBefore = opt.$1),
                    ),
                ],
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
