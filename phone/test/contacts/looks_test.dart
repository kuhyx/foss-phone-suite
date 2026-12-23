import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/contacts/blocked_page.dart';
import 'package:suite_phone/contacts/blocked_store.dart';
import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/contact_page.dart';
import 'package:suite_phone/contacts/contacts_page.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/contacts/edit_page.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

typedef Page = Widget Function(Services services);

/// Overflowing text or controls fail these tests by themselves.
void main() {
  FakeAndroid full() => FakeAndroid()
    ..sampleContacts()
    ..isDialer = true
    ..tables[blockedUri] = [
      {'_id': 3, 'original_number': '700 800 900'},
    ]
    ..granted.addAll([readContacts, writeContacts]);

  Widget list(Services services) => ContactsPage(services: services);
  Widget contact(Services services) => ContactPage(services: services, id: 1);
  Widget blocked(Services services) => BlockedPage(services: services);

  for (final look in Look.values) {
    /// Opens [page] and reaches each text of [reach], scrolling if needed.
    void fits(
      String name,
      FakeAndroid Function() android,
      Page page,
      List<String> reach,
    ) => testWidgets('$name fits in ${look.name}', (tester) async {
      await tester.open(android(), page, look: look);
      final dark = look.brightness == Brightness.dark;
      final context = tester.element(find.byType(Scaffold).first);
      expect(Theme.of(context).brightness == Brightness.dark, dark);
      for (final text in reach) {
        // The label of a field lets touches through to the field.
        final field = find.widgetWithText(TextField, text);
        final target = field.evaluate().isEmpty ? find.text(text) : field;
        await tester.ensureVisible(target.first);
        await tester.pumpAndSettle();
        expect(target.hitTestable(), findsWidgets, reason: text);
      }
    });

    fits('the list', full, list, ['Anna Nowak']);
    fits('the empty list', () => full()..tables.clear(), list, [
      'No contacts yet',
    ]);
    fits('the unread list', () => full()..failing.add('query'), list, [
      'Contacts could not be read',
    ]);
    fits('the list without permission', () => full()..granted.clear(), list, [
      'Allow',
    ]);
    fits('a contact', full, contact, ['Anna Nowak', '600 100 200']);
    fits('a lost contact', () => full()..failing.add('query'), contact, [
      'Contact not available',
    ]);
    fits('the block list', full, blocked, ['700 800 900']);
    fits('the empty block list', () => full()..tables.clear(), blocked, [
      'Nothing blocked',
    ]);
    fits('the unread block list', () => full()..failing.add('query'), blocked, [
      'The list could not be read',
    ]);
    fits('the block list of a guest', () => full()..isDialer = false, blocked, [
      'Set as default',
    ]);
    fits('a new contact', full, (s) => EditPage(services: s), [
      'Save to',
      'Note',
    ]);
    fits(
      'an edited contact',
      full,
      (s) => EditPage(
        services: s,
        contact: const Contact(
          id: 1,
          rawId: 10,
          given: 'Anna',
          phones: [Field('600 100 200', id: 1, type: 2)],
          emails: [
            Field('a@example.com', id: 2, type: 0, label: 'The university'),
          ],
        ),
      ),
      ['Anna', '600 100 200', 'The university', 'Add address', 'Note'],
    );
  }

  /// The keyboard of a phone held sideways leaves a strip of the page.
  Future<void> type(WidgetTester tester, String text) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), text);
    await tester.pumpAndSettle();
  }

  testWidgets('a search without results fits above the keyboard', (
    tester,
  ) async {
    await tester.open(full(), list, look: Look.landscape);
    await type(tester, 'nobody');
    final advice = find.text('Try part of a name or number.');
    await tester.ensureVisible(advice);
    await tester.pumpAndSettle();
    expect(advice.hitTestable(), findsOneWidget);
  });

  testWidgets('a number can be blocked above the keyboard', (tester) async {
    final android = full()..tables.clear();
    await tester.open(android, blocked, look: Look.landscape);
    await tester.tapTip('Block a number');
    await type(tester, '700');
    expect(find.text('700').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();
    expect(android.ops.single.values, {'original_number': '700'});
  });
}
