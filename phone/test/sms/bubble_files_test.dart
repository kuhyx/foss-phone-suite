import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/picture_page.dart';

import '../support/pump.dart';
import '../support/sample.dart';
import 'conversation_support.dart';
import 'picture_support.dart';
import 'support/bench.dart';

/// Pictures, other files and messages still to be downloaded, in a
/// conversation.
void main() {
  /// A conversation with one received file.
  Future<(Bench, String)> withFile(
    WidgetTester tester,
    String type,
    String name, {
    bool exists = true,
  }) async {
    final bench = Bench();
    bench.messages.addMms(thread, [(type, name)], date: today());
    final uri = 'content://mms/part/${bench.messages.parts.single['_id']}';
    if (exists) bench.android.files[uri] = pixel;
    await tester.openConversation(bench);
    await tester.decodePictures();
    return (bench, uri);
  }

  group('a picture', () {
    Future<(Bench, String)> withPicture(WidgetTester tester) =>
        withFile(tester, 'image/png', 'cat.png');

    testWidgets('opens on the whole screen, is saved and shared there', (
      tester,
    ) async {
      final (bench, uri) = await withPicture(tester);
      expect(find.text('No text'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Picture cat.png'));
      await tester.pumpAndSettle();
      expect(find.byType(PicturePage), findsOneWidget);
      await tester.tapTip('Save');
      expect(bench.android.saved, pixel);
      expect(find.text('Saved'), findsOneWidget);
      await tester.tapTip('Share');
      expect(bench.sms.log, contains('share $uri image/png cat.png'));
    });

    testWidgets('has the menu of its message', (tester) async {
      final (bench, _) = await withPicture(tester);
      await tester.longPress(find.bySemanticsLabel('Picture cat.png'));
      await tester.pumpAndSettle();
      expect(find.text('Share cat.png'), findsOneWidget);
      expect(find.text('Copy text'), findsNothing);
      await tester.tapText('Save cat.png');
      expect(bench.android.saved, pixel);
    });
  });

  group('a file', () {
    testWidgets('is opened by another app', (tester) async {
      final (bench, uri) = await withFile(tester, 'application/pdf', 'a.pdf');
      await tester.tapText('a.pdf');
      expect(bench.sms.log, contains('openFile $uri application/pdf a.pdf'));
      bench.sms.failing['openFile'] = 'No app can open it.';
      await tester.tapText('a.pdf');
      expect(find.textContaining('No app can open it.'), findsOneWidget);
    });

    testWidgets('is saved, and nothing is said when the user backs out', (
      tester,
    ) async {
      final (bench, _) = await withFile(tester, 'application/pdf', 'a.pdf');
      bench.android.savesDocument = false;
      await tester.tapTip('Save a.pdf');
      expect(find.text('Saved'), findsNothing);
      bench.android.savesDocument = true;
      await tester.tapTip('Save a.pdf');
      expect(find.text('Saved'), findsOneWidget);
    });

    testWidgets('that is gone cannot be saved', (tester) async {
      final (bench, _) = await withFile(
        tester,
        'application/pdf',
        'a.pdf',
        exists: false,
      );
      await tester.tapTip('Save a.pdf');
      expect(bench.android.saved, isNull);
      expect(find.textContaining('no longer on this phone'), findsOneWidget);
    });

    testWidgets('says when it cannot be saved', (tester) async {
      final (bench, _) = await withFile(tester, 'application/pdf', 'a.pdf');
      bench.android.failing.add('readBytes');
      await tester.tapTip('Save a.pdf');
      expect(find.textContaining('Could not save the file'), findsOneWidget);
    });
  });

  group('a message not downloaded yet', () {
    testWidgets('is downloaded', (tester) async {
      final bench = Bench();
      final id = bench.messages.addMms(
        thread,
        [],
        messageType: 130,
        date: today(),
      );
      await tester.openConversation(bench);
      expect(find.text('No text'), findsNothing);
      expect(find.text('Message not downloaded'), findsOneWidget);
      await tester.tapText('Download');
      expect(bench.sms.log, contains('download content://mms/$id'));
      bench.messages.mms.single['m_type'] = 132;
      bench.messages.parts.add({
        '_id': 99,
        'mid': id,
        'ct': 'text/plain',
        'text': 'Here it is',
      });
      await tester.storedMessagesChanged(bench);
      expect(find.text('Here it is'), findsOneWidget);
      expect(find.text('Message not downloaded'), findsNothing);
    });

    testWidgets('says when the download cannot start', (tester) async {
      final bench = Bench();
      bench.sms.failing['download'] = 'Mobile data is off.';
      bench.messages.addMms(thread, [], messageType: 130, date: today());
      await tester.openConversation(bench);
      await tester.tapText('Download');
      expect(find.textContaining('Mobile data is off.'), findsOneWidget);
    });

    testWidgets('cannot be forwarded', (tester) async {
      final bench = Bench();
      bench.messages.addMms(thread, [], messageType: 130, date: today());
      await tester.openConversation(bench);
      await tester.choose('Message not downloaded', 'Details');
      expect(find.textContaining('Multimedia message'), findsOneWidget);
      await tester.tapText('Close');
      await tester.longPress(find.text('Message not downloaded'));
      await tester.pumpAndSettle();
      expect(find.text('Forward'), findsNothing);
      expect(find.text('Delete'), findsOneWidget);
    });
  });
}
