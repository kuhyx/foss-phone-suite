enum CallStatus {
  ringing,
  selectSim,
  connecting,
  dialing,
  active,
  holding,
  ending,
}

enum AudioRoute { earpiece, wired, speaker, bluetooth }

/// One call the phone is in.
class Call {
  const new({
    required this.id,
    required this.status,
    this.number = '',
    this.name = '',
    this.warning,
    this.connectedAt,
    this.parentId,
    this.conference = false,
    this.canHold = true,
    this.canMerge = false,
    this.postDial = '',
  });

  factory fromMap(Map<Object?, Object?> map) {
    final connected = map['connectedAt'] as int? ?? 0;
    return Call(
      id: map['id']! as String,
      status: CallStatus.values.asNameMap()[map['status']] ?? CallStatus.ending,
      number: map['number'] as String? ?? '',
      name: map['name'] as String? ?? '',
      warning: map['warning'] as String?,
      connectedAt: connected > 0
          ? DateTime.fromMillisecondsSinceEpoch(connected)
          : null,
      parentId: map['parentId'] as String?,
      conference: map['conference'] == true,
      canHold: map['canHold'] == true,
      canMerge: map['canMerge'] == true,
      postDial: map['postDial'] as String? ?? '',
    );
  }

  final String id;
  final CallStatus status;
  final String number;

  /// The name the network sent, if any.
  final String name;

  /// What speaks against the caller, once known.
  final String? warning;
  final DateTime? connectedAt;

  /// The conference this call is part of.
  final String? parentId;
  final bool conference;
  final bool canHold;
  final bool canMerge;

  /// Digits after a `;` in the dialled number, held back until the user agrees.
  final String postDial;
}

/// All calls and where their sound goes.
class CallsState {
  const new({
    this.calls = const [],
    this.muted = false,
    this.route = AudioRoute.earpiece,
    this.routes = const {AudioRoute.earpiece, AudioRoute.speaker},
  });

  factory fromMap(Map<Object?, Object?> map) {
    final names = AudioRoute.values.asNameMap();
    return CallsState(
      calls: [
        for (final call in map['calls'] as List<Object?>? ?? const [])
          Call.fromMap(call! as Map<Object?, Object?>),
      ],
      muted: map['muted'] == true,
      route: names[map['route']] ?? AudioRoute.earpiece,
      routes: {
        for (final route in map['routes'] as List<Object?>? ?? const [])
          ?names[route],
      },
    );
  }

  final List<Call> calls;
  final bool muted;
  final AudioRoute route;
  final Set<AudioRoute> routes;

  /// Calls shown on their own; conference members are inside their parent.
  List<Call> get visible => [
    for (final call in calls)
      if (call.parentId == null) call,
  ];

  /// The call the screen is about: a ringing one first, a held one last.
  Call? get primary {
    int rank(Call call) => switch (call.status) {
      CallStatus.ringing => 0,
      CallStatus.selectSim => 1,
      CallStatus.connecting || CallStatus.dialing => 2,
      CallStatus.active => 3,
      CallStatus.holding => 4,
      CallStatus.ending => 5,
    };
    final sorted = visible..sort((a, b) => rank(a).compareTo(rank(b)));
    return sorted.firstOrNull;
  }

  /// The other call next to [primary].
  Call? get secondary {
    final first = primary;
    return visible.where((call) => call != first).firstOrNull;
  }

  /// Whether the phone should blank the screen when it is at the ear.
  bool get atEar =>
      route == AudioRoute.earpiece &&
      calls.any(
        (call) =>
            call.status == CallStatus.active ||
            call.status == CallStatus.dialing ||
            call.status == CallStatus.connecting,
      );
}
