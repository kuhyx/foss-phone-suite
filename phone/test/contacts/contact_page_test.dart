import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/contact_page.dart';
import 'package:suite_phone/contacts/contact_store.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/contacts/edit_page.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

void main() {
  late FakeAndroid android;

  setUp(() {
    android = FakeAndroid()
      ..sampleContacts()
      ..isDialer = true
      ..granted.addAll([readContacts, writeContacts])
      ..granted.add('android.permission.CALL_PHONE')
      ..granted.add('android.permission.READ_PHONE_STATE');
  });

  Future<void> page(WidgetTester tester, {int id = 1}) => tester.open(
    android,
    (services) => ContactPage(services: services, id: id),
  );

  /// Opened from another screen, so that there is one to go back to.
  Future<void> pushed(WidgetTester tester) async {
    await tester.openAction(
      android,
      (context, services) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ContactPage(services: services, id: 1),
        ),
      ),
    );
    await tester.tapText('go');
  }

  void addRow(int id, FieldKind kind, String value) =>
      android.tables[dataUri]!.add({
        '_id': id,
        'raw_contact_id': 10,
        'mimetype': kind.mimeType,
        'data1': value,
        'data2': 1,
      });

  testWidgets('shows everything stored about a contact', (tester) async {
    await page(tester);
    for (final text in [
      'Anna Nowak',
      '600 100 200',
      'Mobile',
      'a@example.com',
      'Uni',
      'Main 1',
      '1990-05-31',
      'Birthday',
      'ACME',
      'Company',
      'Hi',
      'Note',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  testWidgets('a number two apps know is listed once, others all', (
    tester,
  ) async {
    addRow(110, FieldKind.phone, '22 555 66 77');
    await page(tester);
    // WhatsApp knows it as +48600100200.
    expect(find.byIcon(Icons.phone), findsNWidgets(2));
    expect(find.text('22 555 66 77'), findsOneWidget);
  });

  testWidgets('emails that differ only by a dash are both shown', (
    tester,
  ) async {
    addRow(110, FieldKind.email, 'anna-nowak@example.com');
    addRow(111, FieldKind.email, 'annanowak@example.com');
    addRow(112, FieldKind.email, 'AnnaNowak@example.com ');
    await page(tester);
    expect(find.text('anna-nowak@example.com'), findsOneWidget);
    expect(find.text('annanowak@example.com'), findsOneWidget);
    expect(find.byIcon(Icons.email), findsNWidgets(3));
  });

  testWidgets('calls and writes to a number, mails and finds the place', (
    tester,
  ) async {
    await page(tester);
    android.log.clear();
    await tester.tapText('600 100 200');
    expect(android.log, contains(startsWith('placeCall 600 100 200')));
    await tester.tapTip('Message 600 100 200');
    await tester.tapText('a@example.com');
    await tester.tapText('Main 1');
    expect(android.log.where((line) => line.startsWith('openUri')), [
      'openUri sms:600%20100%20200',
      'openUri mailto:a@example.com',
      'openUri geo:0,0?q=Main%201',
    ]);
  });

  testWidgets('says so when no app can open an address', (tester) async {
    android.failing.add('openUri');
    await page(tester);
    await tester.tapText('Main 1');
    expect(find.text('✕ Open: openUri failed'), findsOneWidget);
  });

  testWidgets('a long press on a number offers to block it', (tester) async {
    await page(tester);
    await tester.longPress(find.text('600 100 200'));
    await tester.pumpAndSettle();
    expect(find.text('Block 600 100 200?'), findsOneWidget);
  });

  testWidgets('stars and unstars', (tester) async {
    await page(tester);
    android.tables[contactsUri]!.first['starred'] = 0;
    await tester.tapTip('Unfavourite');
    expect(android.ops.single.values, {'starred': 0});
    android.tables[contactsUri]!.first['starred'] = 1;
    await tester.tapTip('Favourite');
    expect(android.ops.last.values, {'starred': 1});
    expect(find.byTooltip('Unfavourite'), findsOneWidget);
  });

  testWidgets('says so when the favourite cannot be changed', (tester) async {
    android.failing.add('batch');
    await page(tester);
    await tester.tapTip('Unfavourite');
    expect(find.text('✕ Favourite: batch failed'), findsOneWidget);
    expect(find.byTooltip('Unfavourite'), findsOneWidget);
  });

  testWidgets('shares the contact card', (tester) async {
    await page(tester);
    await tester.tapTip('Share');
    expect(android.log.last, 'share $contactsUri/as_vcard/k1');
  });

  testWidgets('shows what was edited', (tester) async {
    await page(tester);
    await tester.tapTip('Edit');
    expect(find.byType(EditPage), findsOneWidget);
    await tester.enterText(find.bySemanticsLabel('Company'), 'Initech');
    await tester.tapTip('Save');
    expect(find.byType(EditPage), findsNothing);
    expect(android.ops.single.uri, '$dataUri/106');
    android.tables[dataUri]!.firstWhere((r) => r['_id'] == 106)['data1'] =
        'Initech';
    await tester.tapTip('Edit');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Initech'), findsOneWidget);
  });

  testWidgets('a contact of another app cannot be edited', (tester) async {
    android.readOnly = ['com.google', 'com.whatsapp'];
    await page(tester);
    expect(find.text('Anna Nowak'), findsOneWidget);
    expect(find.byTooltip('Edit'), findsNothing);
  });

  group('deleting', () {
    testWidgets('asks, deletes the contact and goes back', (tester) async {
      await pushed(tester);
      await tester.tapTip('Delete');
      expect(find.text('Delete?'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Anna Nowak'),
        ),
        findsOneWidget,
      );
      await tester.tapText('Cancel');
      expect(android.batches, isEmpty);
      await tester.tapTip('Delete');
      await tester.tapText('Delete');
      expect(android.ops.single.uri, '$contactsUri/lookup/k1/1');
      expect(find.byType(ContactPage), findsNothing);
    });

    testWidgets('stays and says so when it fails', (tester) async {
      android.failing.add('batch');
      await pushed(tester);
      await tester.tapTip('Delete');
      await tester.tapText('Delete');
      expect(find.text('✕ Delete: batch failed'), findsOneWidget);
      expect(find.text('Anna Nowak'), findsOneWidget);
    });

    testWidgets('a contact without a name is still called something', (
      tester,
    ) async {
      android.tables[contactsUri]!.first['display_name'] = null;
      await page(tester);
      expect(find.text('Unnamed'), findsOneWidget);
      await tester.tapTip('Delete');
      expect(find.text('Delete?'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Contact'),
        ),
        findsOneWidget,
      );
    });
  });

  group('without the contact', () {
    testWidgets('waits while it loads', (tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.open(
        android,
        (services) => ContactPage(services: services, id: 1),
        settle: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('Anna Nowak'), findsOneWidget);
    });

    testWidgets('says that it was deleted', (tester) async {
      await page(tester, id: 99);
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.textContaining('Go back'), findsNothing);
      expect(find.byTooltip('Delete'), findsNothing);
    });

    testWidgets('says what to do when it cannot be read', (tester) async {
      android.failing.add('query');
      await page(tester);
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.text('query failed'), findsOneWidget);
    });
  });
}
