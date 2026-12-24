import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_diagnostics/main.dart' as app;
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/sound.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';

/// Readings around [value] that tremble as a live sensor's do.
List<List<double>> live(double value, [double noise = 0.01]) => [
  for (var i = 0; i < 20; i++) [0, 0, value + (i.isEven ? noise : -noise)],
];

/// A healthy phone behind the channels; a test breaks what it needs broken.
class FakePhone {
  final Directory cache = Directory.systemTemp.createTempSync('diagnostics_test');
  final List<MethodCall> calls = [];
  final List<MethodCall> system = [];
  final Set<String> granted = {SuitePermission.camera, SuitePermission.microphone};

  /// Methods that throw.
  final Map<String, PlatformException> broken = {};

  final Map<String, Object?> battery = {
    'level': 50,
    'health': 'good',
    'temperature': 30.0,
    'plugged': false,
    'charge': 2100.0,
    'capacity': 4400.0,
    'cycles': 120,
  };
  final Map<String, String> radios = {
    for (final name in ['wifi', 'bluetooth', 'nfc', 'gps', 'mobile']) name: 'on',
  };
  final Map<String, List<List<double>>?> sensors = {
    'accelerometer': live(9.8),
    'gyroscope': live(0.02),
    'compass': live(45),
    'barometer': live(1013),
    'light': [
      [300],
    ],
    'proximity': [
      [5],
    ],
  };

  /// What the microphones pick up.
  Int16List recording = tones([(1000, 0), (0, 1500)], const Duration(milliseconds: 1200));
  double volume = 0.2;
  bool knowsFinger = true;
  bool vibrationOn = true;
  late String? records = '${cache.path}/records';
  bool _shaking = false;

  Iterable<MethodCall> named(String method) => calls.where((call) => call.method == method);

  Future<Object?> answer(MethodCall call) async {
    calls.add(call);
    if (broken[call.method] case final error?) throw error;
    final arguments = (call.arguments as Map<Object?, Object?>?) ?? {};
    if (arguments['ms'] case final int ms when call.method != 'vibrate') {
      await Future<void>.delayed(Duration(milliseconds: ms));
    }
    switch (call.method) {
      case 'info':
        return {
          'name': 'Google Pixel 6a',
          'android': '17',
          'patch': '2026-12-05',
          'cache': cache.path,
          'records': records,
          'app': '0.0.8',
        };
      case 'battery':
        return battery;
      case 'radio':
        return radios[arguments['name']];
      case 'samples':
        if (_shaking) {
          _shaking = false;
          return live(9.8, 2);
        }
        return sensors[arguments['sensor']];
      case 'vibrationOn':
        return vibrationOn;
      case 'vibrate':
        _shaking = true;
      case 'play':
        await Future<void>.delayed(const Duration(seconds: 1));
      case 'record':
        return Uint8List.sublistView(recording);
      case 'volume':
        return volume;
      case 'setVolume':
        volume = arguments['volume']! as double;
      case 'fingerprint':
        return knowsFinger;
      case 'openCamera':
        return {'texture': 1, 'width': 640, 'height': 480, 'turns': 1, 'mirror': arguments['front']};
      case 'takePhoto':
        await Future<void>.delayed(const Duration(seconds: 2));
        final photo = File('${cache.path}/photo${named('takePhoto').length}.jpg')..writeAsStringSync('photo');
        return photo.path;
    }
    return null;
  }
}

const absent = 'This phone has none';

/// The one behind the channels in this test.
late FakePhone phone;

void useFakePhone() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    phone = FakePhone();
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
      ..setMockMethodCallHandler(Device.methods, (call) => phone.answer(call))
      ..setMockMethodCallHandler(MethodChannel(Device.screen.name), (_) async => null)
      ..setMockMethodCallHandler(SuiteSystem.channel, (call) async {
        phone.system.add(call);
        if (call.method != 'request') return null;
        return phone.granted.containsAll(((call.arguments as Map)['permissions'] as List).cast<String>());
      });
  });
  tearDown(() => phone.cache.deleteSync(recursive: true));
}

Future<void> open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await app.main();
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Finder row(Check check) => find.byKey(ValueKey(check));

/// Starts one check from its row in the list.
Future<void> start(WidgetTester tester, Check check) async {
  await open(tester);
  await tester.tap(row(check));
  await tester.pumpAndSettle();
}

/// Starts a check that has a result already, from the sheet that shows it.
Future<void> again(WidgetTester tester, Check check) async {
  await tester.tap(row(check));
  await tester.pumpAndSettle();
  await tap(tester, 'Test again');
}

/// What the row of [check] shows and, once it was tested, what its sheet says.
/// The sheet is open already when the check ran alone.
Future<void> expectResult(WidgetTester tester, Check check, Outcome outcome, String note) async {
  final sheet = find.byType(BottomSheet);
  final icon = tester.widget<Icon>(find.descendant(of: row(check), matching: find.byType(Icon)).last);
  expect(icon.semanticLabel, outcome.label);
  if (note.isEmpty && outcome == Outcome.untested) {
    expect(sheet, findsNothing);
    return;
  }
  if (sheet.evaluate().isEmpty) {
    await tester.tap(row(check));
    await tester.pumpAndSettle();
  }
  final texts = tester.widgetList<Text>(find.descendant(of: sheet, matching: find.byType(Text)));
  expect(texts.map((text) => text.data), [
    check.title,
    outcome.label,
    if (note.isNotEmpty) note,
    'Test again',
  ]);
  await tester.tapAt(const Offset(10, 10));
  await tester.pumpAndSettle();
  expect(sheet, findsNothing);
}
