// WCAG 2.2 level AAA on every page of the app, and each of its states.
import 'package:design_system/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/home_page.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/calls/call_log_page.dart';
import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/calls/call_screen.dart';
import 'package:suite_phone/calls/call_state.dart';
import 'package:suite_phone/calls/dial_pad_page.dart';
import 'package:suite_phone/calls/history_page.dart';
import 'package:suite_phone/contacts/blocked_page.dart';
import 'package:suite_phone/contacts/blocked_store.dart';
import 'package:suite_phone/contacts/contact_page.dart';
import 'package:suite_phone/contacts/contacts_page.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/contacts/edit_page.dart';
import 'package:suite_phone/sms/conversation_page.dart';
import 'package:suite_phone/sms/new_message_page.dart';
import 'package:suite_phone/sms/settings_page.dart';

import '../sms/support/bench.dart';
import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

typedef Page = Widget Function(Services services);

const _name = 'Maria Aleksandra Brzęczyszczykiewicz-Konstantynopolitańska';

void main() {
  FakeAndroid full() => FakeAndroid()
    ..sampleContacts()
    ..sampleCalls()
    ..isDialer = true
    ..tables[blockedUri] = [
      {'_id': 3, 'original_number': '700 800 900'},
    ]
    ..granted.addAll([readContacts, writeContacts, readCallLog, writeCallLog]);

  Future<void> check(
    WidgetTester tester,
    FakeAndroid android,
    Page page,
  ) async {
    // The same page again would keep its old state.
    await tester.pumpWidget(const SizedBox());
    await tester.open(android, page);
    await expectWcagAaa(tester);
  }

  testWidgets('home with its questions', (tester) async {
    await check(
      tester,
      FakeAndroid()..sampleContacts(),
      (s) => HomePage(services: s),
    );
  });

  testWidgets('home with calls and contacts', (tester) async {
    await tester.open(full(), (s) => HomePage(services: s));
    await expectWcagAaa(tester);
    await tester.tapText('Contacts');
    await expectWcagAaa(tester);
  });

  testWidgets('the question about strangers', (tester) async {
    final android = full();
    await check(tester, android, (s) => CallLogPage(services: s));
    await tester.tapText('No');
    await expectWcagAaa(tester);
    await tester.tapText('Spam');
    await expectWcagAaa(tester);
  });

  testWidgets('the dial pad', (tester) async {
    await check(tester, full(), (s) => DialPadPage(services: s, number: '600'));
  });

  testWidgets('a history and its question', (tester) async {
    await check(
      tester,
      full(),
      (s) => HistoryPage(
        services: s,
        group: CallGroup([
          LoggedCall(
            id: 1,
            number: '+48 700 111 222',
            cachedName: _name,
            kind: CallKind.incoming,
            at: DateTime(2025, 12, 21, 9),
            length: const Duration(hours: 1),
          ),
        ]),
      ),
    );
    await tester.tapOn(find.widgetWithIcon(IconButton, Icons.delete_sweep));
    await expectWcagAaa(tester);
  });

  testWidgets('a ringing call', (tester) async {
    final android = full()
      ..state = const CallsState(
        calls: [
          Call(id: 'a', status: CallStatus.active, number: '700'),
          Call(
            id: 'r',
            status: CallStatus.ringing,
            warning: 'Spam? · 👎 10/10 "Telemarketer"',
            number: '+48 700 111 222',
            name: _name,
          ),
        ],
      );
    await check(tester, android, (s) => CallScreen(services: s));
  });

  testWidgets('a running call and its keypad', (tester) async {
    final android = full()
      ..state = CallsState(
        calls: [
          Call(
            id: 'a',
            status: CallStatus.active,
            number: '+48 700 111 222',
            name: _name,
            connectedAt: DateTime.now().subtract(const Duration(hours: 1)),
            canMerge: true,
            postDial: '42#',
          ),
          const Call(id: 'h', status: CallStatus.holding, number: '700'),
        ],
      );
    await check(tester, android, (s) => CallScreen(services: s));
    await tester.tapTip('Keypad');
    await expectWcagAaa(tester);
  });

  testWidgets('contacts: the list and its states', (tester) async {
    await check(tester, full(), (s) => ContactsPage(services: s));
    await check(
      tester,
      full()..tables.clear(),
      (s) => ContactsPage(services: s),
    );
    await check(
      tester,
      full()..failing.add('query'),
      (s) => ContactsPage(services: s),
    );
    await check(
      tester,
      full()..granted.clear(),
      (s) => ContactsPage(services: s),
    );
  });

  testWidgets('a contact, found and lost', (tester) async {
    await check(tester, full(), (s) => ContactPage(services: s, id: 1));
    await check(
      tester,
      full()..failing.add('query'),
      (s) => ContactPage(services: s, id: 1),
    );
  });

  testWidgets('a new contact', (tester) async {
    await check(tester, full(), (s) => EditPage(services: s));
  });

  testWidgets('the block list, its dialog and states', (tester) async {
    await check(tester, full(), (s) => BlockedPage(services: s));
    await tester.tapTip('Block');
    await expectWcagAaa(tester);
    await check(
      tester,
      full()..tables.clear(),
      (s) => BlockedPage(services: s),
    );
    await check(
      tester,
      full()..isDialer = false,
      (s) => BlockedPage(services: s),
    );
  });

  // Only the SMS app may delete, so only there a long press selects.
  Bench bench({bool isDefault = false}) {
    final bench = Bench(isDefault: isDefault);
    bench.messages
      ..addThread(7, [_name], snippet: 'A long message ' * 20, unread: true)
      ..addThread(8, [jan, anna], snippet: 'Hi')
      ..addSms(7, 'A long message https://example.com', from: _name)
      ..addSms(7, 'Unsent', from: _name, type: 5);
    return bench;
  }

  testWidgets('conversations and their actions', (tester) async {
    await tester.openInbox(bench(isDefault: true));
    await expectWcagAaa(tester);
    await tester.longPress(find.text(_name));
    await tester.pumpAndSettle();
    await expectWcagAaa(tester);
    await tester.tapTip('More');
    await expectWcagAaa(tester);
  });

  testWidgets('no conversations, and no access', (tester) async {
    await tester.openInbox(Bench(isDefault: false));
    await expectWcagAaa(tester);
    await tester.openInbox(Bench(isDefault: false, canRead: false));
    await expectWcagAaa(tester);
  });

  testWidgets('the message settings and the new answer', (tester) async {
    await tester.openSms(
      Bench(isDefault: false),
      (sms) => SmsSettingsPage(sms: sms),
    );
    await expectWcagAaa(tester);
    await tester.scrollUntilVisible(find.byTooltip('Add'), 100);
    await tester.tapTip('Add');
    await expectWcagAaa(tester);
  });

  testWidgets('a conversation and a message menu', (tester) async {
    await tester.openSms(
      bench(),
      (sms) => ConversationPage(sms: sms, threadId: 7, numbers: const [anna]),
    );
    await expectWcagAaa(tester);
    await tester.longPress(find.text('Unsent'));
    await tester.pumpAndSettle();
    await expectWcagAaa(tester);
  });

  testWidgets('a new message', (tester) async {
    await tester.openSms(bench(), (sms) => NewMessagePage(sms: sms));
    await expectWcagAaa(tester);
  });
}
