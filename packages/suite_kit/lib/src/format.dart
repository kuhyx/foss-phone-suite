String _two(int n) => n.toString().padLeft(2, '0');

/// `1:02:03`, or `02:03` under an hour.
String formatDuration(Duration d) {
  final clamped = d.isNegative ? Duration.zero : d;
  final tail = '${_two(clamped.inMinutes % 60)}:${_two(clamped.inSeconds % 60)}';
  return clamped.inHours > 0 ? '${clamped.inHours}:$tail' : tail;
}

/// `512 B`, `1.5 KB`, `20 MB`: 1024-based, one decimal under ten.
String formatBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final text = unit == 0 || value >= 10 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
  return '$text ${units[unit]}';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// 24-hour `09:05`.
String formatTime(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// `Today`, `Yesterday`, `3 May`, or `3 May 2024` for another year.
String formatDay(DateTime t, {required DateTime now}) {
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  final day = '${t.day} ${_months[t.month - 1]}';
  return t.year == now.year ? day : '$day ${t.year}';
}

/// [formatDay] and [formatTime] together.
String formatDayTime(DateTime t, {required DateTime now}) => '${formatDay(t, now: now)}, ${formatTime(t)}';
