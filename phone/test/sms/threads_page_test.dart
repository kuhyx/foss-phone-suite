import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/home_page.dart';
import 'package:suite_phone/app/when.dart';
import 'package:suite_phone/contacts/blocked_page.dart';
import 'package:suite_phone/sms/conversation_page.dart';
import 'package:suite_phone/sms/new_message_page.dart';
import 'package:suite_phone/sms/settings_page.dart';

import '../support/pump.dart';
import 'support/bench.dart';

void main() {
  /// Anna wrote last, a parcel service before her and Łukasz first.
  Bench three({bool isDefault = true}) {
    final bench = Bench(isDefault: isDefault);
    bench.messages
      ..addThread(
        7,
        [anna],
        date: DateTime(2026, 3, 9, 18),
        snippet: 'See you\nat six',
        unread: true,
      )
      ..addThread(8, [jan], date: DateTime(2026, 3, 7), snippet: 'Thanks')
      ..addThread(
        9,
        ['InPost'],
        date: DateTime(2026, 3, 8),
        snippet: 'Your parcel',
      )
      ..addSms(7, 'See you\nat six', unread: true)
      ..addSms(8, 'Thanks', from: jan)
      ..addSms(9, 'Your parcel', from: 'InPost');
    return bench;
  }

  /// The names in the list from top to bottom.
  List<String> names(WidgetTester tester) {
    final found = [
      for (final name in ['Anna Nowak', 'Łukasz', 'InPost'])
        if (find.text(name).evaluate().isNotEmpty) name,
    ];
    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    return found..sort((a, b) => top(a).compareTo(top(b)));
  }

  Future<void> choose(WidgetTester tester, List<String> names) async {
    await tester.longPress(find.text(names.first));
    await tester.pumpAndSettle();
    for (final name in names.skip(1)) {
      await tester.tapText(name);
    }
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  group('the list', () {
    testWidgets('has the newest conversation first', (tester) async {
      await tester.openInbox(three());
      expect(names(tester), ['Anna Nowak', 'InPost', 'Łukasz']);
      expect(find.text('See you at six'), findsOneWidget);
      expect(
        find.text(shortDayName(DateTime(2026, 3, 9), DateTime.now())),
        findsOneWidget,
      );
      expect(mark('Unread'), findsOneWidget);
    });

    testWidgets('keeps pinned ones on top and marks them', (tester) async {
      final bench = three();
      bench.sms.stored.addAll({'pinned.8': '1', 'muted.9': '1'});
      await tester.openInbox(bench);
      expect(names(tester), ['Łukasz', 'Anna Nowak', 'InPost']);
      expect(mark('Pinned'), findsOneWidget);
      expect(mark('Muted'), findsOneWidget);
    });

    testWidgets('shows drafts, groups and what was not sent', (tester) async {
      final bench = three();
      bench.sms.stored.addAll({'draft.8': 'On my\nway', 'draft.11': 'Hey'});
      bench.messages
        ..addThread(10, [anna, jan], snippet: 'Hi all')
        ..addSms(10, 'Hi all', type: 5)
        ..addThread(11, ['+48800'], count: 0)
        ..addThread(12, ['+48900'], count: 0);
      await tester.openInbox(bench);
      expect(find.text('Draft: On my way'), findsOneWidget);
      expect(find.text('Anna Nowak, Łukasz'), findsOneWidget);
      expect(find.byIcon(Icons.group), findsOneWidget);
      expect(mark('Not sent'), findsOneWidget);
      expect(find.text('Draft: Hey'), findsOneWidget);
      expect(find.text('+48900'), findsNothing);
    });

    testWidgets('follows new messages', (tester) async {
      final bench = three();
      await tester.openInbox(bench);
      bench.messages.addThread(10, ['+48800'], snippet: 'New here');
      bench.sms.changeController.add(null);
      await tester.pumpAndSettle();
      expect(find.text('New here'), findsOneWidget);
    });

    testWidgets('opens a conversation', (tester) async {
      await tester.openInbox(three());
      await tester.tapText('Łukasz');
      expect(find.byType(ConversationPage), findsOneWidget);
    });

    testWidgets('says how to start when it is empty', (tester) async {
      await tester.openInbox(Bench());
      expect(find.text('Empty'), findsOneWidget);
      expect(find.textContaining('button below'), findsNothing);
      await tester.tapTip('New');
      expect(find.byType(NewMessagePage), findsOneWidget);
    });

    testWidgets('does not offer to write what it may not send', (tester) async {
      await tester.openInbox(Bench(isDefault: false));
      expect(find.text('Empty'), findsOneWidget);
      expect(find.textContaining('Write one'), findsNothing);
    });

    testWidgets('can be read again after a failure', (tester) async {
      final bench = three();
      await tester.openInbox(bench);
      bench.android.failing.add('query');
      bench.sms.changeController.add(null);
      await tester.pumpAndSettle();
      expect(find.text('Unreadable'), findsOneWidget);
      expect(find.textContaining('query failed'), findsOneWidget);
      bench.android.failing.clear();
      await tester.tapText('Retry');
      expect(names(tester), hasLength(3));
    });

    testWidgets('scrolls clear of the keyboard', (tester) async {
      final bench = Bench();
      for (var i = 0; i < 30; i++) {
        bench.messages.addThread(
          i,
          ['Sender $i'],
          date: DateTime(2026, 3, 30 - i),
          snippet: 'Hi',
        );
      }
      await tester.openInbox(bench, look: Look.landscape);
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pumpAndSettle();
      final list = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      // The end is a guess until the rows before it are built.
      while (list.position.extentAfter > 0) {
        list.position.jumpTo(list.position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      expect(
        tester.getBottomLeft(find.text('Sender 29')).dy,
        lessThanOrEqualTo(411 - 200),
      );
    });
  });

  group('chosen conversations', () {
    testWidgets('are pinned and let go again', (tester) async {
      final bench = three();
      await tester.openInbox(bench);
      await choose(tester, ['Łukasz', 'InPost']);
      expect(find.text('2'), findsOneWidget);
      await tester.tapTip('Pin');
      expect(bench.sms.stored, {'pinned.8': '1', 'pinned.9': '1'});
      expect(names(tester), ['InPost', 'Łukasz', 'Anna Nowak']);
      expect(find.byTooltip('Cancel'), findsNothing);
      await choose(tester, ['Łukasz']);
      await tester.tapTip('Unpin');
      expect(bench.sms.stored, {'pinned.9': '1'});
    });

    testWidgets('are muted and unmuted', (tester) async {
      final bench = three();
      await tester.openInbox(bench);
      await choose(tester, ['Łukasz']);
      await tester.tapTip('More');
      await tester.tapText('Mute');
      expect(bench.sms.stored, {'muted.8': '1'});
      await choose(tester, ['Łukasz']);
      await tester.tapTip('More');
      await tester.tapText('Unmute');
      expect(bench.sms.stored, isEmpty);
    });

    testWidgets('are marked as read', (tester) async {
      final bench = three();
      await tester.openInbox(bench);
      await choose(tester, ['Anna Nowak', 'Łukasz']);
      await tester.tapTip('More');
      await tester.tapText('Read');
      expect(bench.android.ops.first.values['read'], 1);
      expect(bench.sms.log, contains('clearNotification 7'));
    });

    testWidgets('are marked as unread', (tester) async {
      final bench = three();
      await tester.openInbox(bench);
      await choose(tester, ['Łukasz']);
      await tester.tapTip('More');
      await tester.tapText('Unread');
      expect(bench.android.ops.single.values, {'read': 0});
    });

    testWidgets('stay read when nothing in them was received', (tester) async {
      final bench = Bench();
      bench.messages
        ..addThread(7, [anna], snippet: 'On my way')
        ..addSms(7, 'On my way', type: 2);
      await tester.openInbox(bench);
      await choose(tester, ['Anna Nowak']);
      await tester.tapTip('More');
      await tester.tapText('Unread');
      expect(bench.android.ops, isEmpty);
      expect(find.text('✕ Unread'), findsOneWidget);
    });

    testWidgets('are deleted together, with their drafts', (tester) async {
      final bench = three();
      bench.sms.stored['draft.8'] = 'On my way';
      await tester.openInbox(bench);
      await choose(tester, ['Łukasz']);
      await tester.tapTip('More');
      await tester.tapText('All');
      await tester.tapTip('Delete');
      expect(find.text('Delete?'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Conversations × 3'),
        ),
        findsOneWidget,
      );
      await tester.tapText('Delete');
      expect(bench.android.batches, hasLength(1));
      expect(bench.android.ops.map((op) => (op.type, op.uri.split('/').last)), [
        ('delete', '8'),
        ('delete', '7'),
        ('delete', '9'),
      ]);
      expect(
        bench.sms.log,
        containsAll([
          for (final id in [7, 8, 9]) 'clearNotification $id',
        ]),
      );
      expect(bench.sms.stored, isEmpty);
    });

    testWidgets('stay when the user thinks twice', (tester) async {
      final bench = three();
      await tester.openInbox(bench);
      await choose(tester, ['Łukasz']);
      await tester.tapTip('Delete');
      expect(find.text('Delete?'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining('Łukasz'),
        ),
        findsOneWidget,
      );
      await tester.tapText('Cancel');
      expect(bench.android.batches, isEmpty);
      expect(mark('Selected'), findsOneWidget);
    });

    testWidgets('keep their draft when they cannot be deleted', (tester) async {
      final bench = three();
      bench.sms.stored['draft.8'] = 'On my way';
      await tester.openInbox(bench);
      bench.android.failing.add('batch');
      await choose(tester, ['Łukasz']);
      await tester.tapTip('Delete');
      await tester.tapText('Delete');
      expect(find.text('✕ Delete: batch failed'), findsOneWidget);
      expect(bench.sms.stored, {'draft.8': 'On my way'});
    });

    testWidgets('are let go one by one, by the button and by back', (
      tester,
    ) async {
      await tester.openInbox(three());
      await choose(tester, ['Łukasz']);
      await tester.tapText('Łukasz');
      expect(mark('Selected'), findsNothing);
      await choose(tester, ['Łukasz']);
      await tester.tapTip('Cancel');
      expect(mark('Selected'), findsNothing);
      await choose(tester, ['Łukasz']);
      await back(tester);
      expect(mark('Selected'), findsNothing);
      expect(names(tester), hasLength(3));
    });

    testWidgets('are let go when the search hides them', (tester) async {
      await tester.openInbox(three());
      await choose(tester, ['Łukasz']);
      await tester.enterText(find.byType(TextField), 'anna');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Delete'), findsNothing);
    });

    testWidgets('no longer count once they are gone', (tester) async {
      final bench = three();
      await tester.openInbox(bench);
      await choose(tester, ['Łukasz', 'InPost']);
      bench.messages.threads.removeWhere((row) => row['_id'] == 9);
      bench.sms.changeController.add(null);
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);
    });

    testWidgets('wait while another tab is in front', (tester) async {
      final bench = three();
      await tester.open(
        bench.android,
        (services) => HomePage(services: services),
        messaging: bench.messaging,
      );
      await tester.tapText('Messages');
      await choose(tester, ['Łukasz']);
      await tester.tapText('Calls');
      await back(tester);
      await tester.tap(find.byIcon(Icons.message));
      await tester.pumpAndSettle();
      expect(mark('Selected'), findsOneWidget);
    });

    testWidgets('cannot be chosen without the role', (tester) async {
      await tester.openInbox(three(isDefault: false));
      await tester.longPress(find.text('Łukasz'));
      await tester.pumpAndSettle();
      expect(mark('Selected'), findsNothing);
    });
  });

  group('the menu', () {
    testWidgets('marks everything as read', (tester) async {
      final bench = three();
      await tester.openInbox(bench);
      await tester.tapTip('More');
      await tester.tapText('Read');
      expect(bench.sms.log.where((entry) => entry.startsWith('clear')), [
        'clearNotification 7',
      ]);
    });

    testWidgets('opens the settings and the blocked numbers', (tester) async {
      await tester.openInbox(three(isDefault: false));
      await tester.tapTip('More');
      expect(find.text('Read'), findsNothing);
      await tester.tapText('Settings');
      expect(find.byType(SmsSettingsPage), findsOneWidget);
      await back(tester);
      await tester.tapTip('More');
      await tester.tapText('Blocked');
      expect(find.byType(BlockedPage), findsOneWidget);
    });
  });
}
