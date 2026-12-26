import 'package:flutter/material.dart';

import '../language.dart';

Future<DateTime?> showCountdownDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  DateTime? firstDate,
  DateTime? lastDate,
}) {
  final minDate = firstDate ?? DateTime(1900, 1, 1);
  final maxDate = lastDate ?? DateTime(2100, 12, 31);
  return showDialog<DateTime>(
    context: context,
    builder: (_) => _CountdownDatePickerDialog(
      initialDate: initialDate,
      firstDate: minDate,
      lastDate: maxDate,
    ),
  );
}

enum _PickerView { day, month, year }

class _CountdownDatePickerDialog extends StatefulWidget {
  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;

  const _CountdownDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
  });

  @override
  State<_CountdownDatePickerDialog> createState() =>
      _CountdownDatePickerDialogState();
}

class _CountdownDatePickerDialogState
    extends State<_CountdownDatePickerDialog> {
  late DateTime _selected;
  _PickerView _view = _PickerView.day;
  ScrollController? _yearScrollCtrl;

  static const double _yearRowExtent = 48.0;

  @override
  void initState() {
    super.initState();
    _selected = _clampDate(
      DateTime(
        widget.initialDate.year,
        widget.initialDate.month,
        widget.initialDate.day,
      ),
    );
  }

  @override
  void dispose() {
    _yearScrollCtrl?.dispose();
    super.dispose();
  }

  int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  DateTime _clampDate(DateTime d) {
    final normalized = DateTime(d.year, d.month, d.day);
    final minD = DateTime(
      widget.firstDate.year,
      widget.firstDate.month,
      widget.firstDate.day,
    );
    final maxD = DateTime(
      widget.lastDate.year,
      widget.lastDate.month,
      widget.lastDate.day,
    );
    if (normalized.isBefore(minD)) return minD;
    if (normalized.isAfter(maxD)) return maxD;
    return normalized;
  }

  void _setView(_PickerView next) {
    if (next == _PickerView.year) {
      final rowIndex = ((_selected.year - widget.firstDate.year) ~/ 3) - 2;
      final offset = rowIndex < 0 ? 0.0 : rowIndex * _yearRowExtent;
      _yearScrollCtrl?.dispose();
      _yearScrollCtrl = ScrollController(initialScrollOffset: offset);
    }
    setState(() => _view = next);
  }

  void _setYear(int year) {
    final d = _selected.day.clamp(1, _daysInMonth(year, _selected.month));
    setState(() {
      _selected = _clampDate(DateTime(year, _selected.month, d));
      _view = _PickerView.month;
    });
  }

  void _setMonth(int month) {
    final d = _selected.day.clamp(1, _daysInMonth(_selected.year, month));
    setState(() {
      _selected = _clampDate(DateTime(_selected.year, month, d));
      _view = _PickerView.day;
    });
  }

  void _stepMonth(int delta) {
    final total = _selected.year * 12 + (_selected.month - 1) + delta;
    final y = total ~/ 12;
    final m = (total % 12) + 1;
    final d = _selected.day.clamp(1, _daysInMonth(y, m));
    setState(() {
      _selected = _clampDate(DateTime(y, m, d));
    });
  }

  String _weekdayLabel(int weekday) {
    const zh = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    const en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return tr(zh[weekday - 1], en[weekday - 1]);
  }

  Widget _buildClickableToken({
    required String text,
    required bool active,
    required VoidCallback onTap,
    required TextStyle style,
    required ColorScheme cs,
  }) {
    return Material(
      color: active
          ? cs.primary.withValues(alpha: 0.14)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: Text(
            text,
            style: style.copyWith(
              color: active ? cs.primary : style.color,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, {required bool wide}) {
    final cs = Theme.of(context).colorScheme;
    final yearStyle = TextStyle(
      fontSize: wide ? 24 : 22,
      height: 1.15,
      fontWeight: FontWeight.w600,
      color: cs.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final dateStyle = TextStyle(
      fontSize: wide ? 28 : 26,
      height: 1.15,
      fontWeight: FontWeight.w600,
      color: cs.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final weekdayStyle = TextStyle(
      fontSize: 20,
      height: 1.25,
      fontWeight: FontWeight.w500,
      color: cs.onSurfaceVariant,
    );

    final centeredDateBlock = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildClickableToken(
          text: tr('${_selected.year}年', '${_selected.year}'),
          active: _view == _PickerView.year,
          onTap: () => _setView(
            _view == _PickerView.year ? _PickerView.day : _PickerView.year,
          ),
          style: yearStyle,
          cs: cs,
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              _buildClickableToken(
                text: tr('${_selected.month}月', '${_selected.month}/'),
                active: _view == _PickerView.month,
                onTap: () => _setView(
                  _view == _PickerView.month
                      ? _PickerView.day
                      : _PickerView.month,
                ),
                style: dateStyle,
                cs: cs,
              ),
              _buildClickableToken(
                text: tr('${_selected.day}日', '${_selected.day}'),
                active: _view == _PickerView.day,
                onTap: () => _setView(_PickerView.day),
                style: dateStyle,
                cs: cs,
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _weekdayLabel(_selected.weekday),
          textAlign: TextAlign.center,
          style: weekdayStyle,
        ),
      ],
    );

    if (wide) {
      return Container(
        width: 184,
        padding: const EdgeInsets.fromLTRB(12, 20, 12, 20),
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(
              color: cs.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('选择日期', 'Select date'),
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
            Expanded(
              child: Center(child: centeredDateBlock),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: cs.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('选择日期', 'Select date'),
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          Center(child: centeredDateBlock),
        ],
      ),
    );
  }

  Widget _buildDayGrid(ColorScheme cs) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final firstOfMonth = DateTime(_selected.year, _selected.month, 1);
    final leadingBlanks = firstOfMonth.weekday % 7; // Sunday = 0
    final daysCount = _daysInMonth(_selected.year, _selected.month);
    final totalCells = leadingBlanks + daysCount;
    final rows = (totalCells / 7).ceil();
    final headers = [
      tr('日', 'S'),
      tr('一', 'M'),
      tr('二', 'T'),
      tr('三', 'W'),
      tr('四', 'T'),
      tr('五', 'F'),
      tr('六', 'S'),
    ];

    return Column(
      children: [
        Row(
          children: [
            for (final h in headers)
              Expanded(
                child: SizedBox(
                  height: 30,
                  child: Center(
                    child: Text(
                      h,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var r = 0; r < rows; r++)
          Expanded(
            child: Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final idx = r * 7 + c;
                        final dayNum = idx - leadingBlanks + 1;
                        if (dayNum < 1 || dayNum > daysCount) {
                          return const SizedBox.shrink();
                        }
                        final date =
                            DateTime(_selected.year, _selected.month, dayNum);
                        final isSelected = dayNum == _selected.day;
                        final isToday = date == today;
                        return Center(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => setState(() => _selected = date),
                            child: Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? cs.primary
                                    : Colors.transparent,
                                shape: BoxShape.circle,
                                border: !isSelected && isToday
                                    ? Border.all(color: cs.primary, width: 1.2)
                                    : null,
                              ),
                              child: Text(
                                '$dayNum',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: isSelected || isToday
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: isSelected
                                      ? cs.onPrimary
                                      : isToday
                                          ? cs.primary
                                          : cs.onSurface,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildMonthGrid(ColorScheme cs) {
    return GridView.builder(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 10,
        childAspectRatio: 2.1,
      ),
      itemCount: 12,
      itemBuilder: (context, index) {
        final month = index + 1;
        final isSelected = month == _selected.month;
        return Material(
          color: isSelected
              ? cs.primary
              : cs.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => _setMonth(month),
            child: Center(
              child: Text(
                tr('$month月', '$month'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? cs.onPrimary : cs.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildYearGrid(ColorScheme cs) {
    final firstYear = widget.firstDate.year;
    final count = widget.lastDate.year - firstYear + 1;
    return GridView.builder(
      controller: _yearScrollCtrl,
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisExtent: _yearRowExtent,
        crossAxisSpacing: 8,
      ),
      itemCount: count,
      itemBuilder: (context, index) {
        final year = firstYear + index;
        final isSelected = year == _selected.year;
        return Center(
          child: Material(
            color: isSelected ? cs.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => _setYear(year),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                child: Text(
                  '$year',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                    color: isSelected ? cs.onPrimary : cs.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final screenW = MediaQuery.sizeOf(context).width;
    final wide = screenW >= 540;

    final rightPane = Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 40,
            child: _view == _PickerView.day
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: tr('上个月', 'Previous month'),
                        icon: const Icon(Icons.chevron_left),
                        onPressed: () => _stepMonth(-1),
                      ),
                      IconButton(
                        tooltip: tr('下个月', 'Next month'),
                        icon: const Icon(Icons.chevron_right),
                        onPressed: () => _stepMonth(1),
                      ),
                    ],
                  )
                : Center(
                    child: Text(
                      _view == _PickerView.month
                          ? tr('选择月份', 'Select month')
                          : tr('选择年份', 'Select year'),
                      style: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
          ),
          SizedBox(
            height: 264,
            child: switch (_view) {
              _PickerView.day => _buildDayGrid(cs),
              _PickerView.month => _buildMonthGrid(cs),
              _PickerView.year => _buildYearGrid(cs),
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(tr('取消', 'Cancel')),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(_selected),
                child: Text(tr('确定', 'OK')),
              ),
            ],
          ),
        ],
      ),
    );

    return Dialog(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: wide ? 536 : 360,
        ),
        child: wide
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeader(context, wide: true),
                    Expanded(child: rightPane),
                  ],
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildHeader(context, wide: false),
                  rightPane,
                ],
              ),
      ),
    );
  }
}
