import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/calls/dialer.dart';
import 'package:suite_phone/contacts/blocked_store.dart';
import 'package:suite_phone/contacts/contact_page.dart';
import 'package:suite_phone/contacts/contact_store.dart';
import 'package:suite_phone/contacts/edit_page.dart';
import 'package:suite_phone/sms/conversation_bar.dart';
import 'package:suite_phone/sms/conversation_page.dart';
import 'package:suite_phone/sms/sms.dart';

import '../support/pump.dart';
import 'conversation_support.dart';
import 'support/bench.dart';

const _stranger = '+48500600700';

void main() {
  late Bench bench;

  setUp(() {
    bench = Bench();
    bench.android
      ..isDialer = true
      ..granted.addAll([callPhone, readPhoneState]);
  });

  /// A conversation with [numbers] on top of another page.
  Future<Sms> bar(
    WidgetTester tester,
    List<String> numbers, {
    Look look = Look.portrait,
  }) async {
    final sms = await tester.openSms(
      bench,
      (sms) => Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => pushPage(
              context,
              Scaffold(
                appBar: ConversationBar(
                  sms: sms,
                  threadId: thread,
                  numbers: numbers,
                ),
                body: const Text('the messages'),
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
      look: look,
    );
    await tester.tapText('go');
    return sms;
  }

  void blocked(List<String> numbers) => bench.android.tables[blockedUri] = [
    for (final (i, number) in numbers.indexed)
      {'_id': i + 1, 'original_number': number},
  ];

  group('the title', () {
    testWidgets('leads to the contact', (tester) async {
      await bar(tester, [anna]);
      await tester.tapText('Anna Nowak');
      expect(tester.widget<ContactPage>(find.byType(ContactPage)).id, 1);
    });

    testWidgets('offers to add an unknown number', (tester) async {
      final sms = await bar(tester, [_stranger]);
      await tester.tapText(_stranger);
      await tester.tapText('Add to contacts');
      final page = tester.widget<EditPage>(find.byType(EditPage));
      expect((page.contact, page.number), (null, _stranger));

      bench.android.tables[contactsUri]!.add({
        '_id': 3,
        'lookup': 'k3',
        'display_name': 'Ewa',
        'starred': 0,
      });
      bench.android.tables[phonesUri]!.add({
        'contact_id': 3,
        'data1': _stranger,
      });
      await sms.services.directory.reload();
      Navigator.pop(tester.element(find.byType(EditPage)));
      await tester.pumpAndSettle();
      expect(find.text('Ewa'), findsOneWidget);
    });

    testWidgets('lets an unknown number be copied', (tester) async {
      final copied = tester.watchClipboard();
      await bar(tester, [_stranger]);
      await tester.tapText(_stranger);
      expect(find.text('Call'), findsNothing); // The bar has a button for it.
      await tester.tapText('Copy');
      expect(copied, [_stranger]);
    });

    testWidgets('of a sender with letters cannot be added', (tester) async {
      await bar(tester, ['InPost']);
      await tester.tapText('InPost');
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Add to contacts'), findsNothing);
    });

    testWidgets('of an unknown sender leads nowhere', (tester) async {
      await bar(tester, ['']);
      await tester.tapText('Unknown sender');
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byTooltip('Call'), findsNothing);
      await tester.tapTip('More');
      expect(find.text('Block'), findsNothing);
      expect(find.text('Delete conversation'), findsOneWidget);
    });

    testWidgets('of a group leads to its people', (tester) async {
      await bar(tester, [anna, _stranger]);
      await tester.tapText('Anna Nowak, $_stranger');
      expect(find.text('2 people'), findsOneWidget);
      await tester.tapText('Anna Nowak');
      expect(tester.widget<ContactPage>(find.byType(ContactPage)).id, 1);
    });

    testWidgets('of a group lets an unknown one be called or written to', (
      tester,
    ) async {
      bench.sms.threads[_stranger] = 8;
      await bar(tester, [anna, _stranger]);
      Future<void> pick(String action) async {
        await tester.tapText('Anna Nowak, $_stranger');
        await tester.tapText(_stranger);
        await tester.tapText(action);
      }

      await pick('Call');
      expect(bench.android.log, contains('placeCall $_stranger'));
      await pick('Send message');
      final page = tester.widget<ConversationPage>(
        find.byType(ConversationPage),
      );
      expect(page.threadId, 8);
      expect(page.numbers, [_stranger]);
    });
  });

  group('a call', () {
    testWidgets('is one tap away', (tester) async {
      await bar(tester, [anna]);
      await tester.tapTip('Call');
      expect(bench.android.log, contains('placeCall $anna'));
    });

    testWidgets('is not offered for letters or a group', (tester) async {
      for (final numbers in [
        ['InPost'],
        [anna, jan],
      ]) {
        await bar(tester, numbers);
        expect(find.text('the messages'), findsOneWidget);
        expect(find.byTooltip('Call'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('blocking', () {
    testWidgets('asks, and can be taken back', (tester) async {
      await bar(tester, [anna]);
      await tester.tapTip('More');
      await tester.tapText('Block');
      expect(bench.android.ops, isEmpty);
      await tester.tapText('Block');
      expect(bench.android.ops.single.values, {'original_number': anna});
      expect(find.text('$anna is blocked.'), findsOneWidget);

      // The same number may be on the list in several writings.
      blocked(['997', '600 100 200', anna]);
      bench.android.batches.clear();
      await tester.tapTip('More');
      expect(find.text('Block'), findsNothing);
      await tester.tapText('Unblock');
      expect(
        [for (final op in bench.android.ops) (op.type, op.uri)],
        [('delete', '$blockedUri/2'), ('delete', '$blockedUri/3')],
      );
      expect(find.text('$anna is unblocked.'), findsOneWidget);
    });

    testWidgets('that cannot be taken back says so', (tester) async {
      blocked([anna]);
      bench.android.failing.add('batch');
      await bar(tester, [anna]);
      await tester.tapTip('More');
      await tester.tapText('Unblock');
      expect(
        find.text('Could not unblock the number. batch failed'),
        findsOneWidget,
      );
      expect(find.text('$anna is unblocked.'), findsNothing);
    });

    testWidgets('works for senders with letters', (tester) async {
      blocked(['24', 'Play']);
      await bar(tester, ['Play24']);
      await tester.tapTip('More');
      expect(find.text('Unblock'), findsNothing);
      await tester.tapText('Block');
      await tester.tapText('Block');
      expect(bench.android.ops.single.values, {'original_number': 'Play24'});
      blocked(['Play24']);
      await tester.tapTip('More');
      expect(find.text('Unblock'), findsOneWidget);
    });

    testWidgets('says what it needs when the list is closed', (tester) async {
      await bar(tester, [anna]);
      bench.android
        ..isDialer = false
        ..failing.add('query');
      await tester.tapTip('More');
      await tester.tapText('Block');
      expect(
        find.text('Set Phone as your default phone app to block numbers.'),
        findsOneWidget,
      );
    });

    testWidgets('is not offered for a group', (tester) async {
      await bar(tester, [anna, jan]);
      await tester.tapTip('More');
      expect(find.text('Delete conversation'), findsOneWidget);
      expect(find.text('Block'), findsNothing);
    });
  });

  testWidgets('two quick taps open one menu', (tester) async {
    await bar(tester, [anna]);
    final slow = Completer<void>();
    bench.android.waitFor['query'] = slow.future;
    await tester.tap(find.byTooltip('More'));
    await tester.tap(find.byTooltip('More'));
    slow.complete();
    await tester.pumpAndSettle();
    expect(find.text('Block'), findsOneWidget);
  });

  group('deleting the conversation', () {
    Future<void> ask(WidgetTester tester) async {
      await tester.tapTip('More');
      await tester.tapText('Delete conversation');
      expect(find.text('Delete this conversation?'), findsOneWidget);
    }

    testWidgets('asks, then closes it', (tester) async {
      final sms = await bar(tester, [anna]);
      sms.drafts.of(thread).addText('half a thought');
      await sms.drafts.save(thread);
      await ask(tester);
      await tester.tapText('Cancel');
      expect(bench.android.ops, isEmpty);
      expect(find.text('the messages'), findsOneWidget);

      bench.messages.addThread(8, [jan], snippet: 'Hi');
      await ask(tester);
      await tester.tapText('Delete');
      expect(bench.android.ops.map((op) => (op.type, op.uri)), [
        ('delete', 'content://mms-sms/conversations/$thread'),
      ]);
      expect(bench.sms.log, contains('clearNotification $thread'));
      expect(sms.drafts.of(thread).isEmpty, isTrue);
      expect(bench.sms.stored, isEmpty);
      expect(sms.inbox.threads.single.id, 8);
      expect(find.text('the messages'), findsNothing);
      expect(find.text('go'), findsOneWidget);
    });

    testWidgets('that fails says so and stays', (tester) async {
      bench.android.failing.add('batch');
      await bar(tester, [anna]);
      await ask(tester);
      await tester.tapText('Delete');
      expect(
        find.text('Could not delete the conversation. batch failed'),
        findsOneWidget,
      );
      expect(find.text('the messages'), findsOneWidget);
    });

    testWidgets('closes only its page when the user went back first', (
      tester,
    ) async {
      await bar(tester, [anna]);
      await ask(tester);
      final slow = Completer<void>();
      bench.android.waitFor['query'] = slow.future;
      await tester.tapText('Delete');
      await tester.pageBack();
      await tester.pump();
      slow.complete();
      await tester.pumpAndSettle();
      expect(find.text('go'), findsOneWidget);
    });

    testWidgets('is only for the default messages app', (tester) async {
      bench.sms.isRole = false;
      final sms = await bar(tester, [anna, jan]);
      expect(find.byTooltip('More'), findsNothing); // It would be empty.
      await sms.becomeDefault();
      await tester.pumpAndSettle();
      await ask(tester);
    });
  });

  for (final look in Look.values) {
    testWidgets('all of it fits: ${look.name}', (tester) async {
      const long = 'Konstantynopolitańska Spółdzielnia Mieszkaniowa Centrum';
      bench.android.tables[contactsUri]!.first['display_name'] = long;
      await bar(tester, [anna], look: look);
      final title = find.byType(PeopleTitle);
      final tooltip = find.descendant(
        of: title,
        matching: find.byType(Tooltip),
      );
      expect(tester.widget<Tooltip>(tooltip).message, long);
      for (final target in [
        title,
        for (final tip in ['Back', 'Call', 'More'])
          find.ancestor(
            of: find.byTooltip(tip),
            matching: find.byType(IconButton),
          ),
      ]) {
        expect(target.hitTestable(), findsOneWidget);
        expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
      }
      await tester.tapTip('More');
      await tester.tapText('Delete conversation');
      await tester.tapText('Delete');
      expect(find.text('go'), findsOneWidget);
    });

    testWidgets('a large group fits: ${look.name}', (tester) async {
      final numbers = [for (var i = 10; i < 40; i++) '+486001000$i'];
      await bar(tester, numbers, look: look);
      await tester.tap(find.byType(PeopleTitle));
      await tester.pumpAndSettle();
      await tester.tapText(numbers.last);
      await tester.tapText('Copy');
    });
  }
}
