import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/app/home_page.dart';
import 'package:suite_phone/calls/call_screen.dart';
import 'package:suite_phone/main.dart' as app;

import '../support/pump.dart';

/// The whole app on a channel that answers like a phone without calls.
void main() {
  void answer(WidgetTester tester) =>
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('suite_phone/android'),
        (call) async {
          return switch (call.method) {
            'calls' => {
              'calls': [
                {'id': 'r', 'status': 'ringing', 'number': '600'},
              ],
            },
            'query' || 'sims' => <Object?>[],
            'initialLaunch' => <String, Object?>{},
            _ => false,
          };
        },
      );

  testWidgets('opens on the tabs', (tester) async {
    answer(tester);
    tester.look(Look.portrait);
    app.main();
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.text('Your call log'), findsOneWidget);
  });

  testWidgets('opens the call screen in its own window', (tester) async {
    answer(tester);
    tester.look(Look.portrait);
    app.callMain();
    await tester.pumpAndSettle();
    expect(find.byType(CallScreen), findsOneWidget);
    expect(find.byTooltip('Answer'), findsOneWidget);
  });
}
