import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/home_page.dart';
import 'package:suite_phone/sms/access_notes.dart';
import 'package:suite_phone/sms/conversation_page.dart';
import 'package:suite_phone/sms/settings_page.dart';
import 'package:suite_phone/sms/thread_row.dart';

import '../support/pump.dart';
import 'support/bench.dart';
import 'support/finger.dart';

const _longName = 'Konstantynopolitańska Spółdzielnia Mieszkaniowa Centrum';

/// The pages around the conversations fit every way to hold and set up the
/// phone: nothing overflows (that fails a test by itself) and what the page is
/// for can be reached. Conversations and writing have their own tests for that.
void main() {
  for (final look in Look.values) {
    group(look.name, () {
      Bench full({bool isDefault = true}) {
        final bench = Bench(isDefault: isDefault);
        bench.messages
          ..addThread(
            7,
            [_longName],
            // The widest date a row has: a weekday, a day and a month.
            date: DateTime.now().subtract(const Duration(days: 3)),
            snippet: 'A long message ' * 20,
            unread: true,
          )
          ..addThread(8, [jan, anna, '+48111222333'], snippet: 'Hi')
          ..addSms(7, 'A long message ' * 20, from: _longName)
          ..addSms(7, 'Unsent', from: _longName, type: 5);
        bench.sms.stored.addAll({'pinned.7': '1', 'muted.7': '1'});
        return bench;
      }

      Future<void> reach(WidgetTester tester, Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        expect(finder.hitTestable(), findsOneWidget);
      }

      /// As when typing: the keyboard covers the lower part of the page.
      Future<void> search(WidgetTester tester, String query) async {
        final wide = look.size.width > look.size.height;
        tester.view.viewInsets = FakeViewPadding(bottom: wide ? 200 : 336);
        await tester.typeAbove(query);
      }

      testWidgets('conversations', (tester) async {
        await tester.openInbox(full(), look: look);
        await reach(tester, find.text(_longName));
        await reach(tester, find.byTooltip('New'));
        await tester.longPress(find.text(_longName));
        await tester.pumpAndSettle();
        for (final action in ['Cancel', 'Unpin', 'Delete', 'More']) {
          await reach(tester, find.byTooltip(action));
        }
        await tester.tapTip('More');
        await reach(tester, find.text('All'));
      });

      testWidgets('conversations without the role', (tester) async {
        final bench = full(isDefault: false);
        bench.sms.acceptsRole = false;
        await tester.openInbox(bench, look: look);
        await tester.tapText('Default');
        await reach(tester, find.text('Settings'));
        await reach(tester, find.text(_longName));
      });

      testWidgets('no conversations', (tester) async {
        await tester.openInbox(Bench(isDefault: false), look: look);
        await reach(tester, find.text('Default'));
        await reach(tester, find.text('Empty'));
      });

      testWidgets('conversations that cannot be read', (tester) async {
        final bench = full();
        await tester.openInbox(bench, look: look);
        bench.android.failing.add('query');
        bench.sms.changeController.add(null);
        await tester.pumpAndSettle();
        await reach(tester, find.text('Retry'));
      });

      testWidgets('no access', (tester) async {
        final bench = Bench(isDefault: false, canRead: false);
        bench.sms.acceptsRole = false;
        await tester.openInbox(bench, look: look);
        await tester.tapText('Default');
        for (final action in ['Read', 'Default', 'Settings']) {
          await reach(tester, find.text(action));
        }
      });

      testWidgets('search', (tester) async {
        final bench = full();
        await tester.openInbox(bench, look: look);
        await search(tester, 'message');
        await reach(tester, find.text(_longName));
        await search(tester, 'zebra');
        // No search is ever empty: the closest conversation stays.
        await reach(tester, find.byType(ThreadRow).first);
        bench.android.failing.add('query');
        await search(tester, 'long');
        await reach(tester, find.text('Retry'));
        bench.android.failing.clear();
        await search(tester, 'message');
        await reach(tester, find.byTooltip('Clear'));
        await tester.tapRow(find.text(_longName));
        expect(find.byType(ConversationPage), findsOneWidget);
      });

      testWidgets('settings', (tester) async {
        final bench = Bench(isDefault: false);
        await tester.openSms(
          bench,
          (sms) => SmsSettingsPage(sms: sms),
          look: look,
        );
        await reach(tester, find.text('Default'));
        await tester.scrollUntilVisible(find.byTooltip('Add'), 100);
        await tester.tapTip('Add');
        final wide = look.size.width > look.size.height;
        tester.view.viewInsets = FakeViewPadding(bottom: wide ? 200 : 336);
        await tester.enterText(find.byType(TextField), 'A long answer ' * 9);
        await tester.pumpAndSettle();
        // The caret's handle hangs below the field, over the dialog's button.
        tester
            .state<EditableTextState>(find.byType(EditableText))
            .hideToolbar();
        await tester.pumpAndSettle();
        await tester.tapText('Save');
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        final own = find.byTooltip(
          'Remove: "${('A long answer ' * 9).trim()}"',
        );
        await tester.scrollUntilVisible(own, 100);
        await reach(tester, own);
      });

      testWidgets('home with the messages in front', (tester) async {
        final bench = full(isDefault: false);
        await tester.open(
          bench.android,
          (services) => HomePage(services: services),
          look: look,
          messaging: bench.messaging,
        );
        await tester.tapText('Messages');
        // The app asks for the same above the tabs, for calls.
        await tester.reachRow(
          find.descendant(
            of: find.byType(RoleNote),
            matching: find.text('Default'),
          ),
        );
        await tester.typeAbove('message');
        await tester.reachRow(find.text(_longName));
      });
    });
  }
}
