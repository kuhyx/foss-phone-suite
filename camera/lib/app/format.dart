/// "1:05" or "1:02:05".
String clock(Duration time) {
  String two(int value) => value.toString().padLeft(2, '0');
  final seconds = two(time.inSeconds % 60);
  return time.inHours > 0
      ? '${time.inHours}:${two(time.inMinutes % 60)}:$seconds'
      : '${time.inMinutes}:$seconds';
}

String day(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}';
}

String megabytes(int bytes) => '${(bytes / 1000000).toStringAsFixed(1)} MB';
