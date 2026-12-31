import 'package:flutter/material.dart';

class TaskDatePicker extends StatefulWidget {
  const TaskDatePicker({
    super.key,
    required this.selectedDate,
    required this.rangeStart,
    required this.rangeEnd,
    required this.today,
    required this.onSelectDate,
    required this.onSelectDateRange,
    this.keyPrefix = 'task',
  });

  final DateTime selectedDate;
  final DateTime? rangeStart;
  final DateTime? rangeEnd;
  final DateTime today;
  final ValueChanged<DateTime> onSelectDate;
  final ValueChanged<DateTimeRange> onSelectDateRange;
  final String keyPrefix;

  @override
  State<TaskDatePicker> createState() => _TaskDatePickerState();
}

class _TaskDatePickerState extends State<TaskDatePicker> {
  static final _firstDate = DateTime(1, 1, 1);
  static final _lastDate = DateTime(9999, 12, 31);
  static final _dayCount =
      DateTime.utc(9999, 12, 31).difference(DateTime.utc(1, 1, 1)).inDays + 1;
  static const _itemExtent = 66.0;

  bool _isAnimatingToDate = false;
  late final ScrollController _dateStripController = ScrollController(
    initialScrollOffset: _dateOffsetFor(
      widget.rangeStart ?? widget.selectedDate,
    ),
  );

  @override
  void dispose() {
    _dateStripController.dispose();
    super.dispose();
  }

  Future<void> _pickDateRange() async {
    final selectedRange = await showDateRangePicker(
      context: context,
      initialDateRange: widget.rangeStart == null
          ? null
          : DateTimeRange(start: widget.rangeStart!, end: widget.rangeEnd!),
      firstDate: _firstDate,
      lastDate: _lastDate,
    );
    if (selectedRange == null || !mounted) return;
    final start = DateUtils.dateOnly(selectedRange.start);
    final end = DateUtils.dateOnly(selectedRange.end);
    if (DateUtils.isSameDay(start, end)) {
      widget.onSelectDate(start);
    } else {
      widget.onSelectDateRange(DateTimeRange(start: start, end: end));
    }
    _centerDateStripOn(start);
  }

  void _selectSingleDate(DateTime date) {
    final selectedDate = DateUtils.dateOnly(date);
    widget.onSelectDate(selectedDate);
    _centerDateStripOn(selectedDate);
  }

  void _centerDateStripOn(DateTime date) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_dateStripController.hasClients) return;
      final targetOffset = _dateOffsetFor(date);
      if ((_dateStripController.offset - targetOffset).abs() < 0.5) return;
      _isAnimatingToDate = true;
      try {
        await _dateStripController.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeInOut,
        );
      } finally {
        _isAnimatingToDate = false;
      }
    });
  }

  bool _onDateStripScrollEnd(ScrollEndNotification notification) {
    if (widget.rangeStart != null ||
        _isAnimatingToDate ||
        !_dateStripController.hasClients) {
      return false;
    }
    final centeredIndex = (_dateStripController.offset / _itemExtent)
        .round()
        .clamp(0, _dayCount - 1)
        .toInt();
    final centeredDate = _dateAtStripIndex(centeredIndex);
    if (!DateUtils.isSameDay(centeredDate, widget.selectedDate)) {
      widget.onSelectDate(centeredDate);
    }
    _centerDateStripOn(centeredDate);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return _TaskDatePickerCard(
      keyPrefix: widget.keyPrefix,
      selectedDate: widget.selectedDate,
      rangeStart: widget.rangeStart,
      rangeEnd: widget.rangeEnd,
      today: widget.today,
      controller: _dateStripController,
      itemExtent: _itemExtent,
      dayCount: _dayCount,
      dateAtStripIndex: _dateAtStripIndex,
      onPickDateRange: _pickDateRange,
      onSelectDate: _selectSingleDate,
      onScrollEnd: _onDateStripScrollEnd,
    );
  }

  DateTime _dateAtStripIndex(int index) {
    final utcDate = DateTime.utc(1, 1, 1).add(Duration(days: index));
    return DateTime(utcDate.year, utcDate.month, utcDate.day);
  }

  double _dateOffsetFor(DateTime date) {
    final dateIndex = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(DateTime.utc(1, 1, 1)).inDays;
    return dateIndex * _itemExtent;
  }
}

class _TaskDatePickerCard extends StatelessWidget {
  const _TaskDatePickerCard({
    required this.keyPrefix,
    required this.selectedDate,
    required this.rangeStart,
    required this.rangeEnd,
    required this.today,
    required this.controller,
    required this.itemExtent,
    required this.dayCount,
    required this.dateAtStripIndex,
    required this.onPickDateRange,
    required this.onSelectDate,
    required this.onScrollEnd,
  });

