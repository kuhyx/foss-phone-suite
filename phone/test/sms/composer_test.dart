import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/composer.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/sms_android.dart';

import '../support/pump.dart';
import '../support/sample.dart';
import 'support/bench.dart';

/// A page with room for messages above the composer, as a conversation has.
class _Page extends StatelessWidget {
  const new(this.sms, {this.numbers = const [anna], this.onSent});

  final Sms sms;
  final List<String> numbers;
  final VoidCallback? onSent;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: LayoutBuilder(
      builder: (_, room) => Column(
        children: [
          const Expanded(child: SizedBox()),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: room.maxHeight),
            child: Composer(
              sms: sms,
              threadId: 7,
              numbers: numbers,
              onSent: onSent,
            ),
          ),
        ],
      ),
    ),
  );
}

const _twoSims = [SmsSim(1, 'Orange'), SmsSim(2, 'Play', isDefault: true)];

void main() {
  final field = find.byType(TextField);

  Iterable<String> sent(Bench bench) =>
      bench.sms.log.where((line) => line.startsWith('send'));

  VoidCallback? button(WidgetTester tester, String tip) => tester
      .widget<IconButton>(
        find.ancestor(
          of: find.byTooltip(tip),
          matching: find.byType(IconButton),
        ),
      )
      .onPressed;

  Future<void> write(WidgetTester tester, String text) async {
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  group('sending', () {
    testWidgets('empties the field and says so', (tester) async {
      final bench = Bench()..sms.stored['draft.7'] = 'Hel';
      var told = 0;
      await tester.openSms(bench, (sms) => _Page(sms, onSent: () => told++));
      expect(find.text('Hel'), findsOneWidget);
      await write(tester, ' ');
      expect(button(tester, 'Send'), isNull);
      await write(tester, 'Hello');
      await tester.tapTip('Send');
      expect(sent(bench), ['sendText 7 $anna "Hello" null']);
      expect(find.text('Hello'), findsNothing);
      expect(bench.sms.stored, isEmpty);
      expect(told, 1);
    });

    testWidgets('twice in a row sends once', (tester) async {
      final bench = Bench();
      await tester.openSms(bench, _Page.new);
      await write(tester, 'Hello');
      await tester.tap(find.byTooltip('Send'));
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(sent(bench), hasLength(1));
    });

    testWidgets('holds the message still until it is done', (tester) async {
      final bench = Bench();
      final slow = Completer<void>();
      bench.sms.slow = slow.future;
      await tester.openSms(bench, _Page.new);
      await write(tester, 'Hello');
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(button(tester, 'Send'), isNull);
      await tester.enterText(field, 'Hello again');
      await tester.pump();
      expect(find.text('Hello'), findsOneWidget);
      slow.complete();
      await tester.pumpAndSettle();
      await write(tester, 'Again');
      await tester.tapTip('Send');
      expect(sent(bench), hasLength(2));
    });

    testWidgets('keeps the text when it fails', (tester) async {
      final bench = Bench()..sms.failing['sendText'] = 'Put in a SIM card.';
      await tester.openSms(bench, _Page.new);
      await write(tester, 'Hello');
      await tester.tapTip('Send');
      expect(
        find.text('Could not send the message. Put in a SIM card.'),
        findsOneWidget,
      );
      expect(find.text('Hello'), findsOneWidget);
      bench.sms.failing.clear();
      await tester.tapTip('Send');
      expect(sent(bench), hasLength(2));
      expect(find.text('Hello'), findsNothing);
      expect(find.textContaining('Could not'), findsNothing);
    });

    testWidgets('goes on when the page closes', (tester) async {
      final bench = Bench();
      final slow = Completer<void>();
      bench.sms.slow = slow.future;
      late Sms sms;
      await tester.openSms(
        bench,
        (made) => _Page(sms = made, onSent: () => fail('nobody listens')),
      );
      await write(tester, 'Hello');
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      expect(bench.sms.stored, {'draft.7': 'Hello'});
      slow.complete();
      await tester.pumpAndSettle();
      expect(bench.sms.stored, isEmpty);
      expect(sms.drafts.of(7).isEmpty, isTrue);
    });
  });

  testWidgets('text that is not sent waits for the next visit', (tester) async {
    final bench = Bench();
    await tester.openSms(bench, _Page.new);
    await write(tester, 'Half a');
    await tester.pumpWidget(const SizedBox());
    await tester.openSms(bench, _Page.new);
    expect(find.text('Half a'), findsOneWidget);
  });

  testWidgets('the keyboard opens when there is nothing to read', (
    tester,
  ) async {
    final bench = Bench();
    bench.messages.addThread(7, [anna], snippet: 'Hi');
    await tester.openSms(bench, _Page.new);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.pumpWidget(const SizedBox());
    late Sms sms;
    await tester.openSms(bench, (made) => SizedBox(key: Key('${sms = made}')));
    await sms.inbox.reload();
    await tester.pumpWidget(MaterialApp(home: _Page(sms)));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
  });

  group('the cost', () {
    testWidgets('shows once it matters', (tester) async {
      await tester.openSms(Bench(), _Page.new);
      await write(tester, 'a' * 139);
      expect(find.textContaining('/'), findsNothing);
      await write(tester, 'a' * 140);
      expect(find.text('20 / 1'), findsOneWidget);
      await write(tester, 'a' * 200);
      expect(find.text('106 / 2'), findsOneWidget);
      expect(
        find.bySemanticsLabel('106 characters left, 2 messages'),
        findsOneWidget,
      );
    });

    testWidgets('of a group is an MMS or SMS to each', (tester) async {
      late Sms sms;
      await tester.openSms(
        Bench(),
        (made) => _Page(sms = made, numbers: const [anna, jan]),
      );
      expect(find.text('MMS'), findsNothing);
      await write(tester, 'a' * 150);
      expect(find.text('MMS'), findsOneWidget);
      // As far from the edge as the messages above it.
      final page = tester.getRect(find.byType(Scaffold));
      final label = tester.getRect(find.text('MMS'));
      expect(page.right - label.right, AppSpacing.md);
      await sms.prefs.setGroupAsSms(on: true);
      await tester.pumpAndSettle();
      expect(find.text('MMS'), findsNothing);
      expect(find.text('10 / 1'), findsOneWidget);
    });
  });

  group('the SIM', () {
    testWidgets('is chosen for each conversation', (tester) async {
      final bench = Bench()..sms.simList = _twoSims;
      await tester.openSms(bench, _Page.new);
      expect(find.text('SIM 2: Play'), findsOneWidget);
      await write(tester, 'One');
      await tester.tapTip('Send');
      await tester.tapTip('Choose the SIM');
      await tester.tapOn(
        find.widgetWithText(CheckedPopupMenuItem<int>, 'SIM 1: Orange'),
      );
      expect(find.text('SIM 1: Orange'), findsOneWidget);
      expect(bench.sms.stored['sim.7'], '1');
      await write(tester, 'Two');
      await tester.tapTip('Send');
      expect(sent(bench), [
        'sendText 7 $anna "One" 2',
        'sendText 7 $anna "Two" 1',
      ]);
    });

    testWidgets('that was taken out is not used', (tester) async {
      final bench = Bench()
        ..sms.stored['sim.7'] = '5'
        ..sms.simList = const [SmsSim(1, 'Orange'), SmsSim(2, 'Play')];
      await tester.openSms(bench, _Page.new);
      expect(find.text('SIM 1: Orange'), findsOneWidget);
    });

    testWidgets('needs no choice when it is the only one', (tester) async {
      await tester.openSms(Bench(), _Page.new);
      expect(find.byTooltip('Choose the SIM'), findsNothing);
    });
  });

  group('attaching', () {
    const pdf = FileInfo(type: 'application/pdf', name: 'cv.pdf', size: 9);

    testWidgets('pictures shows, removes and sends them', (tester) async {
      final bench = Bench()
        ..sms.picture = pixel
        ..sms.picked = ['content://p/1', 'content://p/2'];
      await tester.openSms(bench, _Page.new);
      await tester.tapTip('Attach');
      await tester.tapText('Pictures');
      expect(find.bySemanticsLabel('photo.jpg'), findsNWidgets(2));
      expect(find.byType(Image), findsNWidgets(2));
      expect(find.text('MMS'), findsOneWidget);
      await tester.tapOn(find.byTooltip('Remove photo.jpg').first);
      expect(find.byType(Image), findsOneWidget);
      await tester.tapTip('Send');
      expect(sent(bench).single, startsWith('sendMms 7'));
      expect(bench.sms.sentParts.single, hasLength(1));
      expect(bench.sms.log, contains(startsWith('jpeg content://p/2 1600')));
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('a file shows its name, once', (tester) async {
      final bench = Bench()
        ..sms.infos['content://f/1'] = pdf
        ..sms.picked = ['content://f/1'];
      await tester.openSms(bench, _Page.new);
      for (var i = 0; i < 2; i++) {
        await tester.tapTip('Attach');
        await tester.tapText('Files');
      }
      expect(find.text('cv.pdf'), findsOneWidget);
      expect(find.byTooltip('Remove cv.pdf'), findsOneWidget);
    });

    testWidgets('a picture that cannot be shown has a name', (tester) async {
      final bench = Bench()..sms.picked = ['content://p/1', 'content://p/2'];
      await tester.openSms(bench, _Page.new);
      await tester.tapTip('Attach');
      await tester.tapText('Pictures');
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.text('photo.jpg'), findsNWidgets(2));
      tester.takeException();
    });

    testWidgets('a picture that is gone has a name', (tester) async {
      final bench = Bench()
        ..sms.picked = ['content://p/1']
        ..sms.failing['jpeg'] = 'Choose it again.';
      await tester.openSms(bench, _Page.new);
      await tester.tapTip('Attach');
      await tester.tapText('Pictures');
      expect(find.text('photo.jpg'), findsOneWidget);
    });

    testWidgets('says what went wrong', (tester) async {
      final bench = Bench()
        ..sms.picked = ['content://p/1']
        ..sms.failing['pickFiles'] = 'Install a file app.'
        ..sms.failing['fileInfo'] = 'Choose it again.';
      await tester.openSms(bench, _Page.new);
      await tester.tapTip('Attach');
      await tester.tapText('Files');
      expect(find.textContaining('Install a file app.'), findsOneWidget);
      await tester.tapTip('Attach');
      await tester.tapText('Pictures');
      expect(find.textContaining('Choose it again.'), findsOneWidget);
      expect(find.textContaining('Install a file app.'), findsNothing);
      expect(find.text('MMS'), findsNothing);
      await tester.tapTip('Hide');
      expect(find.textContaining('Choose it again.'), findsNothing);
    });
  });

  testWidgets('without the role another app writes', (tester) async {
    final bench = Bench(isDefault: false);
    bench.sms
      ..stored['draft.7'] = 'Hi'
      ..simList = _twoSims;
    await tester.openSms(bench, _Page.new);
    expect(field, findsNothing);
    await tester.tapText('Open in other app');
    expect(bench.android.log, contains('openUri sms:%2B48600100200?body=Hi'));
    await tester.tapText('Set as default');
    expect(find.text('Hi'), findsOneWidget);
    expect(find.text('SIM 2: Play'), findsOneWidget);
  });

  testWidgets('a sender with a name cannot be answered', (tester) async {
    await tester.openSms(
      Bench(),
      (sms) => _Page(sms, numbers: const ['InPost']),
    );
    expect(find.text('You cannot answer this sender.'), findsOneWidget);
    expect(field, findsNothing);
  });

  for (final look in Look.values) {
    testWidgets('fits above the keyboard in ${look.name}', (tester) async {
      final bench = Bench()
        ..sms.simList = _twoSims
        ..sms.picture = pixel
        ..sms.infos['content://f/1'] = const FileInfo(
          type: 'application/pdf',
          name: 'A file with quite a long name.pdf',
          size: 9,
        )
        ..sms.picked = ['content://f/1', 'content://p/1', 'content://p/2']
        ..android.files['content://f/1'] = Uint8List(9);
      await tester.openSms(bench, _Page.new, look: look);
      final wide = look.size.width > look.size.height;
      final keyboard = wide ? 200.0 : 336.0;
      tester.view
        ..viewInsets = FakeViewPadding(bottom: keyboard)
        ..padding = FakeViewPadding(top: 32, left: wide ? 48 : 0);
      await write(tester, 'A long text\n' * 30);
      await tester.tapTip('Attach');
      await tester.tapText('Files');
      final bottom = look.size.height - keyboard;
      expect(tester.getRect(field).height, greaterThan(40));
      expect(tester.getRect(field).bottom, lessThanOrEqualTo(bottom));
      expect(
        tester.getRect(find.byTooltip('Send')).bottom,
        lessThanOrEqualTo(bottom),
      );
      if (!wide) expect(tester.getRect(field).top, greaterThan(bottom / 3));
      expect(find.byTooltip('Remove photo.jpg'), findsWidgets);
      bench.sms.failing['sendMms'] =
          'There is no signal here. Try again later.';
      await tester.tapTip('Send');
      expect(find.textContaining('There is no signal here.'), findsOneWidget);
      expect(tester.getRect(field).height, greaterThan(40));
      expect(tester.getRect(field).bottom, lessThanOrEqualTo(bottom));
      bench.sms.failing.clear();
      await tester.tapTip('Send');
      expect(bench.sms.sentParts.single, hasLength(3));
    });

    testWidgets('the note fits in ${look.name}', (tester) async {
      await tester.openSms(Bench(isDefault: false), _Page.new, look: look);
      await tester.tapText('Set as default');
      expect(field, findsOneWidget);
    });
  }
}
