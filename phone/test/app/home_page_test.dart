import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/access.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/app/features.dart';
import 'package:suite_phone/app/home_page.dart';
import 'package:suite_phone/calls/dial_pad_page.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

const _contacts = [
  'android.permission.READ_CONTACTS',
  'android.permission.WRITE_CONTACTS',
];

void main() {
  late FakeAndroid android;

  setUp(() => android = FakeAndroid());

  Future<void> show(WidgetTester tester, {Messaging messaging = messaging}) =>
      tester.open(
        android,
        (services) => HomePage(services: services),
        messaging: messaging,
      );

  Future<void> launch(WidgetTester tester, Launch launch) async {
    android.launchController.add(launch);
    await tester.pumpAndSettle();
  }

  int tab(WidgetTester tester) =>
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  final offer = find.text('Default');

  group('the offer to become the default phone app', () {
    testWidgets('leads to the role and the notifications', (tester) async {
      await show(tester);
      expect(offer, findsOneWidget);
      await tester.tapText('Default');
      expect(
        android.log,
        containsAllInOrder([
          'requestDefaultDialer',
          'requestPermissions android.permission.POST_NOTIFICATIONS',
        ]),
      );
      expect(offer, findsNothing);
    });

    testWidgets('makes room while the keyboard is open', (tester) async {
      // The search field is there once the contacts may be read.
      android.granted.addAll(_contacts);
      await show(tester);
      await tester.tapText('Contacts');
      await tester.showKeyboard(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(offer, findsNothing);
      tester.testTextInput.enterText('Ann');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Ann'), findsOneWidget);
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(offer, findsOneWidget);
      expect(find.widgetWithText(TextField, 'Ann'), findsOneWidget);
    });

    testWidgets('stays when the user picks another app', (tester) async {
      android.acceptsRole = false;
      await show(tester);
      await tester.tapText('Default');
      expect(offer, findsOneWidget);
      expect(android.log.join(), isNot(contains('POST_NOTIFICATIONS')));
    });

    testWidgets('never returns after "Not now"', (tester) async {
      await show(tester);
      await tester.tapText('Later');
      expect(offer, findsNothing);
      await tester.leaveAndReturn();
      expect(offer, findsNothing);
      await tester.pumpWidget(const SizedBox());
      await show(tester);
      expect(offer, findsNothing);
    });

    testWidgets('goes when the role was given in the settings', (tester) async {
      await show(tester);
      android.isDialer = true;
      await tester.leaveAndReturn();
      expect(offer, findsNothing);
    });
  });

  testWidgets('switches between calls and contacts', (tester) async {
    await show(tester);
    // The tab is named Calls too, so look for the page.
    final callLog = find.widgetWithText(PermissionGate, 'Calls');
    expect(callLog, findsOneWidget);
    expect(find.text('Messages'), findsNothing);
    await tester.tapText('Contacts');
    expect(tab(tester), 1);
    expect(callLog, findsNothing);
  });

  testWidgets('has a messages tab once there is one', (tester) async {
    await show(
      tester,
      messaging: Messaging(
        write: writeInSystemSmsApp,
        tab: (_, _) => const Text('All messages'),
      ),
    );
    expect(find.text('All messages'), findsNothing);
    await tester.tapText('Messages');
    expect(find.text('All messages'), findsOneWidget);
  });

  testWidgets('messages can bring their tab to the front', (tester) async {
    late VoidCallback showMessages;
    await show(
      tester,
      messaging: Messaging(
        write: writeInSystemSmsApp,
        tab: (_, show) {
          showMessages = show;
          return const Text('All messages');
        },
      ),
    );
    showMessages();
    await tester.pump();
    expect(find.text('All messages'), findsOneWidget);
  });

  group('another app', () {
    testWidgets('opens the dial pad with a number, not calling it', (
      tester,
    ) async {
      android.launch = const Launch(
        action: 'android.intent.action.VIEW',
        data: 'tel:+48%20600%23',
      );
      await show(tester);
      expect(find.byType(DialPadPage), findsOneWidget);
      expect(find.text('+48 600#'), findsOneWidget);
      expect(android.log.join(), isNot(contains('placeCall')));
    });

    testWidgets('opens an empty dial pad', (tester) async {
      await show(tester);
      await launch(tester, const Launch(action: 'android.intent.action.DIAL'));
      expect(find.byType(DialPadPage), findsOneWidget);
      expect(find.text('Number'), findsOneWidget);
    });

    testWidgets('hands over a broken number', (tester) async {
      await show(tester);
      await launch(
        tester,
        const Launch(action: 'android.intent.action.DIAL', data: 'tel:100%'),
      );
      expect(find.text('100%'), findsOneWidget);
    });

    testWidgets('hands over a contact file', (tester) async {
      android
        ..sampleContacts()
        ..tables.remove('content://com.android.contacts/settings')
        ..granted.addAll(_contacts)
        ..files['content://file/1'] = utf8.encode('nothing in here');
      await show(tester);
      await launch(
        tester,
        const Launch(
          action: 'android.intent.action.VIEW',
          data: 'content://file/1',
          type: 'text/x-vcard',
        ),
      );
      expect(tab(tester), 1);
      expect(find.text('✕ .vcf'), findsOneWidget);
    });

    testWidgets('opens nothing it does not know', (tester) async {
      await show(tester);
      await launch(
        tester,
        const Launch(action: 'android.intent.action.VIEW', type: 'image/png'),
      );
      expect(tab(tester), 0);
      expect(find.byType(HomePage), findsOneWidget);
    });
  });

  testWidgets('the missed call notice leads to the call log', (tester) async {
    await show(tester);
    await tester.tapText('Contacts');
    await launch(tester, const Launch(action: 'android.intent.action.DIAL'));
    await launch(tester, const Launch(action: 'com.kuhy.phone.CALL_LOG'));
    expect(find.byType(DialPadPage), findsNothing);
    expect(tab(tester), 0);
  });
}
