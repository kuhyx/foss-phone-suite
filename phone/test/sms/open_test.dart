import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/conversation_page.dart';
import 'package:suite_phone/sms/new_message_page.dart';
import 'package:suite_phone/sms/open.dart';
import 'package:suite_phone/sms/outgoing.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/sms_access.dart';
import 'package:suite_phone/sms/sms_android.dart';

import '../support/pump.dart';
import 'support/bench.dart';

const _pdf = FileInfo(type: 'application/pdf', name: 'plan.pdf', size: 1000);
const _needsRole =
    'To send files, make Phone your default messages app in the Messages tab '
    'first.';

final Finder _back = find.byType(BackButton);

void main() {
  late Bench bench;
  late Sms sms;

  /// Taps a button that runs [action], with nothing known about the phone yet.
  Future<void> go(
    WidgetTester tester,
    Future<void> Function(BuildContext context) action,
  ) async {
    await tester.openAction(bench.android, (context, services) {
      sms = Sms(services, bench.sms, bench.relay);
      return action(context);
    });
    await tester.tapText('go');
  }

  Future<void> launch(WidgetTester tester, SmsLaunch what) =>
      go(tester, (context) => openLaunch(context, sms, what));

  /// Anna's conversation is number 7.
  void withAnna({bool isDefault = true, bool canRead = true}) {
    bench = Bench(isDefault: isDefault, canRead: canRead);
    bench.sms.threads[anna] = 7;
    bench.messages
      ..addThread(7, [anna])
      ..addSms(7, 'See you at six');
  }

  setUp(withAnna);

  group('a link', () {
    testWidgets('opens the conversation and adds to its draft', (tester) async {
      bench.sms.stored['draft.7'] = 'Hi Anna';
      await launch(
        tester,
        const SmsLaunch(link: 'sms:$anna?body=On%20my%20way'),
      );
      expect(find.text('See you at six'), findsOneWidget);
      expect(find.text('Hi Anna\nOn my way'), findsOneWidget);
      expect(bench.android.log, isNot(contains(startsWith('openUri'))));
    });

    testWidgets('without a number asks whom to write to', (tester) async {
      await launch(tester, const SmsLaunch(link: 'sms:?body=On%20my%20way'));
      final page = tester.widget<NewMessagePage>(find.byType(NewMessagePage));
      expect(page.text, 'On my way');
    });

    testWidgets('goes to the other app without access', (tester) async {
      withAnna(isDefault: false, canRead: false);
      await launch(
        tester,
        const SmsLaunch(link: 'sms:$anna?body=On%20my%20way'),
      );
      expect(
        bench.android.log,
        contains('openUri sms:%2B48600100200?body=On%20my%20way'),
      );
      expect(find.byType(ConversationPage), findsNothing);
    });

    testWidgets('says so when there is no other app', (tester) async {
      withAnna(isDefault: false, canRead: false);
      bench.android.failing.add('openUri');
      await launch(tester, const SmsLaunch(link: 'sms:$anna'));
      expect(
        find.text('Could not open the messages app. openUri failed'),
        findsOneWidget,
      );
    });

    testWidgets('stays here once Android settings gave access', (tester) async {
      withAnna(isDefault: false, canRead: false);
      await go(tester, (context) async {
        await sms.prepare();
        bench.android.granted.add(readSms);
        if (!context.mounted) return;
        await openLaunch(context, sms, const SmsLaunch(link: 'sms:$anna'));
      });
      expect(find.text('See you at six'), findsOneWidget);
    });

    testWidgets('says so when the conversation does not open', (tester) async {
      bench.sms.failing['threadFor'] = 'Restart the phone.';
      await launch(tester, const SmsLaunch(link: 'sms:$anna'));
      expect(
        find.text('Could not open the conversation. Restart the phone.'),
        findsOneWidget,
      );
      expect(find.byType(ConversationPage), findsNothing);
    });
  });

  group('a share', () {
    testWidgets('asks whom to send it to', (tester) async {
      bench.sms.infos['content://a'] = _pdf;
      await launch(
        tester,
        const SmsLaunch(text: 'The plan', files: ['content://a']),
      );
      final page = tester.widget<NewMessagePage>(find.byType(NewMessagePage));
      expect(page.text, 'The plan');
      expect(page.files, [(uri: 'content://a', info: _pdf)]);
    });

    testWidgets('to somebody is attached in the conversation', (tester) async {
      bench.sms.infos['content://a'] = _pdf;
      await launch(
        tester,
        const SmsLaunch(
          link: 'smsto:$anna',
          text: 'The plan',
          files: ['content://a'],
        ),
      );
      expect(find.text('The plan'), findsOneWidget);
      expect(find.textContaining('plan.pdf'), findsOneWidget);
    });

    testWidgets('leaves out a file that cannot be read', (tester) async {
      bench.sms.failing['fileInfo'] = 'Share it again.';
      await launch(
        tester,
        const SmsLaunch(text: 'The plan', files: ['content://a']),
      );
      expect(
        find.text('Could not attach a file. Share it again.'),
        findsOneWidget,
      );
      final page = tester.widget<NewMessagePage>(find.byType(NewMessagePage));
      expect(page.text, 'The plan');
      expect(page.files, isEmpty);
    });

    testWidgets('of files needs the messages here', (tester) async {
      withAnna(isDefault: false, canRead: false);
      await launch(
        tester,
        const SmsLaunch(text: 'The plan', files: ['content://a']),
      );
      expect(find.text(_needsRole), findsOneWidget);
      expect(find.byType(NewMessagePage), findsNothing);
    });

    testWidgets('of files is not lost in the other app', (tester) async {
      withAnna(isDefault: false, canRead: false);
      await go(
        tester,
        (context) => writeTo(
          context,
          sms,
          [anna],
          files: const <OutgoingFile>[(uri: 'content://a', info: _pdf)],
        ),
      );
      expect(find.text(_needsRole), findsOneWidget);
      expect(bench.android.log, isNot(contains(startsWith('openUri'))));
    });
  });

  group('a notification', () {
    testWidgets('opens its conversation', (tester) async {
      await launch(tester, const SmsLaunch(threadId: 7));
      expect(find.text('See you at six'), findsOneWidget);
    });

    testWidgets('opens nothing while reading is not allowed', (tester) async {
      withAnna(isDefault: false, canRead: false);
      await launch(tester, const SmsLaunch(threadId: 7));
      expect(find.byType(ConversationPage), findsNothing);
      expect(bench.messages.queries, isEmpty);
    });

    testWidgets('of a deleted conversation opens nothing', (tester) async {
      await launch(tester, const SmsLaunch(threadId: 8));
      expect(find.byType(ConversationPage), findsNothing);
    });

    testWidgets('does not open a conversation twice', (tester) async {
      await tester.openInbox(bench);
      for (var i = 0; i < 2; i++) {
        bench.sms.launchController.add(const SmsLaunch(threadId: 7));
        await tester.pumpAndSettle();
      }
      expect(find.byType(ConversationPage), findsOneWidget);
      await tester.tapOn(_back);
      expect(find.byType(ConversationPage), findsNothing);
    });
  });

  testWidgets('a chosen person takes the place of the choice', (tester) async {
    await go(
      tester,
      (context) => pushPage(
        context,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => writeTo(context, sms, [anna], replace: true),
              child: const Text('choose Anna'),
            ),
          ),
        ),
      ),
    );
    await sms.prepare();
    await tester.tapText('choose Anna');
    expect(find.text('See you at six'), findsOneWidget);
    await tester.tapOn(_back);
    expect(find.text('go'), findsOneWidget);
  });

  testWidgets('a search hit opens also from its conversation', (tester) async {
    await launch(tester, const SmsLaunch(threadId: 7));
    final page = tester.element(find.byType(ConversationPage));
    final around = DateTime(2026, 12, 23, 10);
    openThread(page, sms, 7, [anna], around: around).ignore();
    await tester.pumpAndSettle();
    final shown = tester.widget<ConversationPage>(
      find.byType(ConversationPage),
    );
    expect(shown.around, around);
  });
}
