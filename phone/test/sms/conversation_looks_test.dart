import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/pump.dart';
import '../support/sample.dart';
import 'conversation_support.dart';
import 'picture_support.dart';
import 'support/bench.dart';

const _stranger = '+48111222333';
final String _long = 'A long message about nothing much. ' * 3;

/// Every kind of message fits every way to hold and set up the phone: nothing
/// overflows (that fails a test by itself) and what it offers can be reached.
void main() {
  /// A group with one message of each kind, the first the oldest.
  Bench full() {
    final bench = Bench();
    var minute = 0;
    DateTime next() => today(minute++);
    final expires = DateTime.now().add(const Duration(days: 2));
    final messages = bench.messages;
    void waiting(int st, {String from = anna}) => messages.addMms(
      thread,
      [],
      messageType: 130,
      st: st,
      sender: from,
      size: 300000,
      expires: expires,
      date: next(),
    );
    messages
      ..addSms(thread, _long, from: _stranger, date: next())
      ..addSms(thread, 'Your code is 123456', from: jan, date: next())
      ..addSms(
        thread,
        'See https://example.com/${'long-path/' * 4} or call +48 600 300 400',
        date: next(),
      )
      ..addSms(thread, '', date: next())
      ..addSms(thread, 'On its way', type: 4, date: latest())
      ..addSms(thread, 'Not sent', type: 5, error: 4, date: next())
      ..addSms(thread, 'Arrived', type: 2, status: 0, date: next())
      ..addMms(
        thread,
        [('text/plain', 'With a picture'), ('image/png', 'cat.png')],
        subject: 'A subject that is much longer than it should be, really',
        sender: jan,
        date: next(),
      )
      ..addMms(thread, [('image/png', 'gone.png')], box: 2, date: next())
      ..addMms(thread, [
        ('application/pdf', '${'very_long_name_' * 6}.pdf'),
        ('text/x-vcard', 'jan.vcf'),
      ], date: next());
    final picture = messages.parts.firstWhere(
      (part) => part['name'] == 'cat.png',
    );
    bench.android.files['content://mms/part/${picture['_id']}'] = pixel;
    waiting(0);
    waiting(129);
    waiting(130, from: _stranger);
    waiting(135);
    return bench;
  }

  for (final look in Look.values) {
    group(look.name, () {
      Future<void> open(WidgetTester tester) => tester.openConversation(
        full(),
        numbers: const [anna, jan, _stranger],
        look: look,
      );

      final list = find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first;

      /// Scrolls up to [finder], which a finger can then touch.
      Future<void> reach(WidgetTester tester, Finder finder) async {
        await tester.scrollUntilVisible(
          finder,
          60,
          maxScrolls: 200,
          scrollable: list,
        );
        await tester.decodePictures();
        expect(finder.hitTestable(), findsOneWidget);
      }

      testWidgets('every message is shown, and can be read well', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await open(tester);
        // The contrast check reads every pixel of the screen (up to 0.7 s),
        // so once for each place in the list, not again for a second message
        // there.
        double? checked;
        for (final shown in [
          find.text('On its way'),
          find.text('This message is no longer available'),
          find.text('Could not download this message'),
          find.text('Downloading…'),
          find.text('Download'),
          find.byTooltip('Save jan.vcf'),
          find.textContaining('very_long_name_'),
          find.textContaining('gone.png'),
          find.bySemanticsLabel('Picture cat.png'),
          find.textContaining('A subject'),
          find.textContaining('Delivered'),
          find.text('Try again').last,
          find.text('Not sent'),
          find.text('No text'),
          find.textContaining('See https'),
          find.text('Copy 123456'),
          find.textContaining('A long message'),
        ]) {
          await reach(tester, shown);
          final place = tester.state<ScrollableState>(list).position.pixels;
          if (place == checked) continue;
          checked = place;
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
        semantics.dispose();
      });

      testWidgets('the menu and the details of a message', (tester) async {
        await open(tester);
        await reach(tester, find.text('With a picture'));
        await tester.longPress(find.text('With a picture'));
        await tester.pumpAndSettle();
        for (final label in ['Copy text', 'Save cat.png', 'Delete']) {
          await tester.ensureVisible(find.text(label));
          await tester.pumpAndSettle();
          expect(find.text(label).hitTestable(), findsOneWidget);
        }
        await tester.tapText('Details');
        await tester.ensureVisible(find.textContaining('Subject'));
        expect(find.text('Close').hitTestable(), findsOneWidget);
      });
    });
  }
}
