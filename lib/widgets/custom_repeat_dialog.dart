import 'package:flutter/material.dart';

import '../language.dart';
import '../models/custom_repeat.dart';

Future<CustomRepeatSpec?> showCustomRepeatDialog(
  BuildContext context, {
  CustomRepeatSpec? initial,
}) async {
  var kind = initial?.kind ?? CustomRepeatKind.everyDays;
  var intervalDays = initial?.intervalDays ?? 2;
  final intervalCtrl = TextEditingController(text: '$intervalDays');
  final weekdays = <int>{...(initial?.weekdays ?? const [1])};
  var lunarMonth = initial?.lunarMonth ?? 1;
  var lunarDay = initial?.lunarDay ?? 1;

  const weekdayLabels = ['一', '二', '三', '四', '五', '六', '日'];
  const lunarMonths = [
    '正月', '二月', '三月', '四月', '五月', '六月',
    '七月', '八月', '九月', '十月', '冬月', '腊月',
  ];
  const lunarDays = [
    '初一', '初二', '初三', '初四', '初五', '初六', '初七', '初八', '初九', '初十',
    '十一', '十二', '十三', '十四', '十五', '十六', '十七', '十八', '十九', '二十',
    '廿一', '廿二', '廿三', '廿四', '廿五', '廿六', '廿七', '廿八', '廿九', '三十',
  ];

  final result = await showDialog<CustomRepeatSpec>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        return AlertDialog(
          title: Text(tr('自定义重复', 'Custom repeat')),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<CustomRepeatKind>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: CustomRepeatKind.everyDays,
                      label: Text(tr('每 X 天', 'Every N d')),
                    ),
                    ButtonSegment(
                      value: CustomRepeatKind.weeklyDays,
                      label: Text(tr('每周几', 'Weekdays')),
                    ),
                    ButtonSegment(
                      value: CustomRepeatKind.lunarYearly,
                      label: Text(tr('农历年', 'Lunar')),
                    ),
                  ],
                  selected: {kind},
                  onSelectionChanged: (sel) => setState(() => kind = sel.first),
                ),
                const SizedBox(height: 16),
                if (kind == CustomRepeatKind.everyDays)
                  Row(
                    children: [
                      Text(tr('每', 'Every')),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 84,
                        child: TextField(
                          controller: intervalCtrl,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          decoration: const InputDecoration(
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) {
                            final parsed = int.tryParse(v.trim());
                            if (parsed != null && parsed >= 1) {
                              intervalDays = parsed.clamp(1, 3650);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(tr('天重复一次', 'day(s)')),
                    ],
                  )
                else if (kind == CustomRepeatKind.weeklyDays)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var d = 1; d <= 7; d++)
                        FilterChip(
                          label: Text(tr('周${weekdayLabels[d - 1]}', weekdayLabels[d - 1])),
                          selected: weekdays.contains(d),
                          onSelected: (sel) {
                            setState(() {
                              if (sel) {
                                weekdays.add(d);
                              } else if (weekdays.length > 1) {
                                weekdays.remove(d);
                              }
                            });
                          },
                        ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: lunarMonth,
                          decoration: InputDecoration(
                            labelText: tr('农历月', 'Lunar month'),
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                          items: [
                            for (var m = 1; m <= 12; m++)
                              DropdownMenuItem(
                                value: m,
                                child: Text(lunarMonths[m - 1]),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => lunarMonth = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: lunarDay,
                          decoration: InputDecoration(
                            labelText: tr('农历日', 'Lunar day'),
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                          items: [
                            for (var d = 1; d <= 30; d++)
                              DropdownMenuItem(
                                value: d,
                                child: Text(lunarDays[d - 1]),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => lunarDay = v);
                          },
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(tr('取消', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                final spec = switch (kind) {
                  CustomRepeatKind.everyDays => CustomRepeatSpec.everyDays(
                      (int.tryParse(intervalCtrl.text.trim()) ?? intervalDays)
                          .clamp(1, 3650),
                    ),
                  CustomRepeatKind.weeklyDays =>
                    CustomRepeatSpec.weeklyDays(weekdays),
                  CustomRepeatKind.lunarYearly =>
                    CustomRepeatSpec.lunarYearly(lunarMonth, lunarDay),
                };
                Navigator.of(ctx).pop(spec);
              },
              child: Text(tr('确定', 'OK')),
            ),
          ],
        );
      },
    ),
  );
  intervalCtrl.dispose();
  return result;
}
