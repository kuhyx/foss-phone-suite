import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

void main() {
  final calls = <MethodCall>[];
  var answers = <String, Object?>{};

  setUp(() {
    calls.clear();
    answers = {};
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(
      SuiteSystem.channel,
      (call) async {
        calls.add(call);
        return answers[call.method];
      },
    );
  });

  test('formats durations, sizes and days', () {
    expect(formatDuration(const Duration(minutes: 2, seconds: 3)), '02:03');
    expect(formatDuration(const Duration(hours: 1, seconds: 9)), '1:00:09');
    expect(formatDuration(const Duration(seconds: -5)), '00:00');
    expect(formatBytes(512), '512 B');
    expect(formatBytes(1536), '1.5 KB');
    expect(formatBytes(20 * 1024 * 1024), '20 MB');
    expect(formatBytes(1 << 60), '1048576 TB');
    final now = DateTime(2026, 3, 1, 9, 5);
    expect(formatDay(now, now: now), 'Today');
    expect(formatDay(DateTime(2026, 2, 28, 23), now: now), 'Yesterday');
    expect(formatDay(DateTime(2026, 1, 3), now: now), '3 Jan');
    expect(formatDayTime(DateTime(2024, 5, 3, 7, 4), now: now), '3 May 2024, 07:04');
  });

  test('system calls carry their arguments', () async {
    const system = SuiteSystem();
    expect(await system.has([SuitePermission.camera]), isFalse);
    expect(await system.request([SuitePermission.camera]), isFalse);
    answers['saveMedia'] = 'content://1';
    expect(await system.saveMedia('/a.jpg', 'image/jpeg'), 'content://1');
    await system.openFile('/a', 'text/plain');
    await system.shareFiles(['/a']);
    expect(calls.map((c) => c.method), ['has', 'request', 'saveMedia', 'openFile', 'shareFiles']);
    expect(calls.last.arguments, {
      'paths': ['/a'],
      'mime': '*/*',
    });
  });

  testWidgets('about page links the source and the licences', (tester) async {
    await tester.pumpWidget(
      const SuiteApp(
        title: 'T',
        home: Scaffold(body: AboutButton(appName: 'Clock')),
      ),
    );
    await tester.tap(find.byType(AboutButton));
    await tester.pumpAndSettle();
    expect(find.byType(AboutPage), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    LicenseRegistry.addLicense(
      () => Stream.value(const LicenseEntryWithLineBreaks(['made_up'], 'Do as you like.')),
    );
    await tester.tap(find.text('Source'));
    expect(calls.single.arguments, {'uri': suiteSourceUrl, 'mime': null});
    await tester.tap(find.text('Licences'));
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsNothing);
    await tester.tap(find.text('made_up'));
    await tester.pumpAndSettle();
    expect(find.text('Do as you like.'), findsOneWidget);
  });

  // The last licence never comes, so this one stands after the test that reads them all.
  testWidgets('a bar shows that the licences are read', (tester) async {
    LicenseRegistry.addLicense(() => Stream.fromFuture(Completer<LicenseEntry>().future));
    await tester.pumpWidget(const MaterialApp(home: LicencesPage()));
    await tester.pump();
    expect(find.byType(AppProgress), findsOneWidget);
  });

  testWidgets('text prompt validates, submits and cancels', (tester) async {
    final results = <String?>[];
    await tester.pumpWidget(
      SuiteApp(
        title: 'T',
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await promptText(
                context,
                title: 'Name',
                initial: 'old',
                validate: (v) => v.isEmpty ? 'Empty' : null,
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  ');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Empty'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' new ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(results, ['new', null]);
  });

  testWidgets('permission gate asks, offers settings, and rechecks on resume', (tester) async {
    answers = {'has': false, 'request': false};
    await tester.pumpWidget(
      SuiteApp(
        title: 'T',
        home: PermissionGate(
          permissions: const [SuitePermission.microphone],
          reason: 'To record',
          builder: (_) => const Text('inside'),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('To record'), findsOneWidget);
    await tester.tap(find.text('Allow'));
    await tester.pump();
    await tester.tap(find.text('Settings'));
    expect(calls.last.method, 'openAppSettings');
    answers['has'] = true;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('inside'), findsOneWidget);
  });
}
