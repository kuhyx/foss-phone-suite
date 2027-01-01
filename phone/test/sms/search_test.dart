import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/when.dart';
import 'package:suite_phone/sms/conversation_page.dart';
import 'package:suite_phone/sms/search_results.dart';
import 'package:suite_phone/sms/thread_row.dart';

import '../support/pump.dart';
import 'support/bench.dart';
import 'support/finger.dart';

void main() {
  /// A talk with Anna, a parcel service and a group with a picture.
  Bench talks() {
    final bench = Bench();
    bench.messages
      ..addThread(7, [anna], date: DateTime(2026, 3, 9), snippet: 'Bye')
      ..addThread(8, ['InPost'], date: DateTime(2026, 3, 8), snippet: 'Hi')
      ..addThread(9, [anna, jan], date: DateTime(2026, 3, 7), snippet: 'Pic')
      ..addSms(7, 'My parcel\nis here', date: DateTime(2026, 3, 2))
      ..addSms(7, 'Bye', date: DateTime(2026, 3, 9))
      ..addSms(8, 'Your PARCEL waits', from: 'InPost', date: DateTime(2026, 3))
      ..addMms(
        9,
        [('image/jpeg', 'cat.jpg'), ('text/plain', 'A cat in a parcel')],
        sender: jan,
        date: DateTime(2026, 3, 7),
      );
    return bench;
  }

  Iterable<String> searches(Bench bench) => bench.messages.queries.where(
    (query) => query.startsWith('content://sms ') && query.contains('LIKE'),
  );

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField), query);
    await tester.pumpAndSettle();
  }

  testWidgets('finds people by name and by number', (tester) async {
    await tester.openInbox(talks());
    await search(tester, 'nowak');
    expect(find.text('Anna Nowak'), findsOneWidget);
    expect(find.text('Anna Nowak, Łukasz'), findsOneWidget);
    expect(find.text('InPost'), findsNothing);
    await search(tester, '700 200');
    expect(find.text('Anna Nowak'), findsNothing);
    expect(find.text('Anna Nowak, Łukasz'), findsOneWidget);
  });

  testWidgets('finds words in messages, newest first', (tester) async {
    await tester.openInbox(talks());
    await search(tester, ' parcel ');
    final hits = [
      'A cat in a parcel',
      'My parcel is here',
      'Your PARCEL waits',
    ];
    final tops = [for (final hit in hits) tester.getTopLeft(find.text(hit)).dy];
    expect(tops, [...tops]..sort());
    for (final title in ['Anna Nowak, Łukasz', 'Anna Nowak', 'InPost']) {
      expect(find.text(title), findsOneWidget);
    }
    // The day's name depends on how long ago it was when the test runs.
    // Long ago the three hits, of 1, 2 and 7 March, share the name.
    String name(int day) =>
        shortDayName(DateTime(2026, 3, day), DateTime.now());
    final same = [1, 2, 7].where((day) => name(day) == name(7)).length;
    expect(find.text(name(7)), findsNWidgets(same));
  });

  testWidgets('waits for a pause in typing', (tester) async {
    final bench = talks();
    await tester.openInbox(bench);
    final field = find.byType(TextField);
    await tester.enterText(field, 'par');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(field, 'parcel');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(searches(bench), isEmpty);
    await tester.pumpAndSettle();
    expect(searches(bench).single, contains('%parcel%'));
  });

  testWidgets('opens the message that was found', (tester) async {
    await tester.openInbox(talks());
    await search(tester, 'parcel');
    await tester.tapText('My parcel is here');
    final page = tester.widget<ConversationPage>(find.byType(ConversationPage));
    expect(page.threadId, 7);
    expect(page.numbers, [anna]);
    expect(page.around, DateTime(2026, 3, 2));
  });

  testWidgets('keeps its place while a hit is read', (tester) async {
    final bench = Bench()..messages.addThread(7, [anna], snippet: 'Hi');
    for (var i = 10; i < 60; i++) {
      bench.messages.addSms(7, 'Parcel $i', date: DateTime(2026, 3, 9, 1, i));
    }
    await tester.openInbox(bench);
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await search(tester, 'parcel');
    expect(tester.testTextInput.isVisible, isTrue);
    final hit = find.text('Parcel 45');
    await tester.tapRow(hit);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.isAboveKeyboard(hit), isTrue);
    await tester.swipe(120);
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
  });

  testWidgets('opens the conversation with a person', (tester) async {
    await tester.openInbox(talks());
    await search(tester, 'inp');
    await tester.tapText('InPost');
    final page = tester.widget<ConversationPage>(find.byType(ConversationPage));
    expect((page.threadId, page.around), (8, null));
  });

  testWidgets('finds in spite of a slip, and is never empty', (tester) async {
    await tester.openInbox(talks());
    await search(tester, 'inpsot');
    expect(find.text('InPost'), findsOneWidget);
    await search(tester, 'zebra');
    expect(find.byType(ThreadRow), findsWidgets);
  });

  testWidgets('says when there is nothing to search', (tester) async {
    await tester.openInbox(Bench());
    await search(tester, 'zebra');
    expect(find.text('Empty'), findsOneWidget);
  });

  testWidgets('can be tried again after a failure', (tester) async {
    final bench = talks();
    await tester.openInbox(bench);
    bench.android.failing.add('query');
    await search(tester, 'waits');
    expect(find.text('Unsearchable'), findsOneWidget);
    expect(find.text('query failed'), findsOneWidget);
    expect(find.byType(ThreadRow), findsNothing);
    bench.android.failing.clear();
    await tester.tapText('Retry');
    expect(find.text('Your PARCEL waits'), findsOneWidget);
  });

  testWidgets('ends with Clear and with back', (tester) async {
    await tester.openInbox(talks());
    await search(tester, 'zebra');
    await tester.tapTip('Clear');
    expect(find.byType(SearchResults), findsNothing);
    expect(find.byTooltip('Clear'), findsNothing);
    await search(tester, 'zebra');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('zebra'), findsNothing);
    expect(find.text('InPost'), findsOneWidget);
  });

  testWidgets('forgets a search that is left early', (tester) async {
    final bench = talks();
    await tester.openInbox(bench);
    await tester.enterText(find.byType(TextField), 'parcel');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(searches(bench), isEmpty);
  });

  group('the excerpt of a message', () {
    test('is its start while the word is near', () {
      expect(excerpt('One\ntwo three', 'THREE'), 'One two three');
      expect(excerpt('Found by its sender', 'zebra'), 'Found by its sender');
    });

    test('begins at a word shortly before the one that was found', () {
      final long = '${'blah ' * 20}the parcel waits';
      expect(excerpt(long, 'parcel'), '…${'blah ' * 5}the parcel waits');
    });

    test('begins at the found word when there is no space before it', () {
      expect(excerpt('${'x' * 60}parcel', 'parcel'), '…parcel');
    });
  });
}