  final String keyPrefix;
  final DateTime selectedDate;
  final DateTime? rangeStart;
  final DateTime? rangeEnd;
  final DateTime today;
  final ScrollController controller;
  final double itemExtent;
  final int dayCount;
  final DateTime Function(int index) dateAtStripIndex;
  final VoidCallback onPickDateRange;
  final ValueChanged<DateTime> onSelectDate;
  final NotificationListenerCallback<ScrollEndNotification> onScrollEnd;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5ECEC)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: Key('select-$keyPrefix-date'),
                    onPressed: onPickDateRange,
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text(
                      rangeStart == null
                          ? 'Select Date · ${_formatLongCalendarDate(selectedDate)}'
                          : _formatCalendarDateRange(rangeStart!, rangeEnd!),
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF173B4A),
                      alignment: Alignment.centerLeft,
                      side: const BorderSide(color: Color(0xFFE5ECEC)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  key: Key('select-$keyPrefix-today'),
                  onPressed: () => onSelectDate(today),
                  child: const Text('Today'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final sidePadding = (constraints.maxWidth - itemExtent) / 2;
                return NotificationListener<ScrollEndNotification>(
                  onNotification: onScrollEnd,
                  child: SizedBox(
                    height: itemExtent,
                    child: ListView.builder(
                      key: PageStorageKey<String>('$keyPrefix-date-strip'),
                      controller: controller,
                      scrollDirection: Axis.horizontal,
                      itemExtent: itemExtent,
                      padding: EdgeInsets.symmetric(horizontal: sidePadding),
                      itemCount: dayCount,
                      itemBuilder: (context, index) {
                        final date = dateAtStripIndex(index);
                        return Center(
                          child: _TaskDateChip(
                            keyPrefix: keyPrefix,
                            date: date,
                            isToday: DateUtils.isSameDay(date, today),
                            isSelected:
                                rangeStart == null &&
                                DateUtils.isSameDay(date, selectedDate),
                            isRangeStart:
                                rangeStart != null &&
                                DateUtils.isSameDay(date, rangeStart),
                            isRangeEnd:
                                rangeEnd != null &&
                                DateUtils.isSameDay(date, rangeEnd),
                            isInRange:
                                rangeStart != null &&
                                date.isAfter(rangeStart!) &&
                                date.isBefore(rangeEnd!),
                            onTap: () => onSelectDate(date),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskDateChip extends StatelessWidget {
  const _TaskDateChip({
    required this.keyPrefix,
    required this.date,
    required this.isToday,
    required this.isSelected,
    required this.isRangeStart,
    required this.isRangeEnd,
    required this.isInRange,
    required this.onTap,
  });

  final String keyPrefix;
  final DateTime date;
  final bool isToday;
  final bool isSelected;
  final bool isRangeStart;
  final bool isRangeEnd;
  final bool isInRange;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isHighlighted = isSelected || isRangeStart || isRangeEnd;
    final color = isHighlighted ? Colors.white : const Color(0xFF465B65);
    final backgroundColor = isHighlighted
        ? const Color(0xFF087D68)
        : isInRange
        ? const Color(0xFFDDF2E5)
        : Colors.transparent;
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: Key('$keyPrefix-date-${date.year}-${date.month}-${date.day}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 58,
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            border: Border.all(
              color: isHighlighted || isInRange
                  ? Colors.transparent
                  : const Color(0xFFE5ECEC),
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                isToday ? 'Today' : _weekdayAbbreviation(date.weekday),
                maxLines: 1,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${date.day}',
                style: TextStyle(
                  color: color,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _weekdayAbbreviation(int weekday) =>
    const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][weekday - 1];

String _formatLongCalendarDate(DateTime date) =>
    '${_weekdayAbbreviation(date.weekday)}, ${date.day} '
    '${_monthAbbreviation(date.month)} ${date.year}';

String _formatCalendarDateRange(DateTime start, DateTime end) {
  final startDate = DateUtils.dateOnly(start);
  final endDate = DateUtils.dateOnly(end);
  final startLabel =
      '${startDate.day} ${_monthAbbreviation(startDate.month)}'
      '${startDate.year == endDate.year ? '' : ' ${startDate.year}'}';
  return '$startLabel – ${endDate.day} ${_monthAbbreviation(endDate.month)} '
      '${endDate.year}';
}

String _monthAbbreviation(int month) => const [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
][month - 1];
