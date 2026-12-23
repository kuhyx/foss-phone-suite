import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_clock/main.dart' as app;
import 'package:kuhy_clock/src/clock_channel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';

/// A Wednesday; every test starts here and only moves on with tester.pump.
final DateTime start = DateTime(2026, 12, 23, 9, 30);

int ms(DateTime time) => time.millisecondsSinceEpoch;

Map<String, Object?> alarm({
  int id = 1,
  int hour = 7,
  int minute = 5,
  int days = 0,
  bool enabled = true,
  String label = '',
  String? sound,
  String soundName = '',
  DateTime? snoozedUntil,
  DateTime? skipUntil,
  DateTime? nextAt,
}) => {
  'id': id,
  'hour': hour,
  'minute': minute,
  'days': days,
  'enabled': enabled,
  'label': label,
  'sound': ?sound,
  'soundName': soundName,
  'vibrate': true,
  'snoozeMinutes': 10,
  'snoozedUntil': snoozedUntil == null ? 0 : ms(snoozedUntil),
  'skipUntil': skipUntil == null ? 0 : ms(skipUntil),
  'nextAt': nextAt == null ? 0 : ms(nextAt),
};

Map<String, Object?> timer({
  int id = 1,
  int minutes = 5,
  String label = '',
  Duration? left,
  DateTime? endsAt,
}) => {
  'id': id,
  'lengthMs': minutes * 60000,
  'label': label,
  'leftMs': (left ?? Duration(minutes: minutes)).inMilliseconds,
  'endsAt': endsAt == null ? 0 : ms(endsAt),
};

Map<String, Object?> ring({int id = 1, String label = '', int snooze = 10, DateTime? at}) => {
  'id': id,
  'label': label,
  'at': ms(at ?? start),
  'snoozeMinutes': snooze,
  'vibrate': true,
};

/// Stands in for the Android side: notes every call and answers from its fields.
class FakePhone {
  new() {
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
      ..setMockMethodCallHandler(ClockChannel.methods, (call) async {
        if (call.method == 'saveAlarm') {
          saved = jsonDecode((call.arguments as Map)['alarm'] as String) as Map<String, Object?>;
        }
        calls.add([call.method, ?call.arguments].join(' '));
        return switch (call.method) {
          'canCoverLockScreen' => coversLockScreen,
          'saveAlarm' => ms(nextAt),
          'pickSound' => picked,
          _ => null,
        };
      })
      ..setMockMethodCallHandler(MethodChannel(ClockChannel.events.name), (_) async => null)
      ..setMockMethodCallHandler(SuiteSystem.channel, (call) async {
        if (call.method == 'has') return notifies;
        calls.add(call.method);
        return call.method == 'request' ? notifies = true : null;
      });
  }

  /// Such as `deleteAlarm {id: 1}` or `stop`.
  final List<String> calls = [];
  Map<String, Object?>? saved;
  bool notifies = true;
  bool coversLockScreen = true;
  DateTime nextAt = start.add(const Duration(hours: 7, minutes: 5));
  Map<String, String?>? picked;
}

/// [testWidgets] at [start] o'clock.
void testClock(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) {
  final fake = clock;
  final began = fake.now();
  return withClock(Clock(() => start.add(fake.now().difference(began))), () => body(tester));
});

extension Acts on WidgetTester {
  /// How far the text of a button stands out from it, from 1 (not at all) to 21.
  double contrast(String label) {
    final text = renderObject<RenderParagraph>(find.text(label)).text.style!.color!.computeLuminance();
    final material = find.ancestor(of: find.text(label), matching: find.byType(Material)).first;
    final back = widget<Material>(material).color!.computeLuminance();
    return (max(text, back) + 0.05) / (min(text, back) + 0.05);
  }

  /// Time never stops in a clock, so it never settles: this is long enough for any animation.
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> click(Finder finder) async {
    await tap(finder);
    await settle();
  }

  Future<void> _turn(List<AppLifecycleState> states) async {
    states.forEach(binding.handleAppLifecycleStateChanged);
    await settle();
  }

  /// Sends the app to the background.
  Future<void> sleep() => _turn(const [AppLifecycleState.inactive, AppLifecycleState.hidden]);

  Future<void> wake() => _turn(const [AppLifecycleState.inactive, AppLifecycleState.resumed]);

  Future<void> sleepAndWake() async {
    await sleep();
    await wake();
  }

  /// MockStreamHandler delivers in setUp's zone, where a widget test's fake clock never looks.
  Future<void> send({
    List<Map<String, Object?>> alarms = const [],
    List<Map<String, Object?>> timers = const [],
    List<Map<String, Object?>> ringing = const [],
  }) async {
    final json = jsonEncode({'alarms': alarms, 'timers': timers, 'ringing': ringing});
    await binding.defaultBinaryMessenger.handlePlatformMessage(
      ClockChannel.events.name,
      ClockChannel.events.codec.encodeSuccessEnvelope(json),
      null,
    );
    await settle();
  }

  Future<void> open({List<String> args = const [], Map<String, Object> kept = const {}}) async {
    view.physicalSize = const Size(500, 1000);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
    SharedPreferences.setMockInitialValues(kept);
    await app.main(args);
    await settle();
  }
}
