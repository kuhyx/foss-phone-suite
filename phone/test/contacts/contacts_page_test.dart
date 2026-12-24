import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/contacts/blocked_page.dart';
import 'package:suite_phone/contacts/contact_page.dart';
import 'package:suite_phone/contacts/contact_store.dart';
import 'package:suite_phone/contacts/contacts_page.dart';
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
      ..files['content://thumb/1'] = pixel
      ..granted.addAll([readContacts, writeContacts]);
  });

  Future<Services> page(WidgetTester tester) =>
      tester.open(android, (services) => ContactsPage(services: services));

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pumpAndSettle();
  }

  testWidgets('says why it needs the permission, and shows the list after', (
    tester,
  ) async {
    android
      ..granted.clear()
      ..grantsRequests = false;
    await page(tester);
    expect(
      find.text('To show and edit them, Phone needs access to your contacts.'),
      findsOneWidget,
    );
    await tester.tapText('Allow');
    expect(find.text('Open settings'), findsOneWidget);
    android.grantsRequests = true;
    await tester.tapText('Allow');
    expect(find.text('Łukasz'), findsOneWidget);
  });

  testWidgets('lists favourites again on top', (tester) async {
    await page(tester);
    expect(find.text('Anna Nowak'), findsNWidgets(2));
    expect(find.byIcon(Icons.star), findsOneWidget);
    expect(find.text('Łukasz'), findsOneWidget);
  });

  testWidgets('finds by plain letters and by number', (tester) async {
    await page(tester);
    await search(tester, 'lukasz');
    expect(find.text('Łukasz'), findsOneWidget);
    expect(find.text('Anna Nowak'), findsNothing);
    await search(tester, '600100');
    expect(find.text('Anna Nowak'), findsOneWidget);
    expect(find.text('Łukasz'), findsNothing);
  });

  testWidgets('finds in spite of a slip, and is never empty', (tester) async {
    await page(tester);
    await search(tester, 'lukadz');
    expect(find.text('Łukasz'), findsOneWidget);
    expect(find.text('Anna Nowak'), findsNothing);
    await search(tester, '600200');
    expect(find.text('Anna Nowak'), findsOneWidget);
    await search(tester, 'zzzzz');
    expect(find.byType(ListTile), findsOneWidget);
  });

  testWidgets('says how to add the first contact', (tester) async {
    android.tables.clear();
    await page(tester);
    expect(find.text('No contacts yet'), findsOneWidget);
    expect(
      find.text('Add one with +, or import a .vcf file from the menu.'),
      findsOneWidget,
    );
  });

  testWidgets('waits for a long list', (tester) async {
    await tester.open(
      android,
      (services) => ContactsPage(services: services),
      settle: false,
    );
    await tester.pumpAndSettle();
    expect(find.text('Łukasz'), findsOneWidget);
  });

  testWidgets('says what to do when the contacts cannot be read', (
    tester,
  ) async {
    android.failing.add('query');
    final services = await page(tester);
    expect(find.text('Contacts could not be read'), findsOneWidget);
    expect(
      find.text('query failed Open the app again to retry.'),
      findsOneWidget,
    );
    android.failing.clear();
    await services.directory.reload(); // What opening the app again does.
    await tester.pumpAndSettle();
    expect(find.text('Łukasz'), findsOneWidget);
  });

  testWidgets('a contact without a name can still be opened', (tester) async {
    android.tables[contactsUri]!.last['display_name'] = null;
    await page(tester);
    await tester.tapText('(No name)');
    expect(find.byType(ContactPage), findsOneWidget);
  });

  testWidgets('shows a changed photo, whose address stays the same', (
    tester,
  ) async {
    final services = await page(tester);
    Uint8List shown() {
      final image = tester
          .widget<CircleAvatar>(find.byType(CircleAvatar).first)
          .foregroundImage;
      return (image! as MemoryImage).bytes;
    }

    expect(shown(), same(pixel));
    final other = Uint8List.fromList(pixel);
    android.files['content://thumb/1'] = other;
    await services.directory.reload();
    await tester.pumpAndSettle();
    expect(shown(), same(other));
  });

  testWidgets('opens a contact, a new one and the blocked numbers', (
    tester,
  ) async {
    await page(tester);
    await tester.tapText('Łukasz');
    expect(find.byType(ContactPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tapTip('New contact');
    expect(find.byType(EditPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tapTip('More');
    await tester.tapText('Blocked numbers');
    expect(find.byType(BlockedPage), findsOneWidget);
  });

  testWidgets('imports and exports from the menu', (tester) async {
    await page(tester);
    await tester.tapTip('More');
    await tester.tapText('Import .vcf');
    expect(android.log.last, 'openDocument');
    android.files[ContactStore(android)
        .multiVcardUri(['k1', 'k2'])] = Uint8List(
      1,
    );
    await tester.tapTip('More');
    await tester.tapText('Export all');
    expect(android.log.last, 'saveDocument contacts.vcf');
  });
}
