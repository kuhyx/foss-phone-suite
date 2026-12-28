import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/relay/link_page.dart';
import 'package:suite_phone/sms/relay/qr_view.dart';
import 'package:suite_phone/sms/sms.dart';

import '../support/pump.dart';
import 'support/bench.dart';

void main() {
  const lifetime = Duration(seconds: 25);

  Future<void> open(
    WidgetTester tester,
    Bench bench, {
    Look look = Look.portrait,
  }) => tester.openSms(bench, (sms) => LinkPage(sms: sms), look: look);

  String code(WidgetTester tester) =>
      tester.widget<QrView>(find.byType(QrView)).text;

  int asked(Bench bench) => bench.relay.log.where((l) => l == 'pair').length;

  /// Ends the renewal of the code.
  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  testWidgets('shows a new code before the old one ends', (tester) async {
    final bench = Bench();
    await open(tester, bench);
    expect(code(tester), 'code 1');
    await tester.pump(lifetime);
    await tester.pump();
    expect(code(tester), 'code 2');
    await close(tester);
    expect(bench.relay.log.last, 'stopPairing');
    await tester.pump(lifetime);
    expect(asked(bench), 2);
  });

  testWidgets('leads on once the code is scanned', (tester) async {
    final bench = Bench();
    await open(tester, bench);
    bench.relay.scan();
    await tester.pumpAndSettle();
    expect(find.byType(QrView), findsNothing);
    expect(find.textContaining('One step is left'), findsOneWidget);
    await tester.tapText('Choose the SMS app');
    expect(bench.relay.log.last, 'openDefaultApps');
    // The user makes Google Messages the default there.
    bench.sms.isRole = false;
    await tester.leaveAndReturn();
    expect(find.text('Choose the SMS app'), findsNothing);
    expect(find.textContaining('Google Messages sends what'), findsOneWidget);
    await tester.pump(lifetime);
    expect(asked(bench), 1);
  });

  testWidgets('says when the default apps do not open', (tester) async {
    final bench = Bench(isPaired: true);
    bench.relay.failing['openDefaultApps'] = ('failed', 'No such page.');
    await open(tester, bench);
    await tester.tapText('Choose the SMS app');
    expect(
      find.text('Could not open the default apps. No such page.'),
      findsOneWidget,
    );
  });

  testWidgets('keeps a photographed code good while out of sight', (
    tester,
  ) async {
    final bench = Bench();
    await open(tester, bench);
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pump(lifetime * 3);
    expect(asked(bench), 1);
    [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pumpAndSettle();
    expect(code(tester), 'code 2');
    await close(tester);
  });

  testWidgets('asks again after a failure when told to', (tester) async {
    final bench = Bench();
    bench.relay.failing['pair'] = ('offline', 'There is no internet.');
    await open(tester, bench);
    expect(
      find.text('Could not get a code. There is no internet.'),
      findsOneWidget,
    );
    await tester.pump(lifetime);
    expect(asked(bench), 1);
    bench.relay.failing.clear();
    await tester.tapText('Try again');
    expect(find.textContaining('Could not get'), findsNothing);
    expect(code(tester), 'code 1');
    await close(tester);
  });

  testWidgets('a code that comes too late is not shown', (tester) async {
    final bench = Bench();
    final slow = Completer<void>();
    late Sms sms;
    await tester.openSms(bench, (made) {
      sms = made;
      return const Text('below');
    });
    bench.relay.slow = slow.future;
    unawaited(pushPage(tester.element(find.text('below')), LinkPage(sms: sms)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    bench.relay.scan();
    slow.complete();
    await tester.pumpAndSettle();
    expect(find.text('Unlink'), findsOneWidget);
    expect(find.byType(QrView), findsNothing);
    await tester.pump(lifetime);
    expect(asked(bench), 1);
  });

  group('unlinking', () {
    testWidgets('asks first, then offers a new code', (tester) async {
      final bench = Bench(isDefault: false, isPaired: true);
      await open(tester, bench);
      await tester.tapText('Unlink');
      await tester.tapText('Cancel');
      expect(bench.relay.log, isEmpty);
      await tester.tapText('Unlink');
      await tester.tap(find.widgetWithText(FilledButton, 'Unlink'));
      await tester.pumpAndSettle();
      expect(bench.relay.log, ['unpair', 'pair']);
      expect(code(tester), 'code 1');
      await close(tester);
    });

    testWidgets('works also when Google Messages does not hear of it', (
      tester,
    ) async {
      final bench = Bench(isDefault: false, isPaired: true);
      bench.relay.failing['unpair'] = ('offline', 'It did not answer.');
      await open(tester, bench);
      await tester.tapText('Unlink');
      await tester.tap(find.widgetWithText(FilledButton, 'Unlink'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not tell Google Messages. It did not answer.'),
        findsOneWidget,
      );
      expect(find.byType(QrView), findsOneWidget);
      await close(tester);
    });
  });

  for (final look in Look.values) {
    testWidgets('everything can be reached in ${look.name}', (tester) async {
      final bench = Bench();
      await open(tester, bench, look: look);
      await tester.ensureVisible(find.byType(QrView));
      expect(tester.takeException(), isNull);
      bench.relay.scan();
      await tester.pumpAndSettle();
      for (final way in ['Choose the SMS app', 'Unlink']) {
        await tester.ensureVisible(find.text(way));
        expect(find.text(way).hitTestable(), findsOneWidget);
      }
    });
  }
}
