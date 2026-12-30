import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/relay/link_page.dart';

import '../support/pump.dart';
import 'support/bench.dart';

void main() {
  /// Google Messages has the SMS role, so it can be linked.
  Bench ready() => Bench(isDefault: false);

  Future<void> open(
    WidgetTester tester,
    Bench bench, {
    Look look = Look.portrait,
  }) => tester.openSms(bench, (sms) => LinkPage(sms: sms), look: look);

  /// As far as the emoji. Its progress bar never settles.
  Future<void> signIn(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Sign in to Google'));
    await tester.tap(find.text('Sign in to Google'));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('needs Google Messages as the SMS app first', (tester) async {
    final bench = Bench();
    await open(tester, bench);
    expect(find.text('Sign in to Google'), findsNothing);
    await tester.tapText('Choose the SMS app');
    expect(bench.relay.log, ['openDefaultApps']);
    bench.sms.isRole = false;
    await tester.leaveAndReturn();
    expect(find.text('Choose the SMS app'), findsNothing);
    expect(find.text('Sign in to Google'), findsOneWidget);
    expect(find.textContaining('your whole Google account'), findsOneWidget);
  });

  testWidgets('links once the emoji is tapped', (tester) async {
    final bench = ready();
    await open(tester, bench);
    await signIn(tester);
    expect(find.text('🦊'), findsOneWidget);
    bench.relay.tapEmoji();
    await tester.pumpAndSettle();
    expect(find.text('🦊'), findsNothing);
    expect(find.textContaining('Google Messages sends what'), findsOneWidget);
    expect(bench.relay.log, ['signIn', 'confirm']);
  });

  testWidgets('leads to Google Messages while the emoji waits', (tester) async {
    final bench = ready();
    await open(tester, bench);
    await signIn(tester);
    await tester.tap(find.text('Open Google Messages'));
    await tester.pump();
    expect(bench.relay.log, ['signIn', 'confirm', 'openGoogleMessages']);
    expect(find.text('🦊'), findsOneWidget);
    bench.relay.tapEmoji();
    await tester.pumpAndSettle();
  });

  testWidgets('closing the page of Google changes nothing', (tester) async {
    final bench = ready();
    bench.relay.emoji = null;
    await open(tester, bench);
    await signIn(tester);
    expect(find.text('Sign in to Google'), findsOneWidget);
    expect(find.textContaining('Could not link'), findsNothing);
    expect(bench.relay.log, ['signIn']);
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

  testWidgets('says why it did not work, until the next try', (tester) async {
    final bench = ready();
    bench.relay.failing['signIn'] = ('offline', 'There is no internet.');
    await open(tester, bench);
    await signIn(tester);
    expect(find.text('Could not link. There is no internet.'), findsOneWidget);
    bench.relay.failing.clear();
    await signIn(tester);
    expect(find.textContaining('Could not link'), findsNothing);
    bench.relay.refuse('That was another emoji.');
    await tester.pumpAndSettle();
    expect(
      find.text('Could not link. That was another emoji.'),
      findsOneWidget,
    );
  });

  testWidgets('can be cancelled while the emoji waits', (tester) async {
    final bench = ready();
    await open(tester, bench);
    await signIn(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(bench.relay.log.last, 'stopPairing');
    expect(find.text('Sign in to Google'), findsOneWidget);
    expect(find.textContaining('Could not link'), findsNothing);
  });

  testWidgets('leaving stops a try, also one that is not that far', (
    tester,
  ) async {
    final bench = ready();
    final slow = Completer<void>();
    bench.relay.slow = slow.future;
    await open(tester, bench);
    await signIn(tester);
    expect(find.byType(AppProgress), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    slow.complete();
    await tester.pump();
    expect(bench.relay.log, ['signIn', 'stopPairing', 'stopPairing']);
  });

  group('unlinking', () {
    testWidgets('asks first, then offers to link again', (tester) async {
      final bench = Bench(isDefault: false, isPaired: true);
      await open(tester, bench);
      await tester.tapText('Unlink');
      await tester.tapText('Cancel');
      expect(bench.relay.log, isEmpty);
      await tester.tapText('Unlink');
      await tester.tap(find.widgetWithText(FilledButton, 'Unlink'));
      await tester.pumpAndSettle();
      expect(bench.relay.log, ['unpair']);
      expect(find.text('Sign in to Google'), findsOneWidget);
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
      expect(find.text('Sign in to Google'), findsOneWidget);
    });
  });

  for (final look in Look.values) {
    testWidgets('everything can be reached in ${look.name}', (tester) async {
      final bench = ready();
      await open(tester, bench, look: look);
      await signIn(tester);
      for (final way in ['Open Google Messages', 'Cancel']) {
        await tester.ensureVisible(find.text(way));
        expect(find.text(way).hitTestable(), findsOneWidget);
      }
      bench.relay.tapEmoji();
      bench.sms.isRole = true;
      await tester.leaveAndReturn();
      for (final way in ['Choose the SMS app', 'Unlink']) {
        await tester.ensureVisible(find.text(way));
        expect(find.text(way).hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
