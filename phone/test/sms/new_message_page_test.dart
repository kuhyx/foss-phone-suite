import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/contacts/contact_store.dart';
import 'package:suite_phone/sms/recipient_row.dart';

import '../support/pump.dart';
import 'new_message_support.dart';
import 'support/bench.dart';
import 'support/finger.dart';

void main() {
  group('search', () {
    testWidgets('is ready to type and has one row per number', (tester) async {
      await start(tester, family());
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.text('Anna Nowak'), findsNWidgets(2));
      expect(find.text('600 100 200'), findsOneWidget);
      expect(find.text('+48600100200'), findsNothing);
      expect(find.text('601 000 000'), findsOneWidget);
      expect(find.text('Anna Nowak, Łukasz'), findsOneWidget);
      expect(find.text('+48 700 200 300'), findsOneWidget);
    });

    testWidgets('by name shows all numbers of that person', (tester) async {
      await start(tester, family());
      await search(tester, 'nowak an');
      expect(find.text('Anna Nowak'), findsNWidgets(3));
      expect(find.text('Łukasz'), findsNothing);
      await search(tester, 'lukasz');
      expect(find.text('Łukasz'), findsNWidgets(2));
      expect(find.text('Anna Nowak'), findsNothing);
    });

    testWidgets('by digits shows only the numbers with them', (tester) async {
      await start(tester, family());
      await search(tester, '601');
      expect(find.text('Anna Nowak'), findsOneWidget);
      expect(find.text('601 000 000'), findsOneWidget);
    });

    testWidgets('forgives a slip and is never empty', (tester) async {
      await start(tester, Bench());
      await search(tester, 'lukadz');
      expect(find.text('Łukasz'), findsOneWidget);
      await search(tester, 'zzzzz');
      expect(find.byType(RecipientRow), findsWidgets);
      // Enter does not pick a guess.
      await enter(tester);
      expect(conversation, findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('says what to do without contacts', (tester) async {
      await start(tester, Bench()..android.tables.clear());
      expect(find.text('No contacts with a number'), findsOneWidget);
    });

    testWidgets('shows a contact that has only a number', (tester) async {
      final bench = Bench();
      bench.android.tables[contactsUri]!.last['display_name'] = '';
      await start(tester, bench);
      expect(find.text('+48 700 200 300'), findsOneWidget);
    });

    testWidgets('leaves out what cannot be written to', (tester) async {
      final bench = Bench();
      bench.android.tables[phonesUri]!.last['data1'] = 'InPost';
      await start(tester, bench);
      expect(find.text('Anna Nowak'), findsOneWidget);
      expect(find.text('InPost'), findsNothing);
    });

    testWidgets('starts at the top again with every letter', (tester) async {
      final bench = Bench();
      bench.android.tables[contactsUri] = [
        for (var i = 10; i < 60; i++)
          {'_id': i, 'lookup': 'k$i', 'display_name': 'Person $i'},
      ];
      bench.android.tables[phonesUri] = [
        for (var i = 10; i < 60; i++) {'contact_id': i, 'data1': '6000000$i'},
      ];
      await start(tester, bench);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
      await tester.pumpAndSettle();
      expect(find.text('Person 10'), findsNothing);
      await tester.typeAbove('person');
      expect(find.text('Person 10').hitTestable(), findsOneWidget);
    });

    testWidgets('has letter keys and number keys', (tester) async {
      await start(tester, Bench());
      String keys() =>
          (tester.testTextInput.setClientArgs!['inputType'] as Map)['name']
              as String;
      expect(keys(), 'TextInputType.text');
      await search(tester, '60');
      // Android learns of other keys only when the field takes the focus.
      tester.testTextInput.log.clear();
      await tester.tapTip('Number keys');
      expect(
        tester.testTextInput.log.map((call) => call.method),
        contains('TextInput.setClient'),
      );
      expect(keys(), 'TextInputType.phone');
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.widgetWithText(TextField, '60'), findsOneWidget);
      await tester.tapTip('Letter keys');
      expect(keys(), 'TextInputType.text');
    });
  });

  group('opening', () {
    testWidgets('a contact takes the place of this page', (tester) async {
      final bench = Bench();
      await start(tester, bench);
      await tester.tapText('Anna Nowak');
      expect(shown(tester).numbers, ['600 100 200']);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('go'), findsOneWidget);
    });

    testWidgets('a typed number', (tester) async {
      await start(tester, Bench());
      await search(tester, '(+48) 511 222-333');
      await tester.tapText('Write to +48511222333');
      expect(shown(tester).numbers, ['+48511222333']);
    });

    testWidgets('a typed number with Enter', (tester) async {
      await start(tester, Bench());
      await search(tester, '80');
      await enter(tester);
      expect(shown(tester).numbers, ['80']);
    });

    testWidgets('a typed number of a contact', (tester) async {
      await start(tester, Bench());
      await search(tester, '+48 600-100-200');
      expect(find.textContaining('Write to'), findsNothing);
      expect(find.text('Anna Nowak'), findsOneWidget);
      await enter(tester);
      expect(shown(tester).numbers, ['600 100 200']);
    });

    testWidgets('the only match with Enter', (tester) async {
      await start(tester, Bench());
      await enter(tester);
      expect(conversation, findsNothing);
      await search(tester, 'luk');
      await enter(tester);
      expect(shown(tester).numbers, ['+48 700 200 300']);
    });

    testWidgets('happens once for two quick taps', (tester) async {
      final bench = Bench();
      await start(tester, bench);
      final center = tester.getCenter(find.text('Anna Nowak'));
      await tester.tapAt(center);
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(
        bench.sms.log.where((line) => line.startsWith('threadFor')),
        hasLength(1),
      );
    });

    testWidgets('can be tried again after a failure', (tester) async {
      final bench = Bench()..sms.failing['threadFor'] = 'No room.';
      await start(tester, bench);
      await tester.tapText('Anna Nowak');
      expect(find.textContaining('No room.'), findsOneWidget);
      bench.sms.failing.clear();
      await tester.tapText('Anna Nowak');
      expect(conversation, findsOneWidget);
    });
  });

  group('recent conversations', () {
    Bench talks() {
      final bench = Bench();
      final talks = [
        ([anna, jan], 'All'),
        (['InPost'], 'Parcel'),
        for (var i = 3; i < 9; i++) (['+4850000000$i'], 'Text $i'),
      ];
      for (final (i, (numbers, snippet)) in talks.indexed) {
        final date = DateTime(2025, 12, 20 - i);
        bench.messages.addThread(i + 1, numbers, snippet: snippet, date: date);
      }
      return bench;
    }

    testWidgets('are offered before the contacts', (tester) async {
      await start(tester, talks(), text: 'Look');
      expect(find.text('Parcel'), findsNothing);
      expect(find.textContaining('Text '), findsNWidgets(4));
      await tester.tapText('All');
      expect(shown(tester).threadId, 1);
      expect(find.widgetWithText(TextField, 'Look'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('go'), findsOneWidget);
    });

    testWidgets('step aside for a search and a group', (tester) async {
      await start(tester, talks());
      await search(tester, 'anna');
      expect(find.text('All'), findsNothing);
      await search(tester, '');
      expect(find.text('All'), findsOneWidget);
      await tester.tapText('New group');
      expect(find.text('All'), findsNothing);
    });
  });
}
