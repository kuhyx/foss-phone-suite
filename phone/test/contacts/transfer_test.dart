import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/contacts/contact_store.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/contacts/transfer.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

/// Refuses to save Jan, as Android does with a card whose photo is too big.
class NoJan extends FakeAndroid {
  @override
  Future<List<String?>> batch(String authority, List<Op> ops) {
    final jan = ops.any((op) => op.values.containsValue('Jan'));
    jan ? failing.add('batch') : failing.remove('batch');
    return super.batch(authority, ops);
  }
}

void main() {
  late FakeAndroid android;
  final file = utf8.encode(
    'BEGIN:VCARD\nN:Nowak;Jan\nTEL:1\nEND:VCARD\n'
    'BEGIN:VCARD\nN:Nowak;Ola\nTEL:2\nEND:VCARD\n',
  );

  setUp(() {
    android = FakeAndroid()
      ..sampleContacts()
      ..readOnly = ['com.whatsapp']
      ..granted.addAll([readContacts, writeContacts]);
  });

  group('import', () {
    Future<void> go(WidgetTester tester, {String? uri}) async {
      await tester.openAction(
        android,
        (context, services) => importContacts(context, services, uri: uri),
      );
      await tester.tapText('go');
    }

    testWidgets('asks which account, then adds every contact', (tester) async {
      android.document = file;
      await go(tester);
      expect(find.text('Save to'), findsOneWidget);
      expect(find.text('This phone'), findsOneWidget);
      await tester.tapText('me@example.com');
      expect(android.batches, hasLength(2));
      expect(android.ops.first.values['account_type'], 'com.google');
      expect(find.text('Imported 2 contact(s).'), findsOneWidget);
    });

    testWidgets('does not ask when there is only the phone', (tester) async {
      android
        ..document = file
        ..tables.clear();
      await go(tester);
      expect(android.batches, hasLength(2));
      expect(android.ops.first.values['account_type'], isNull);
    });

    testWidgets('backing out adds nothing', (tester) async {
      await go(tester); // No file picked.
      android.document = file;
      await tester.tapText('go');
      await tester.tapOutside(); // No account picked.
      expect(android.batches, isEmpty);
    });

    testWidgets('takes a file handed over by another app', (tester) async {
      android.files['content://mail/1'] = file;
      await go(tester, uri: 'content://mail/1');
      await tester.tapText('This phone');
      expect(android.log, isNot(contains('openDocument')));
      expect(android.batches, hasLength(2));
    });

    testWidgets('says so when that file is gone', (tester) async {
      await go(tester, uri: 'content://mail/1');
      expect(
        find.text('That file is no longer there. Open it again.'),
        findsOneWidget,
      );
    });

    testWidgets('says so when the file holds no contacts', (tester) async {
      android.document = utf8.encode('hello');
      await go(tester);
      expect(
        find.text('No contacts in that file. Pick a .vcf file.'),
        findsOneWidget,
      );
    });

    testWidgets('says so when saving fails', (tester) async {
      android
        ..document = file
        ..failing.add('batch');
      await go(tester);
      await tester.tapText('This phone');
      expect(
        find.text('Could not import the file. batch failed'),
        findsOneWidget,
      );
      expect(find.text('Imported 2 contact(s).'), findsNothing);
    });

    testWidgets('one refused card does not stop the others', (tester) async {
      android = NoJan()
        ..document = file
        ..granted.addAll([readContacts, writeContacts]);
      await go(tester);
      expect(android.ops.map((op) => op.values['data2']), contains('Ola'));
      expect(
        find.text(
          'Added 1 of 2 contacts, Android refused the rest. '
          'Importing again would add the same ones twice.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('needs the permission', (tester) async {
      android
        ..document = file
        ..granted.clear()
        ..grantsRequests = false;
      await go(tester);
      await tester.tapText('Continue');
      expect(android.log, isNot(contains('openDocument')));
      expect(android.batches, isEmpty);
    });
  });

  group('export', () {
    late String everyone;

    setUp(() {
      everyone = ContactStore(android).multiVcardUri(['k1', 'k2']);
      android.files[everyone] = file;
    });

    Future<void> go(WidgetTester tester) async {
      await tester.openAction(android, exportContacts);
      await tester.tapText('go');
    }

    testWidgets('writes every contact into one file', (tester) async {
      await go(tester);
      expect(android.saved, file);
      expect(find.text('Contacts exported.'), findsOneWidget);
    });

    testWidgets('claims nothing when no place was picked', (tester) async {
      android.savesDocument = false;
      await go(tester);
      expect(find.text('Contacts exported.'), findsNothing);
    });

    testWidgets('says so when there is nothing to export', (tester) async {
      android.tables.clear();
      await go(tester);
      expect(find.text('There are no contacts to export.'), findsOneWidget);
      expect(android.log, isNot(contains('saveDocument contacts.vcf')));
    });

    testWidgets('asks for the permission instead of claiming no contacts', (
      tester,
    ) async {
      android.granted.clear();
      await go(tester);
      expect(find.text('There are no contacts to export.'), findsNothing);
      await tester.tapText('Continue');
      expect(android.saved, file);
    });

    testWidgets('exports nothing when the permission is refused', (
      tester,
    ) async {
      android.granted.clear();
      await go(tester);
      await tester.tapText('Not now');
      expect(android.saved, isNull);
      expect(find.text('There are no contacts to export.'), findsNothing);
    });

    testWidgets('says so when the contacts cannot be read', (tester) async {
      android.failing.add('query');
      await go(tester);
      expect(
        find.text('Could not export the contacts. query failed'),
        findsOneWidget,
      );
    });

    testWidgets('says so when Android gives no file', (tester) async {
      android.files.clear();
      await go(tester);
      expect(
        find.text('Android gave no contacts file. Try again.'),
        findsOneWidget,
      );
      expect(android.saved, isNull);
    });

    testWidgets('says so when the file cannot be written', (tester) async {
      android.failing.add('saveDocument');
      await go(tester);
      expect(
        find.text('Could not export the contacts. saveDocument failed'),
        findsOneWidget,
      );
    });
  });
}
