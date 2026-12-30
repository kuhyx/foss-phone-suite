import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/home_page.dart';
import 'package:suite_phone/calls/call_screen.dart';
import 'package:suite_phone/main.dart' as app;

import '../support/pump.dart';

/// The whole app on channels that answer like a phone with one ringing call.
void main() {
  void answer(WidgetTester tester) {
    tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(
        const MethodChannel('suite_phone/android'),
        (call) async => switch (call.method) {
          'calls' => {
            'calls': [
              {'id': 'r', 'status': 'ringing', 'number': '600'},
            ],
          },
          'query' || 'sims' || 'getList' => <Object?>[],
          'initialLaunch' => <String, Object?>{},
          _ => false,
        },
      )
      ..setMockMethodCallHandler(
        const MethodChannel('suite_phone/sms'),
        (call) async => switch (call.method) {
          'isDefault' => false,
          'prefs' => <String, String>{},
          _ => null,
        },
      );
  }

  testWidgets('opens on the tabs', (tester) async {
    answer(tester);
    tester.look(Look.portrait);
    app.main();
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Calls'),
      ),
      findsOneWidget,
    );
    expect(find.text('Messages'), findsOneWidget);
  });

  testWidgets('answers who rings without a window', (tester) async {
    answer(tester);
    final asked = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.allMessagesHandler =
        (channel, handler, message) {
          if (channel == 'suite_phone/android') {
            asked.add(const StandardMethodCodec().decodeMethodCall(message));
          }
          return handler?.call(message);
        };
    await app.callerMain(['600']);
    tester.binding.defaultBinaryMessenger.allMessagesHandler = null;
    expect(asked.last.method, 'warnOfCaller');
    expect(asked.last.arguments, {'number': '600', 'warning': null});
  });

  testWidgets('opens the call screen in its own window', (tester) async {
    answer(tester);
    tester.look(Look.portrait);
    app.callMain();
    await tester.pumpAndSettle();
    expect(find.byType(CallScreen), findsOneWidget);
    expect(find.byTooltip('Answer'), findsOneWidget);
    expect(find.text('Message'), findsOneWidget);
  });
}
