import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../language.dart';
import '../models/task_item.dart';
import '../models/planning.dart';

typedef Schedule = ({DateTime? due, DateTime? alarm, RepeatRule repeat});
Future<TimeOfDay?> timeWheel(BuildContext context, DateTime? initial,
    {bool alarm = false}) async {
  final timed = initial != null && !isDateOnlyDue(initial);
  var h = timed
      ? initial.hour
      : alarm
          ? 8
          : 18;
  var m = timed ? initial.minute : 0;
  return showModalBottomSheet<TimeOfDay>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(tr('取消', 'Cancel'))),
            Text(tr('选择时间', 'Time')),
            TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, TimeOfDay(hour: h, minute: m)),
                child: Text(tr('完成', 'Done')))
          ]),
          SizedBox(
              height: 180,
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _Wheel(24, h, (v) => h = v),
                    const Text(' : '),
                    _Wheel(60, m, (v) => m = v)
                  ])),
        ]));
      });
}

Future<Schedule?> scheduleSheet(BuildContext context, DateTime? due,
    DateTime? alarm, RepeatRule repeat) async {
  due = due?.toLocal();
  alarm = alarm?.toLocal();
  var day = due ?? DateTime.now();
  DateTime at(TimeOfDay t) =>
      DateTime(day.year, day.month, day.day, t.hour, t.minute);
  return showModalBottomSheet<Schedule>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
            final timed = due != null && !isDateOnlyDue(due!);
            final fmt = DateFormat('HH:mm');
            Widget row(bool reminder) {
              final value = reminder
                  ? alarm
                  : timed
                      ? due
                      : null;
              return ListTile(
                  leading: Icon(reminder ? Icons.alarm : Icons.schedule),
                  title:
                      Text(reminder ? tr('提醒', 'Reminder') : tr('时间', 'Time')),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(value == null
                        ? tr('无', 'None')
                        : reminder
                            ? DateFormat('M/d HH:mm').format(value)
                            : fmt.format(value)),
                    if (value != null)
                      IconButton(
                          icon: const Icon(Icons.close, size: 17),
                          onPressed: () => refresh(() {
                                if (reminder) {
                                  alarm = null;
                                } else {
                                  due = dateOnlyDue(day);
                                }
                              }))
                    else
                      const Icon(Icons.chevron_right)
                  ]),
                  onTap: () async {
                    var date = day;
                    if (reminder) {
                      final result = await showDatePicker(
                          context: ctx,
                          initialDate: alarm ?? day,
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2200));
                      if (result == null || !ctx.mounted) return;
                      date = result;
                    }
                    final t = await timeWheel(ctx, value, alarm: reminder);
                    if (t == null || !ctx.mounted) return;
                    refresh(() {
                      if (reminder) {
                        alarm = DateTime(
                            date.year, date.month, date.day, t.hour, t.minute);
                      } else {
                        due = at(t);
                      }
                    });
                  });
            }

            return SafeArea(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Row(children: [
                        IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close)),
                        Text(tr('日期', 'Date'),
                            style: Theme.of(ctx).textTheme.titleMedium),
                        const Spacer(),
                        TextButton(
                            onPressed: () => refresh(() => due = null),
                            child: Text(due == null
                                ? tr('无日期', 'Undated')
                                : tr('清除日期', 'Clear date'))),
                        IconButton(
                            tooltip: tr('确定', 'OK'),
                            onPressed: () => Navigator.pop(
                                ctx, (due: due, alarm: alarm, repeat: repeat)),
                            icon: const Icon(Icons.check))
                      ]),
                      CalendarDatePicker(
                          key: ValueKey(due == null),
                          initialDate: due,
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2200),
                          onDateChanged: (v) => refresh(() {
                                day = v;
                                due = timed
                                    ? at(TimeOfDay.fromDateTime(due!))
                                    : dateOnlyDue(v);
                              })),
                      row(false),
                      row(true),
                      ListTile(
                          leading: const Icon(Icons.repeat),
                          title: Text(tr('重复', 'Repeat')),
                          trailing: DropdownButton<RepeatRule>(
                              value: repeat,
                              underline: const SizedBox(),
                              items: [
                                for (final r in RepeatRule.values)
                                  DropdownMenuItem(
                                      value: r, child: Text(r.label))
                              ],
                              onChanged: (v) => refresh(() => repeat = v!)))
                    ])));
          }));
}

class _Wheel extends StatefulWidget {
  final int count, initial;
  final ValueChanged<int> change;
  const _Wheel(this.count, this.initial, this.change);
  @override
  State<_Wheel> createState() => _WheelState();
}

class _WheelState extends State<_Wheel> {
  late final controller =
      FixedExtentScrollController(initialItem: widget.initial);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
      width: 104,
      child: CupertinoPicker(
          looping: true,
          itemExtent: 48,
          diameterRatio: 1.45,
          scrollController: controller,
          onSelectedItemChanged: widget.change,
          children: List.generate(
              widget.count,
              (i) => Center(
                  child: Text(i.toString().padLeft(2, '0'),
                      style: Theme.of(context).textTheme.headlineMedium)))));
}
