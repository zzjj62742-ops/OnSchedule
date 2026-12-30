import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/countdown_item.dart';
import 'package:onschedule/models/custom_repeat.dart';
import 'package:onschedule/models/task_item.dart';

void main() {
  test('CustomRepeatSpec encodes, parses and computes nextOccurrence', () {
    final every3 = CustomRepeatSpec.everyDays(3);
    expect(CustomRepeatSpec.parse(every3.encode())?.label, '每 3 天');
    expect(
      every3.nextOccurrence(DateTime(2026, 12, 30, 9, 0)),
      DateTime(2027, 1, 2, 9, 0),
    );

    final mwf = CustomRepeatSpec.weeklyDays([5, 1, 3]);
    expect(mwf.encode(), 'weekly_days:1,3,5');
    expect(CustomRepeatSpec.parse(mwf.encode())?.label, '每周一、三、五');
    // 2026-12-30 is Wednesday (3) -> next is Friday 2027-01-01 (5)
    expect(
      mwf.nextOccurrence(DateTime(2026, 12, 30, 14, 30)),
      DateTime(2027, 1, 1, 14, 30),
    );

    final lunar = CustomRepeatSpec.lunarYearly(1, 1);
    expect(CustomRepeatSpec.parse(lunar.encode())?.label, '每年农历正月初一');
    final nextSpring = lunar.nextOccurrence(DateTime(2026, 12, 30, 8, 0));
    expect(nextSpring, DateTime(2027, 2, 6, 8, 0));
  });

  test('TaskItem delegates nextRepeatOccurrence to custom spec', () {
    final task = TaskItem(
      id: 't1',
      listId: 'inbox',
      title: '换滤芯',
      repeatRule: RepeatRule.custom,
      repeatCustom: 'every_days:10',
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: DateTime.utc(2026, 12, 1),
    );
    expect(task.repeatDisplayLabel, '每 10 天');
    expect(
      task.nextRepeatOccurrence(DateTime(2026, 12, 20, 10, 0)),
      DateTime(2026, 12, 30, 10, 0),
    );
    final json = task.toJson();
    expect(json['repeatCustom'], 'every_days:10');
    final roundTrip = TaskItem.fromJson(json);
    expect(roundTrip.repeatCustom, 'every_days:10');
  });

  test('CountdownItem monthly and everyNDays repeat modes roll forward', () {
    final now = DateTime(2026, 12, 30);
    final monthly = CountdownItem(
      id: 'sub',
      title: '会员续费',
      targetDate: DateTime(2026, 10, 31),
      repeatMode: CountdownRepeatMode.monthly,
      reminderDaysBefore: 3,
      updatedAt: DateTime.utc(2026, 10, 1),
    );
    expect(monthly.effectiveTargetDate(now), DateTime(2026, 12, 31));
    final json = monthly.toJson();
    expect(json['repeatMode'], 'monthly');
    expect(json['reminderDaysBefore'], 3);
    final restored = CountdownItem.fromJson(json);
    expect(restored.effectiveRepeatMode, CountdownRepeatMode.monthly);
    expect(restored.reminderDaysBefore, 3);

    final every14 = CountdownItem(
      id: 'filter',
      title: '换牙刷头',
      targetDate: DateTime(2026, 12, 1),
      repeatMode: CountdownRepeatMode.everyNDays,
      repeatIntervalDays: 14,
      updatedAt: DateTime.utc(2026, 12, 1),
    );
    // Dec 1 -> Dec 15 -> Dec 29 -> Jan 12
    expect(every14.effectiveTargetDate(now), DateTime(2027, 1, 12));
  });
}
