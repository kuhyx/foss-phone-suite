import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/app/home_page.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

/// The notice of a missed call has to stay until the user saw the call.
void main() {
  late FakeAndroid android;

  setUp(() {
    android = FakeAndroid()
      ..isDialer = true
      ..sampleCalls()
      ..granted.addAll([
        'android.permission.READ_CALL_LOG',
        'android.permission.WRITE_CALL_LOG',
      ]);
  });

  Future<void> show(WidgetTester tester) async {
    await tester.open(android, (services) => HomePage(services: services));
    android.log.clear();
  }

  Future<void> missACall(WidgetTester tester) async {
    android.changeController.add(null);
    await tester.pumpAndSettle();
  }

  testWidgets('goes when the call log is in front', (tester) async {
    await show(tester);
    await missACall(tester);
    expect(android.log, contains('clearMissedCalls'));
  });

  testWidgets('stays while another app is in front', (tester) async {
    await show(tester);
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await missACall(tester);
    expect(android.log, isNot(contains('clearMissedCalls')));
    [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pumpAndSettle();
    expect(android.log, contains('clearMissedCalls'));
  });

  testWidgets('stays until the user comes back to the Calls tab', (
    tester,
  ) async {
    await show(tester);
    await tester.tapText('Contacts');
    await missACall(tester);
    await tester.leaveAndReturn();
    expect(android.log, isNot(contains('clearMissedCalls')));
    await tester.tapOn(find.text('Calls').last);
    expect(android.log, contains('clearMissedCalls'));
  });
}
