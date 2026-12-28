import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/access_notes.dart';
import 'package:suite_phone/sms/composer.dart';
import 'package:suite_phone/sms/relay/link_page.dart';
import 'package:suite_phone/sms/settings_page.dart';
import 'package:suite_phone/sms/sms_access.dart';
import 'package:suite_phone/sms/sms_android.dart';

import '../support/pump.dart';
import 'support/bench.dart';

/// Messages while Google Messages is the messages app and linked.
void main() {
  late Bench bench;

  Bench linked({bool canRead = true}) {
    final bench = Bench(isDefault: false, isPaired: true, canRead: canRead);
    bench.messages
      ..addThread(7, [anna], snippet: 'See you at six', unread: true)
      ..addThread(8, [jan], snippet: 'Thanks');
    return bench;
  }

  setUp(() => bench = linked());

  group('the list', () {
    Future<void> menuOf(WidgetTester tester, String name) async {
      await tester.longPress(find.text(name));
      await tester.pumpAndSettle();
      await tester.tapTip('More');
    }

    testWidgets('offers only what Google Messages can be told', (tester) async {
      await tester.openInbox(bench);
      expect(find.byType(RoleNote), findsNothing);
      await menuOf(tester, 'Łukasz');
      for (final missing in ['Mute', 'Mark as read', 'Mark as unread']) {
        expect(find.text(missing), findsNothing);
      }
      await tester.tapOutside();
      await tester.tapTip('Delete');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(bench.relay.log, ['deleteThread $jan']);
      await menuOf(tester, 'Anna Nowak');
      await tester.tapText('Mark as read');
      expect(bench.relay.log.last, 'markRead $anna');
    });

    testWidgets('marks everything as read', (tester) async {
      await tester.openInbox(bench);
      await tester.tapTip('More');
      await tester.tapText('Mark all as read');
      expect(bench.relay.log, ['markRead $anna']);
    });

    testWidgets('asks only to be allowed to read', (tester) async {
      bench = linked(canRead: false);
      await tester.openInbox(bench);
      expect(find.text('Set as default'), findsNothing);
      await tester.tapText('Allow');
      expect(
        bench.android.log,
        contains('requestPermissions $readSms,$sendSms'),
      );
      expect(find.text('See you at six'), findsOneWidget);
    });
  });

  group('the link', () {
    Future<void> close(WidgetTester tester) =>
        tester.pumpWidget(const SizedBox());

    testWidgets('is offered instead of the role', (tester) async {
      bench = Bench(isDefault: false);
      await tester.openInbox(bench);
      await tester.tapText('Link');
      expect(find.byType(LinkPage), findsOneWidget);
      await close(tester);
    });

    testWidgets('is in the settings', (tester) async {
      bench = Bench();
      final sms = await tester.openSms(
        bench,
        (sms) => SmsSettingsPage(sms: sms),
      );
      expect(find.text('Through Google Messages, not linked'), findsOneWidget);
      expect(find.text('Delivery reports'), findsOneWidget);
      await tester.tapText('RCS chats');
      expect(find.byType(LinkPage), findsOneWidget);
      bench.relay.tapEmoji();
      bench.sms.isRole = false;
      await sms.access.check();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Linked to Google Messages'), findsOneWidget);
      expect(find.byType(RoleNote), findsNothing);
      expect(find.text('Delivery reports'), findsNothing);
      expect(find.text('Notifications'), findsNothing);
    });
  });

  group('writing', () {
    Future<void> write(
      WidgetTester tester, {
      List<String> numbers = const [anna],
      Look look = Look.portrait,
    }) async {
      await tester.openSms(
        bench,
        (sms) => Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Composer(sms: sms, threadId: 7, numbers: numbers),
          ),
        ),
        look: look,
      );
      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.pumpAndSettle();
    }

    testWidgets('leaves the SIM and the kind to Google Messages', (
      tester,
    ) async {
      bench.sms.simList = const [SmsSim(1, 'Orange'), SmsSim(2, 'Play')];
      await write(tester);
      expect(find.textContaining('SMS'), findsNothing);
      expect(find.textContaining('Play'), findsNothing);
      await tester.tapTip('Send');
      expect(bench.relay.log, ['send $anna "Hello" []']);
      expect(find.text('Hello'), findsNothing);
      expect(find.text('Message'), findsOneWidget);
    });

    testWidgets('goes as an SMS when Google Messages is away', (tester) async {
      bench.relay.failing['send'] = ('offline', 'There is no internet.');
      await write(tester);
      await tester.tapTip('Send');
      expect(
        find.text('Could not send the message. There is no internet.'),
        findsOneWidget,
      );
      await tester.tapText('Send as SMS');
      expect(bench.relay.log.last, 'sendPlain $anna "Hello"');
      expect(find.text('Hello'), findsNothing);
      expect(find.text('Send as SMS'), findsNothing);
    });

    testWidgets('never twice when it may have been sent', (tester) async {
      bench.relay.failing['send'] = ('maybe_sent', 'Look in the conversation.');
      await write(tester);
      await tester.tapTip('Send');
      expect(find.textContaining('Look in the'), findsOneWidget);
      expect(find.text('Send as SMS'), findsNothing);
    });

    testWidgets('to a group is no choice of single SMS', (tester) async {
      bench.relay.failing['send'] = ('offline', 'There is no internet.');
      await write(tester, numbers: [anna, jan]);
      await tester.tapTip('Send');
      expect(find.textContaining('no internet'), findsOneWidget);
      expect(find.text('Send as SMS'), findsNothing);
    });

    for (final look in Look.values) {
      testWidgets('the way out can be reached in ${look.name}', (tester) async {
        bench.relay.failing['send'] = (
          'not_default',
          'Google Messages must be the default SMS app to send.',
        );
        await write(tester, look: look);
        await tester.tapTip('Send');
        for (final way in [find.text('Send as SMS'), find.byTooltip('Hide')]) {
          await tester.ensureVisible(way);
          expect(way.hitTestable(), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('declining a call with a text', () {
    const answer = "I'll call you later.";

    Future<void> decline(WidgetTester tester) async {
      await tester.openAction(
        bench.android,
        (context, services) => bench.messaging.declineWithText!(
          context,
          services,
          anna,
          decline: () => bench.relay.log.add('declined'),
        ),
      );
      await tester.tapText('go');
      await tester.tapText(answer);
    }

    testWidgets('sends it through Google Messages', (tester) async {
      await decline(tester);
      expect(bench.relay.log, ['send $anna "$answer" []', 'declined']);
    });

    testWidgets('sends an SMS at once when that is away', (tester) async {
      bench.relay.failing['send'] = ('unpaired', 'Link it again.');
      await decline(tester);
      expect(bench.relay.log, [
        'send $anna "$answer" []',
        'sendPlain $anna "$answer"',
        'declined',
      ]);
    });

    testWidgets('does not risk to send it twice', (tester) async {
      bench.relay.failing['send'] = ('maybe_sent', 'Look in the conversation.');
      await decline(tester);
      expect(find.text('Answer not sent'), findsOneWidget);
      expect(bench.relay.log, ['send $anna "$answer" []']);
    });
  });
}
