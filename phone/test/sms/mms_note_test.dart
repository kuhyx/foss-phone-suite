import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/mms_note.dart';

import '../support/pump.dart';
import 'picture_support.dart';

const _tip = 'Get this message from the network';

void main() {
  final now = DateTime(2026, 12, 23, 14);
  late int downloads;

  setUp(() => downloads = 0);

  MmsNote note(DownloadState state, {DateTime? expires, int size = 0}) =>
      MmsNote(
        message: Message(
          copies: const [Copy('content://mms/1', '', MessageState.received)],
          threadId: 7,
          date: now,
          text: '',
          isMms: true,
          download: state,
          expires: expires,
          size: size,
        ),
        now: now,
        onDownload: () => downloads++,
      );

  testWidgets('one that waits says what it is and downloads', (tester) async {
    await tester.showInBubble([
      note(
        DownloadState.waiting,
        expires: DateTime(2026, 12, 24, 9, 30),
        size: 45 * 1024,
      ),
    ]);
    expect(find.text('Message not downloaded'), findsOneWidget);
    expect(
      find.text('45 KB\nAvailable until Thu 24 Dec, 9:30 AM'),
      findsOneWidget,
    );
    await tester.tapText('Download');
    expect(downloads, 1);
  });

  testWidgets('one without details still downloads', (tester) async {
    await tester.showInBubble([note(DownloadState.waiting)]);
    expect(find.byType(Text), findsNWidgets(2));
    await tester.tapTip(_tip);
    expect(downloads, 1);
  });

  testWidgets('one on its way can be asked for again', (tester) async {
    await tester.showInBubble([note(DownloadState.running)]);
    expect(find.text('Downloading…'), findsOneWidget);
    await tester.tapText('Try again');
    expect(downloads, 1);
  });

  testWidgets('one that failed says what to do', (tester) async {
    await tester.showInBubble([note(DownloadState.failed)]);
    expect(find.text('Could not download this message'), findsOneWidget);
    expect(find.text('Turn on mobile data, then try again.'), findsOneWidget);
    await tester.tapText('Try again');
    expect(downloads, 1);
  });

  testWidgets('one that is gone cannot be downloaded', (tester) async {
    await tester.showInBubble([
      note(DownloadState.gone, expires: DateTime(2026, 12, 24)),
    ]);
    expect(find.text('This message is no longer available'), findsOneWidget);
    expect(find.text('Ask for it to be sent again.'), findsOneWidget);
    expect(find.byTooltip(_tip), findsNothing);
    expect(find.textContaining('Available until'), findsNothing);
  });

  for (final state in [
    DownloadState.waiting,
    DownloadState.running,
    DownloadState.failed,
  ]) {
    testWidgets('one past its time is expired, ${state.name}', (tester) async {
      await tester.showInBubble([
        note(state, expires: now.subtract(const Duration(minutes: 1))),
      ]);
      expect(find.text('This message has expired'), findsOneWidget);
      expect(find.byTooltip(_tip), findsNothing);
    });
  }

  for (final look in Look.values) {
    testWidgets('fits ${look.name}', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.showInBubble([
        for (final state in DownloadState.values)
          note(state, expires: DateTime(2027), size: 3 << 19),
      ], look: look);
      expect(find.textContaining('1.5 MB'), findsWidgets);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantics.dispose();
    });
  }
}
