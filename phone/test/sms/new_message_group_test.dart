import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/sms/recipient_row.dart';

import '../support/pump.dart';
import 'new_message_support.dart';
import 'support/bench.dart';
import 'support/finger.dart';

void main() {
  group('a new group', () {
    VoidCallback? next(WidgetTester tester) =>
        tester.widget<TextButton>(find.byType(TextButton)).onPressed;

    testWidgets('is picked one by one', (tester) async {
      await start(tester, Bench(), text: 'Party');
      await tester.tapText('New group');
      expect(next(tester), isNull);
      await search(tester, 'anna');
      await tester.tapText('Anna Nowak');
      expect(find.widgetWithText(InputChip, 'Anna Nowak'), findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      await search(tester, '511222333');
      await tester.tapText('Add 511222333');
      await search(tester, 'luk');
      await enter(tester);
      expect(find.byType(InputChip), findsNWidgets(3));
      expect(mark('Selected'), findsNWidgets(2));
      await tester.tapText('Next');
      expect(shown(tester).numbers, [
        '600 100 200',
        '511222333',
        '+48 700 200 300',
      ]);
      expect(find.widgetWithText(TextField, 'Party'), findsOneWidget);
    });

    testWidgets('loses who is tapped again or removed', (tester) async {
      await start(tester, Bench());
      await tester.tapText('New group');
      final row = find.widgetWithText(ListTile, 'Anna Nowak');
      await tester.tapOn(row);
      await tester.tapOn(row);
      expect(find.byType(InputChip), findsNothing);
      await tester.tapOn(row);
      await tester.tapTip('Remove Anna Nowak');
      expect(find.byType(InputChip), findsNothing);
      expect(next(tester), isNull);
    });

    testWidgets('has everyone only once', (tester) async {
      await start(tester, Bench());
      await tester.tapText('New group');
      for (final number in ['511222333', '+48511222333']) {
        await search(tester, number);
        await enter(tester);
      }
      expect(find.byType(InputChip), findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      await search(tester, '511222333');
      expect(mark('Selected'), findsOneWidget);
    });

    testWidgets('is left with Back', (tester) async {
      await start(tester, Bench());
      await tester.tapText('New group');
      await tester.tapText('Anna Nowak');
      await tester.tapTip('Back');
      expect(find.text('New message'), findsOneWidget);
      expect(find.byType(InputChip), findsNothing);
      await tester.tapTip('Back');
      expect(find.text('go'), findsOneWidget);
    });
  });

  group('what is forwarded or shared', () {
    testWidgets('is summed up and goes along', (tester) async {
      final sms = await start(
        tester,
        Bench(),
        text: 'Hello\nyou',
        files: twoFiles,
      );
      expect(find.text('To send: Hello you'), findsOneWidget);
      expect(find.text('2 files'), findsOneWidget);
      await tester.tapText('Anna Nowak');
      final draft = sms.drafts.of(shown(tester).threadId);
      expect(draft.field.text, 'Hello\nyou');
      expect(draft.files, twoFiles);
    });

    testWidgets('may be only a file', (tester) async {
      await start(tester, Bench(), files: [twoFiles.first]);
      expect(find.text('To send: 1 file'), findsOneWidget);
    });

    testWidgets('is not mentioned when there is nothing', (tester) async {
      await start(tester, Bench(), text: ' ');
      expect(find.textContaining('To send'), findsNothing);
    });
  });

  group('without contacts access', () {
    Bench locked() => Bench()..android.granted.remove(readContacts);

    testWidgets('typed numbers work and access can be given', (tester) async {
      await start(tester, locked());
      expect(find.textContaining('still type a number'), findsOneWidget);
      await search(tester, 'anna');
      expect(find.text('No contacts with a number'), findsNothing);
      await search(tester, '80');
      expect(find.text('Write to 80'), findsOneWidget);
      await search(tester, '');
      await tester.tapText('Allow');
      expect(find.text('Anna Nowak'), findsOneWidget);
      expect(find.textContaining('still type a number'), findsNothing);
    });

    testWidgets('a refusal leads to the settings', (tester) async {
      final bench = locked()..android.grantsRequests = false;
      await start(tester, bench);
      expect(find.text('Open settings'), findsNothing);
      await tester.tapText('Allow');
      await tester.tapText('Open settings');
      expect(bench.android.log, contains('openAppSettings'));
    });

    testWidgets('a failure can be tried again', (tester) async {
      final bench = Bench()..android.failing.add('query');
      await start(tester, bench);
      expect(find.textContaining('query failed'), findsOneWidget);
      bench.android.failing.clear();
      await tester.tapText('Try again');
      expect(find.text('Anna Nowak'), findsOneWidget);
      expect(find.textContaining('query failed'), findsNothing);
    });

    testWidgets('says nothing while contacts load', (tester) async {
      final bench = Bench();
      final sms = await tester.openSms(
        bench,
        (sms) => Start(sms, '', twoFiles),
      );
      sms.services.directory
        ..loaded = false
        ..contacts = const [];
      final slow = Completer<void>();
      bench.android.waitFor['query'] = slow.future;
      final loading = sms.services.directory.reload();
      await tester.tapText('go');
      expect(find.textContaining('still type a number'), findsNothing);
      expect(find.text('No contacts with a number'), findsNothing);
      slow.complete();
      await loading;
      await tester.pumpAndSettle();
      expect(find.text('Anna Nowak'), findsOneWidget);
    });
  });

  for (final look in Look.values) {
    testWidgets('fits above the keyboard in ${look.name}', (tester) async {
      final bench = family();
      bench.messages.addThread(1, [anna, jan], snippet: 'All');
      await start(tester, bench, text: 'Hi ' * 60, files: twoFiles, look: look);
      final wide = look.size.width > look.size.height;
      final keyboard = wide ? 200.0 : 336.0;
      tester.view
        ..viewInsets = FakeViewPadding(bottom: keyboard)
        ..padding = FakeViewPadding(top: 32, left: wide ? 48 : 0);
      await tester.pumpAndSettle();
      expect(tester.isAboveKeyboard(field), isTrue);
      await tester.tapText('New group');
      for (final number in ['600 100 200', '+48 700 200 300']) {
        await tester.tapRow(find.widgetWithText(ListTile, number));
      }
      // The field and who is chosen come back at once, from anywhere.
      await tester.swipe(120);
      expect(tester.isAboveKeyboard(field), isTrue);
      expect(tester.isAboveKeyboard(find.byType(InputChip).last), isTrue);
      await search(tester, 'nobody');
      expect(find.byType(RecipientRow), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the contacts note fits in ${look.name}', (tester) async {
      final bench = Bench()
        ..android.granted.clear()
        ..android.grantsRequests = false;
      await start(tester, bench, look: look);
      await tester.tapText('Allow');
      expect(find.text('Open settings'), findsOneWidget);
    });
  }
}
