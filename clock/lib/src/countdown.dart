/// One timer: running while [endsAt] is set, otherwise [left] waits; nothing left once it has rung.
class Countdown {
  const new({required this.id, required this.length, required this.label, required this.left, this.endsAt});

  factory of(Map<String, Object?> raw) {
    final endsAt = raw['endsAt']! as int;
    return Countdown(
      id: raw['id']! as int,
      length: Duration(milliseconds: raw['lengthMs']! as int),
      label: raw['label']! as String,
      left: Duration(milliseconds: raw['leftMs']! as int),
      endsAt: endsAt == 0 ? null : DateTime.fromMillisecondsSinceEpoch(endsAt),
    );
  }

  final int id;
  final Duration length;
  final String label;
  final Duration left;
  final DateTime? endsAt;

  bool get running => endsAt != null;
  bool get done => !running && left == Duration.zero;
  bool get fresh => !running && left == length;

  Duration leftAt(DateTime now) {
    final until = endsAt?.difference(now) ?? left;
    return until.isNegative ? Duration.zero : until;
  }
}

/// [d] rounded up to whole seconds, so a timer reads 00:00 only once it is over.
Duration wholeSeconds(Duration d) => Duration(seconds: (d.inMilliseconds / 1000).ceil());

/// `5 min`, `1 h 30 min`, `45 s`: the length a timer was set to.
String lengthText(Duration d) => [
  if (d.inHours > 0) '${d.inHours} h',
  if (d.inMinutes % 60 > 0) '${d.inMinutes % 60} min',
  if (d.inSeconds % 60 > 0) '${d.inSeconds % 60} s',
].join(' ');
