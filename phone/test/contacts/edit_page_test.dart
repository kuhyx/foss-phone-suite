import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/contacts/contact.dart';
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
      ..readOnly = ['com.whatsapp']
      ..granted.addAll([readContacts, writeContacts]);
  });

  /// Opens the page from another one: for contact [id], or a new contact.
  Future<void> edit(WidgetTester tester, {int? id, String number = ''}) async {
    final contact = id == null ? null : await ContactStore(android).read(id);
    await tester.openAction(
      android,
      (context, services) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              EditPage(services: services, contact: contact, number: number),
        ),
      ),
    );
    await tester.tapText('go');
    android.log.clear();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.ensureVisible(field(label).first);
    await tester.enterText(field(label).first, text);
    await tester.pumpAndSettle();
  }

  group('a new contact', () {
    testWidgets('is saved with all its fields to the first account', (
      tester,
    ) async {
      await edit(tester);
      await type(tester, 'First name', ' Jan ');
      await type(tester, 'Middle name', 'M');
      await type(tester, 'Last name', 'Kos');
      await type(tester, 'Company', 'ACME');
      await type(tester, 'Phone', '600');
      await tester.tapText('Add email');
      await type(tester, 'Email', 'j@example.com');
      await tester.tapText('Add address');
      await type(tester, 'Address', 'Main 1');
      await type(tester, 'Birthday (YYYY-MM-DD)', '1990-05-31');
      await type(tester, 'Note', 'Hi');
      await tester.tapTip('Save');
      expect(find.byType(EditPage), findsNothing);
      final ops = android.ops;
      expect(ops.first.values['account_type'], 'com.google');
      expect(ops[1].values, containsPair('data2', 'Jan'));
      expect(ops[1].values, containsPair('data5', 'M'));
      expect(ops[1].values, containsPair('data3', 'Kos'));
      expect(ops.skip(2).map((op) => op.values['data1']), [
        '600',
        'j@example.com',
        'Main 1',
        '1990-05-31',
        'ACME',
        'Hi',
      ]);
    });

    testWidgets('goes to the account the user picks', (tester) async {
      await edit(tester, number: '600');
      await tester.tapText('me@example.com');
      await tester.tapOn(find.text('This phone').last);
      await tester.tapTip('Save');
      expect(android.ops.first.values['account_type'], isNull);
      expect(android.ops.last.values['data1'], '600');
    });

    testWidgets('can always go to the phone itself', (tester) async {
      android.failing.add('query');
      await edit(tester, number: '600');
      expect(find.text('This phone'), findsOneWidget);
      android.failing.clear();
      await tester.tapTip('Save');
      expect(android.ops.first.values['account_type'], isNull);
    });

    testWidgets('needs something to save', (tester) async {
      await edit(tester);
      await tester.tapTip('Save');
      expect(find.text('Type a name or a number first.'), findsOneWidget);
      expect(android.batches, isEmpty);
    });

    testWidgets('is not lost when the permission is refused', (tester) async {
      android
        ..granted.clear()
        ..grantsRequests = false;
      await edit(tester);
      await type(tester, 'First name', 'Jan');
      await tester.tapTip('Save');
      expect(
        find.text('To save, Phone needs access to your contacts.'),
        findsOneWidget,
      );
      await tester.tapText('Continue');
      expect(find.text('Jan'), findsOneWidget);
      android.grantsRequests = true;
      await tester.tapTip('Save');
      await tester.tapText('Continue');
      expect(find.byType(EditPage), findsNothing);
      expect(android.batches, hasLength(1));
    });

    testWidgets('is not lost when saving fails', (tester) async {
      android.failing.add('batch');
      await edit(tester);
      await type(tester, 'First name', 'Jan');
      await tester.tapTip('Save');
      expect(
        find.text('Could not save the contact. batch failed'),
        findsOneWidget,
      );
      expect(find.text('Jan'), findsOneWidget);
      android.failing.clear();
      await tester.tapTip('Save');
      expect(android.batches, hasLength(1));
      expect(find.byType(EditPage), findsNothing);
    });

    testWidgets('is saved once when Save is tapped twice', (tester) async {
      await edit(tester, number: '600');
      final save = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.check),
      );
      save.onPressed!();
      save.onPressed!();
      await tester.pumpAndSettle();
      expect(android.batches, hasLength(1));
      expect(find.byType(EditPage), findsNothing);
      expect(find.text('go'), findsOneWidget);
    });
  });

  group('editing', () {
    testWidgets('writes only what was typed over', (tester) async {
      await edit(tester, id: 1);
      expect(find.text('Edit contact'), findsOneWidget);
      expect(find.text('Save to'), findsNothing);
      await type(tester, 'Last name', 'Kowalska');
      await tester.tapTip('Save');
      final op = android.ops.single;
      expect(op.uri, '$dataUri/100');
      expect(op.values['data2'], 'Anna');
      expect(op.values['data3'], 'Kowalska');
    });

    testWidgets('offers only the numbers it may change', (tester) async {
      await edit(tester, id: 1);
      expect(field('Phone'), findsOneWidget);
      expect(find.text('+48600100200'), findsNothing);
      await tester.tapTip('Remove phone');
      await tester.tapTip('Save');
      expect(android.ops.map((op) => '${op.type} ${op.uri}'), [
        'delete $dataUri/101',
      ]);
    });

    testWidgets('changes the label of a number', (tester) async {
      await edit(tester, id: 1);
      await tester.tapText('Mobile');
      await tester.tapOn(find.text('Work').last);
      await tester.tapTip('Save');
      expect(android.ops.single.values, {'data2': 3, 'data3': null});
    });

    testWidgets('a custom label can be picked again', (tester) async {
      await edit(tester, id: 1);
      await tester.tapText('Uni');
      await tester.tapOn(find.text('Work').last);
      expect(find.text('Uni'), findsNothing);
      await tester.tapText('Work');
      await tester.tapOn(find.text('Uni').last);
      expect(find.text('Work'), findsNothing);
      await tester.tapTip('Save');
      expect(android.batches, isEmpty);
    });

    testWidgets('leaving unchanged asks nothing', (tester) async {
      await edit(tester, id: 1);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(EditPage), findsNothing);
    });

    testWidgets('leaving with changes asks first', (tester) async {
      await edit(tester, id: 1);
      await type(tester, 'Note', 'New');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tapText('Cancel');
      expect(find.text('New'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tapText('Discard');
      expect(find.byType(EditPage), findsNothing);
      expect(android.batches, isEmpty);
    });
  });

  group('the birthday', () {
    const label = 'Birthday (YYYY-MM-DD)';

    testWidgets('is picked from a calendar', (tester) async {
      await edit(tester, id: 1);
      await tester.tapTip('Pick a date');
      expect(find.text('May 1990'), findsOneWidget);
      await tester.tapText('Cancel');
      expect(find.text('1990-05-31'), findsOneWidget);
      await tester.tapTip('Pick a date');
      await tester.tapText('7');
      await tester.tapText('OK');
      await tester.tapTip('Save');
      expect(android.ops.single.values['data1'], '1990-05-07');
    });

    testWidgets('may be a day the calendar does not reach', (tester) async {
      await edit(tester, id: 1);
      for (final day in ['1604-05-31', '2999-01-01', '--05-31']) {
        await type(tester, label, day);
        await tester.tapTip('Pick a date');
        expect(find.text('OK'), findsOneWidget, reason: day);
        await tester.tapText('Cancel');
        expect(find.text(day), findsOneWidget);
      }
    });
  });

  group('the photo', () {
    ImageProvider? photo(WidgetTester tester) =>
        tester.widget<CircleAvatar>(find.byType(CircleAvatar)).foregroundImage;

    testWidgets('is picked and saved', (tester) async {
      await edit(tester, number: '600');
      await tester.tapText('Choose photo'); // Backed out of the picker.
      expect(photo(tester), isNull);
      android.image = pixel;
      await tester.tapText('Choose photo');
      expect(photo(tester), isNotNull);
      await tester.tapTip('Save');
      expect(android.ops.last.values['data15'], pixel);
    });

    testWidgets('is removed', (tester) async {
      await edit(tester, id: 1);
      await tester.tapText('Remove photo');
      expect(photo(tester), isNull);
      await tester.tapTip('Save');
      expect(android.ops.single.uri, '$dataUri/108');
      expect(android.ops.single.type, 'delete');
    });

    testWidgets('of another app is not offered for removal', (tester) async {
      android.tables[dataUri]!.last['raw_contact_id'] = 11;
      await edit(tester, id: 1);
      expect(photo(tester), isNotNull);
      expect(find.text('Remove photo'), findsNothing);
    });

    testWidgets('says so when the picture cannot be opened', (tester) async {
      android.failing.add('pickImage');
      await edit(tester, id: 1);
      await tester.tapText('Choose photo');
      expect(
        find.text('Could not open the picture. pickImage failed'),
        findsOneWidget,
      );
    });
  });

  test('a label Android names but this app does not is "Other"', () {
    const phone = Field('1', type: 17);
    expect(phone.typeName(FieldKind.phone), 'Other');
    expect(const Field('1', type: 0).typeName(FieldKind.phone), 'Other');
  });
}
