import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/features.dart';
import 'package:suite_phone/app/home_page.dart';
import 'package:suite_phone/calls/call_log_page.dart';
import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/calls/call_screen.dart';
import 'package:suite_phone/calls/call_state.dart';
import 'package:suite_phone/calls/dial_pad_page.dart';
import 'package:suite_phone/calls/history_page.dart';
import 'package:suite_phone/contacts/letter_list.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

const _longName = 'Maria Aleksandra Brzęczyszczykiewicz-Konstantynopolitańska';

/// Every page fits every way to hold and set up the phone: nothing overflows
/// (that fails a test by itself) and what the page is for can be reached.
void main() {
  for (final look in Look.values) {
    group(look.name, () {
      late FakeAndroid android;

      setUp(
        () => android = FakeAndroid()
          ..sampleContacts()
          ..sampleCalls()
          ..granted.add('android.permission.READ_CONTACTS'),
      );

      Future<void> reach(WidgetTester tester, Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        expect(finder.hitTestable(), findsOneWidget);
      }

      Future<void> showCalls(WidgetTester tester, List<Call> calls) async {
        android.state = CallsState(calls: calls);
        await tester.open(
          android,
          (services) => CallScreen(services: services),
          look: look,
          messaging: Messaging(
            write: writeInSystemSmsApp,
            declineWithText: (_, _, _, {required decline}) async {},
          ),
        );
      }

      testWidgets('home with its questions', (tester) async {
        await tester.open(
          android,
          (services) => HomePage(services: services),
          look: look,
        );
        await reach(tester, find.text('Set as default'));
        await reach(tester, find.text('Allow'));
        await reach(tester, find.text('Contacts'));
      });

      testWidgets('the question about strangers and its switch', (
        tester,
      ) async {
        android.granted.addAll([readCallLog, writeCallLog]);
        await tester.open(
          android,
          (services) => CallLogPage(services: services),
          look: look,
        );
        await reach(tester, find.text('Turn on'));
        await tester.tapText('No');
        await tester.tapText('Spam');
        await reach(tester, find.text('Look up strangers'));
        await tester.drag(
          find.text('Look up strangers'),
          const Offset(0, -100),
        );
        await tester.pumpAndSettle();
        await reach(tester, find.text('No spam'));
      });

      testWidgets('home with the call log', (tester) async {
        android.lists['lookup'] = ['off'];
        android
          ..isDialer = true
          ..granted.addAll([readCallLog, writeCallLog]);
        await tester.open(
          android,
          (services) => HomePage(services: services),
          look: look,
        );
        await reach(tester, find.byTooltip('Dial pad'));
        await reach(tester, find.byTooltip('Call 600'));
      });

      testWidgets('home without a call log to show', (tester) async {
        android
          ..isDialer = true
          ..granted.addAll([readCallLog, writeCallLog])
          ..tables.clear();
        await tester.open(
          android,
          (services) => HomePage(services: services),
          look: look,
        );
        await reach(tester, find.text('Open the dial pad to make one.'));
        android.failing.add('query');
        await tester.leaveAndReturn();
        await reach(tester, find.textContaining('Open the app again'));
      });

      testWidgets('contacts while the keyboard is open', (tester) async {
        android
          ..isDialer = true
          ..granted.add('android.permission.WRITE_CONTACTS');
        await tester.open(
          android,
          (services) => HomePage(services: services),
          look: look,
        );
        await tester.tapText('Contacts');
        final keyboard = look.size.height > 500 ? 300.0 : 200.0;
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await tester.pumpAndSettle();
        // The list ends at the keyboard, not further up.
        expect(
          tester.getRect(find.byType(LetterList)).bottom,
          look.size.height - keyboard,
        );
        await reach(tester, find.byType(TextField));
        await tester.enterText(find.byType(TextField), 'nowak');
        await tester.pumpAndSettle();
        final row = find.ancestor(
          of: find.text('Anna Nowak').hitTestable(),
          matching: find.byType(ListTile),
        );
        // The whole row, and with it the finger's target, is free.
        expect(
          tester.getRect(row).bottom,
          lessThanOrEqualTo(look.size.height - keyboard),
        );
      });

      testWidgets('dial pad', (tester) async {
        await tester.open(
          android,
          (services) => DialPadPage(services: services, number: '600'),
          look: look,
        );
        await reach(tester, find.text('Anna Nowak'));
        for (final key in ['1', '#']) {
          await reach(tester, find.text(key));
        }
        await reach(tester, find.byTooltip('Call'));
      });

      testWidgets('history', (tester) async {
        await tester.open(
          android,
          (services) => HistoryPage(
            services: services,
            group: CallGroup([
              LoggedCall(
                id: 1,
                number: '+48 700 111 222',
                cachedName: _longName,
                kind: CallKind.incoming,
                at: DateTime(2025, 12, 21, 9),
                length: const Duration(hours: 1),
              ),
            ]),
          ),
          look: look,
        );
        for (final action in ['Call', 'Message', 'Add contact', 'Block']) {
          await reach(tester, find.text(action));
        }
        await reach(tester, find.byTooltip('Delete this call'));
      });

      testWidgets('ringing', (tester) async {
        await showCalls(tester, const [
          Call(id: 'a', status: CallStatus.active, number: '700'),
          Call(
            id: 'r',
            status: CallStatus.ringing,
            warning:
                'Suspected spam · 10 of 10 ratings on odebractelefon.pl are '
                'bad, mostly "Telemarketer".',
            number: '+48 700 111 222',
            name: _longName,
          ),
        ]);
        await reach(tester, find.text(_longName));
        await reach(tester, find.byTooltip('Decline'));
        await reach(tester, find.byTooltip('Hold and answer'));
        await reach(tester, find.text('Decline with a text'));
      });

      testWidgets('two running calls and the keypad', (tester) async {
        await showCalls(tester, [
          Call(
            id: 'a',
            status: CallStatus.active,
            number: '+48 700 111 222',
            name: _longName,
            connectedAt: DateTime.now().subtract(const Duration(hours: 1)),
            canMerge: true,
            postDial: '42#',
          ),
          const Call(id: 'h', status: CallStatus.holding, number: '700'),
        ]);
        for (final button in ['Mute', 'Merge', 'End call']) {
          await reach(tester, find.byTooltip(button));
        }
        await reach(tester, find.text('Send'));
        await tester.tapTip('Keypad');
        await reach(tester, find.text('5'));
        await reach(tester, find.byTooltip('End call'));
      });
    });
  }
}
