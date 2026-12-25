import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_recorder/main.dart' as app;
import 'package:kuhy_recorder/src/level_meter.dart';
import 'package:kuhy_recorder/src/player_panel.dart';
import 'package:kuhy_recorder/src/recorder_channel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';

void main() {
  late Directory folder;
  late List<MethodCall> calls;
  late List<MethodCall> system;
  late Set<String> granted;
  late Map<String, int> lengths;
  var broken = false;

  String at(String name) => p.join(folder.path, '$name.m4a');

  void add(String name, int seconds, DateTime modified) {
    File(at(name))
      ..writeAsStringSync('sound')
      ..setLastModifiedSync(modified);
    lengths[at(name)] = seconds * 1000;
  }

  Object? answer(MethodCall call) {
    calls.add(call);
    if (call.method == 'open' && broken) throw PlatformException(code: 'io');
    if (call.method != 'list') return null;
    return [
      for (final file in folder.listSync().whereType<File>())
        {
          'path': file.path,
          'durationMs': lengths[file.path] ?? 1000,
          'size': file.lengthSync(),
          'modifiedMs': file.lastModifiedSync().millisecondsSinceEpoch,
        },
    ];
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    folder = Directory.systemTemp.createTempSync('recorder_test');
    calls = [];
    system = [];
    granted = {SuitePermission.microphone};
    lengths = {};
    broken = false;
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
      ..setMockMethodCallHandler(RecorderChannel.methods, (call) async => answer(call))
      ..setMockMethodCallHandler(MethodChannel(RecorderChannel.recordEvents.name), (_) async => null)
      ..setMockMethodCallHandler(MethodChannel(RecorderChannel.playEvents.name), (_) async => null)
      ..setMockMethodCallHandler(SuiteSystem.channel, (call) async {
        system.add(call);
        if (call.method != 'has') return null;
        return granted.containsAll(((call.arguments as Map)['permissions'] as List).cast<String>());
      });
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await app.main();
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// MockStreamHandler delivers in setUp's zone, where a widget test's fake clock never looks.
  Future<void> send(WidgetTester tester, EventChannel channel, Map<String, Object?> event) => tester
      .binding
      .defaultBinaryMessenger
      .handlePlatformMessage(channel.name, channel.codec.encodeSuccessEnvelope(event), null);

  Future<void> recording(
    WidgetTester tester,
    String phase, {
    int elapsedMs = 0,
    double level = 0,
    String? saved,
    String? error,
  }) async {
    await send(tester, RecorderChannel.recordEvents, {
      'phase': phase,
      'elapsedMs': elapsedMs,
      'level': level,
      'saved': saved,
      'error': error,
    });
    await tester.pumpAndSettle();
  }

  Future<void> playing(
    WidgetTester tester,
    String? path, {
    bool on = true,
    int positionMs = 0,
    double speed = 1,
  }) async {
    await send(tester, RecorderChannel.playEvents, {
      'path': path,
      'playing': on,
      'positionMs': positionMs,
      'durationMs': 60000,
      'speed': speed,
    });
    await tester.pumpAndSettle();
  }

  Future<void> act(WidgetTester tester, String name, String action) async {
    await tap(tester, find.byTooltip('Actions for $name'));
    await tap(tester, find.text(action));
  }

  testWidgets('records, pauses, resumes and saves', (tester) async {
    await open(tester);
    expect(find.text('No recordings yet'), findsOneWidget);
    await tap(tester, find.byTooltip('Quality'));
    await tap(tester, find.text('High (1.4 MB a minute)'));
    await tap(tester, find.byTooltip('Record'));
    expect(calls.last.method, 'start');
    expect(calls.last.arguments, {'bitRate': 192000});

    for (var i = 0; i < 205; i++) {
      await send(tester, RecorderChannel.recordEvents, {
        'phase': 'recording',
        'elapsedMs': i * 100,
        'level': 0.5,
      });
    }
    await recording(tester, 'recording', elapsedMs: 61000, level: 0.2);
    for (final tip in ['Discard', 'Stop and save', 'Pause recording']) {
      expect(tester.getSize(find.byTooltip(tip)), const Size.square(48), reason: tip);
    }
    expect(find.text('01:01'), findsOneWidget);
    expect(tester.widget<LevelMeter>(find.byType(LevelMeter)).levels, hasLength(200));
    await tap(tester, find.byTooltip('Pause recording'));
    expect(calls.last.method, 'pause');
    await recording(tester, 'paused', elapsedMs: 61000);
    expect(find.text('Paused'), findsOneWidget);
    await tap(tester, find.byTooltip('Resume recording'));
    expect(calls.last.method, 'resume');
    await tap(tester, find.byTooltip('Stop and save'));
    expect(calls.last.method, 'stop');

    add('2026-12-23 10.00.00', 61, DateTime.now());
    await recording(tester, 'idle', saved: at('2026-12-23 10.00.00'));
    expect(find.text('Saved as 2026-12-23 10.00.00'), findsOneWidget);
    expect(find.textContaining('01:01 · Today'), findsOneWidget);
    expect(find.byTooltip('Record'), findsOneWidget);
  });

  testWidgets('discards only when sure and reports a dead microphone', (tester) async {
    add('old', 5, DateTime(2020));
    await open(tester);
    await recording(tester, 'recording');
    await tap(tester, find.text('old'));
    expect(find.text('Stop recording first'), findsOneWidget);
    await tap(tester, find.byTooltip('Discard'));
    await tap(tester, find.text('Cancel'));
    expect(calls.last.method, isNot('discard'));
    await tap(tester, find.byTooltip('Discard'));
    await tap(tester, find.widgetWithText(FilledButton, 'Discard'));
    expect(calls.last.method, 'discard');
    await recording(tester, 'idle', error: 'busy');
    expect(find.text('Not recorded: busy'), findsOneWidget);
  });

  testWidgets('asks for the microphone first', (tester) async {
    granted = {};
    await open(tester);
    await tap(tester, find.byTooltip('Record'));
    expect(calls.map((call) => call.method), isNot(contains('start')));
    await tap(tester, find.text('Settings'));
    expect(system.last.method, 'openAppSettings');
    granted = {SuitePermission.microphone};
    await tap(tester, find.byTooltip('Record'));
    expect(calls.last.method, 'start');
    expect(calls.last.arguments, {'bitRate': 96000});
  });

  testWidgets('plays, seeks, skips and changes speed', (tester) async {
    add('talk', 60, DateTime(2020));
    await open(tester);
    await tap(tester, find.text('talk'));
    expect(calls.last.arguments, {'path': at('talk')});
    await playing(tester, at('talk'), positionMs: 5000);
    expect(find.text('00:05'), findsOneWidget);
    for (final tip in ['Pause', 'Speed']) {
      expect(tester.getSize(find.byTooltip(tip)).height, 48, reason: tip);
    }
    await tap(tester, find.byTooltip('Pause'));
    expect(calls.last.method, 'pausePlayer');
    await tap(tester, find.byTooltip('Back 10 seconds'));
    expect(calls.last.arguments, {'positionMs': 0});
    await tap(tester, find.byTooltip('Forward 10 seconds'));
    expect(calls.last.arguments, {'positionMs': 15000});
    await playing(tester, at('talk'), on: false, positionMs: 55000);
    await tap(tester, find.byTooltip('Forward 10 seconds'));
    expect(calls.last.arguments, {'positionMs': 60000});
    await tap(tester, find.byTooltip('Play'));
    expect(calls.last.method, 'play');

    final finger = await tester.startGesture(tester.getCenter(find.byType(Slider)));
    await tester.pumpAndSettle();
    expect(find.text('00:30'), findsOneWidget);
    await playing(tester, at('talk'), positionMs: 56000);
    expect(find.text('00:30'), findsOneWidget);
    await finger.up();
    await tester.pumpAndSettle();
    expect(calls.last.method, 'seek');
    await playing(tester, at('talk'), positionMs: 56000);
    expect(find.text('00:56'), findsOneWidget);
    final format = tester.widget<Slider>(find.byType(Slider)).semanticFormatterCallback!;
    expect(format(61000), '01:01');

    await tap(tester, find.byTooltip('Speed'));
    expect(find.byType(PopupMenuItem<double>), findsNWidgets(PlayerPanel.speeds.length));
    await tap(tester, find.text('1.5x'));
    expect(calls.last.arguments, {'speed': 1.5});
    await playing(tester, at('talk'), speed: 1.5);
    expect(find.text('1.5x'), findsOneWidget);
    await tap(tester, find.byTooltip('Close player'));
    expect(calls.last.method, 'close');
    await playing(tester, null);
    expect(find.byType(PlayerPanel), findsNothing);

    broken = true;
    await tap(tester, find.text('talk'));
    expect(find.text('This recording cannot be played'), findsOneWidget);
  });

  testWidgets('renames, shares and deletes', (tester) async {
    add('one', 1, DateTime(2020));
    add('two', 2, DateTime(2021));
    await open(tester);
    await act(tester, 'one', 'Share');
    expect(system.last.arguments, {
      'paths': [at('one')],
      'mime': 'audio/mp4',
    });

    await playing(tester, at('one'));
    await act(tester, 'one', 'Rename');
    final confirm = find.widgetWithText(FilledButton, 'Rename');
    await tester.enterText(find.byType(TextField), '');
    await tap(tester, confirm);
    expect(find.text('Type a name'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'a/b');
    await tap(tester, confirm);
    expect(find.textContaining('A name cannot contain'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'two');
    await tap(tester, confirm);
    expect(find.text('This name is taken'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'lecture');
    await tap(tester, confirm);
    expect(File(at('lecture')).existsSync(), isTrue);
    expect(calls.map((call) => call.method), contains('close'));
    expect(find.text('lecture'), findsOneWidget);
    await act(tester, 'lecture', 'Rename');
    await tap(tester, confirm);
    expect(File(at('lecture')).existsSync(), isTrue);

    await act(tester, 'two', 'Delete');
    await tap(tester, find.text('Cancel'));
    expect(File(at('two')).existsSync(), isTrue);
    await act(tester, 'two', 'Delete');
    await tap(tester, find.text('Delete'));
    expect(File(at('two')).existsSync(), isFalse);

    await act(tester, 'lecture', 'Delete');
    File(at('lecture')).deleteSync();
    await tap(tester, find.text('Delete'));
    expect(find.text('No such file or directory'), findsOneWidget);
    expect(find.text('No recordings yet'), findsOneWidget);
  });

  testWidgets('sorts, searches and notices new files', (tester) async {
    add('b long', 90, DateTime(2020));
    add('A short', 3, DateTime(2022));
    add('c middle', 30, DateTime(2021));
    await open(tester);
    List<String> names() => [
      for (final tile in tester.widgetList<ListTile>(find.byType(ListTile))) (tile.title! as Text).data!,
    ];
    expect(names(), ['A short', 'c middle', 'b long']);
    for (final (label, expected) in [
      ('Oldest first', ['b long', 'c middle', 'A short']),
      ('Name', ['A short', 'b long', 'c middle']),
      ('Longest first', ['b long', 'c middle', 'A short']),
    ]) {
      await tap(tester, find.byTooltip('Sort'));
      await tap(tester, find.text(label));
      expect(names(), expected);
    }

    await tap(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'SHORT');
    await tester.pumpAndSettle();
    expect(names(), ['A short']);
    // A slip of the finger finds the recording, and no search is ever empty.
    await tester.enterText(find.byType(TextField), 'shrot');
    await tester.pumpAndSettle();
    expect(names(), ['A short']);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(names(), hasLength(1));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(names(), hasLength(3));
    await tap(tester, find.byTooltip('Search'));
    await tap(tester, find.byType(BackButton));
    expect(find.byTooltip('Sort'), findsOneWidget);

    add('d new', 1, DateTime(2023));
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(names(), hasLength(4));
  });
}
