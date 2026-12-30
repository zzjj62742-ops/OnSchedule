import '../language.dart';
import 'countdown_item.dart';

enum CustomRepeatKind {
  everyDays,
  weeklyDays,
  lunarYearly,
}

class CustomRepeatSpec {
  final CustomRepeatKind kind;
  final int intervalDays;
  final List<int> weekdays; // 1 = Mon .. 7 = Sun
  final int lunarMonth; // 1..12
  final int lunarDay; // 1..30

  const CustomRepeatSpec({
    required this.kind,
    this.intervalDays = 2,
    this.weekdays = const [1],
    this.lunarMonth = 1,
    this.lunarDay = 1,
  });

  factory CustomRepeatSpec.everyDays(int days) => CustomRepeatSpec(
        kind: CustomRepeatKind.everyDays,
        intervalDays: days < 1 ? 1 : days,
      );

  factory CustomRepeatSpec.weeklyDays(Iterable<int> days) {
    final cleaned = days.where((d) => d >= 1 && d <= 7).toSet().toList()
      ..sort();
    return CustomRepeatSpec(
      kind: CustomRepeatKind.weeklyDays,
      weekdays: cleaned.isEmpty ? const [1] : cleaned,
    );
  }

  factory CustomRepeatSpec.lunarYearly(int month, int day) => CustomRepeatSpec(
        kind: CustomRepeatKind.lunarYearly,
        lunarMonth: month.clamp(1, 12),
        lunarDay: day.clamp(1, 30),
      );

  String encode() {
    switch (kind) {
      case CustomRepeatKind.everyDays:
        return 'every_days:${intervalDays < 1 ? 1 : intervalDays}';
      case CustomRepeatKind.weeklyDays:
        final cleaned = weekdays.where((d) => d >= 1 && d <= 7).toSet().toList()
          ..sort();
        return 'weekly_days:${(cleaned.isEmpty ? const [1] : cleaned).join(',')}';
      case CustomRepeatKind.lunarYearly:
        return 'lunar_yearly:${lunarMonth.clamp(1, 12)}-${lunarDay.clamp(1, 30)}';
    }
  }

  static CustomRepeatSpec? parse(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('every_days:')) {
      final n = int.tryParse(trimmed.substring('every_days:'.length));
      if (n == null || n < 1) return null;
      return CustomRepeatSpec.everyDays(n);
    }
    if (trimmed.startsWith('weekly_days:')) {
      final parts = trimmed.substring('weekly_days:'.length).split(',');
      final days = <int>[];
      for (final p in parts) {
        final d = int.tryParse(p.trim());
        if (d != null && d >= 1 && d <= 7) days.add(d);
      }
      if (days.isEmpty) return null;
      return CustomRepeatSpec.weeklyDays(days);
    }
    if (trimmed.startsWith('lunar_yearly:')) {
      final parts = trimmed.substring('lunar_yearly:'.length).split('-');
      if (parts.length != 2) return null;
      final m = int.tryParse(parts[0].trim());
      final d = int.tryParse(parts[1].trim());
      if (m == null || d == null || m < 1 || m > 12 || d < 1 || d > 30) {
        return null;
      }
      return CustomRepeatSpec.lunarYearly(m, d);
    }
    return null;
  }

  static const _zhWeekdays = ['一', '二', '三', '四', '五', '六', '日'];
  static const _enWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  static const _zhMonths = [
    '正月',
    '二月',
    '三月',
    '四月',
    '五月',
    '六月',
    '七月',
    '八月',
    '九月',
    '十月',
    '冬月',
    '腊月',
  ];

  static const _zhDays = [
    '初一', '初二', '初三', '初四', '初五', '初六', '初七', '初八', '初九', '初十',
    '十一', '十二', '十三', '十四', '十五', '十六', '十七', '十八', '十九', '二十',
    '廿一', '廿二', '廿三', '廿四', '廿五', '廿六', '廿七', '廿八', '廿九', '三十',
  ];

  String get label {
    switch (kind) {
      case CustomRepeatKind.everyDays:
        final n = intervalDays < 1 ? 1 : intervalDays;
        return tr('每 $n 天', 'Every $n days');
      case CustomRepeatKind.weeklyDays:
        final sorted = weekdays.where((d) => d >= 1 && d <= 7).toSet().toList()
          ..sort();
        if (sorted.isEmpty) return tr('每周', 'Weekly');
        final zh = sorted.map((d) => _zhWeekdays[d - 1]).join('、');
        final en = sorted.map((d) => _enWeekdays[d - 1]).join(', ');
        return tr('每周$zh', 'Every $en');
      case CustomRepeatKind.lunarYearly:
        final m = lunarMonth.clamp(1, 12);
        final d = lunarDay.clamp(1, 30);
        return tr(
          '每年农历${_zhMonths[m - 1]}${_zhDays[d - 1]}',
          'Lunar $m/$d yearly',
        );
    }
  }

  DateTime? nextOccurrence(DateTime base) {
    final make = base.isUtc ? DateTime.utc : DateTime.new;
    DateTime withTime(int y, int m, int d) => make(
          y,
          m,
          d,
          base.hour,
          base.minute,
          base.second,
          base.millisecond,
          base.microsecond,
        );

    switch (kind) {
      case CustomRepeatKind.everyDays:
        final step = intervalDays < 1 ? 1 : intervalDays;
        return withTime(base.year, base.month, base.day + step);
      case CustomRepeatKind.weeklyDays:
        final sorted = weekdays.where((d) => d >= 1 && d <= 7).toSet();
        if (sorted.isEmpty) return withTime(base.year, base.month, base.day + 7);
        for (var delta = 1; delta <= 7; delta++) {
          final candidate = withTime(base.year, base.month, base.day + delta);
          if (sorted.contains(candidate.weekday)) {
            return candidate;
          }
        }
        return withTime(base.year, base.month, base.day + 7);
      case CustomRepeatKind.lunarYearly:
        final localBase = base.toLocal();
        final baseDay = DateTime(localBase.year, localBase.month, localBase.day);
        for (var y = localBase.year; y <= localBase.year + 3; y++) {
          final solar = CountdownItem.lunarToSolar(
            y,
            lunarMonth.clamp(1, 12),
            lunarDay.clamp(1, 30),
          );
          if (solar == null) continue;
          if (solar.isAfter(baseDay)) {
            return make(
              solar.year,
              solar.month,
              solar.day,
              base.hour,
              base.minute,
              base.second,
              base.millisecond,
              base.microsecond,
            );
          }
        }
        return withTime(base.year + 1, base.month, base.day);
    }
  }
}
