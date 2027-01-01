import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/calls/call_log_store.dart';

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "Today", "Yesterday" or "Mon 21 Dec" (with the year when not this one).
String dayName(DateTime day, DateTime now) {
  final name = _nameWithoutYear(day, now);
  final old = day.year != now.year && _daysAgo(day, now) > 1;
  return old ? '$name ${day.year}' : name;
}

/// Like [dayName], short enough to stand beside a name: last December stays
/// "Mon 21 Dec" in January, and only a day long ago is "Mar 2025".
String shortDayName(DateTime day, DateTime now) => _daysAgo(day, now) > 300
    ? '${_months[day.month - 1]} ${day.year}'
    : _nameWithoutYear(day, now);

String _nameWithoutYear(DateTime day, DateTime now) =>
    switch (_daysAgo(day, now)) {
      0 => 'Today',
      1 => 'Yesterday',
      _ => '${_days[day.weekday - 1]} ${day.day} ${_months[day.month - 1]}',
    };

int _daysAgo(DateTime day, DateTime now) {
  final difference = DateUtils.dateOnly(now)
      .difference(DateUtils.dateOnly(day))
      .inHours;
  // Rounded: a day around a clock change has 23 or 25 hours.
  return (difference / 24).round();
}

String timeOf(BuildContext context, DateTime time) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(time),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

/// "1:05" or "1:02:03".
String clock(Duration length) {
  String two(int n) => '$n'.padLeft(2, '0');
  final minutes = length.inMinutes % 60;
  final seconds = two(length.inSeconds % 60);
  return length.inHours > 0
      ? '${length.inHours}:${two(minutes)}:$seconds'
      : '$minutes:$seconds';
}

const Map<CallKind, String> callKindNames = {
  CallKind.incoming: 'Incoming',
  CallKind.outgoing: 'Outgoing',
  CallKind.missed: 'Missed',
  CallKind.rejected: 'Declined',
  CallKind.blocked: 'Blocked',
};

const Map<CallKind, IconData> callKindIcons = {
  CallKind.incoming: Icons.call_received,
  CallKind.outgoing: Icons.call_made,
  CallKind.missed: Icons.call_missed,
  CallKind.rejected: Icons.call_end,
  CallKind.blocked: Icons.block,
};
