import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/attachment_view.dart';
import 'package:suite_phone/sms/message.dart';

import '../support/pump.dart';
import '../support/sample.dart';
import 'picture_support.dart';

const _beach = Attachment(
  uri: 'content://mms/part/1',
  type: 'image/jpeg',
  name: 'beach.jpg',
);
const _dog = Attachment(
  uri: 'content://mms/part/2',
  type: 'image/jpeg',
  name: 'dog.jpg',
);
const _report = Attachment(
  uri: 'content://mms/part/3',
  type: 'application/pdf',
  name: 'report.pdf',
);

void main() {
  late List<String> log;
  late Future<Uint8List?> Function(String uri) read;

  setUp(() {
    log = [];
    read = (_) async => pixel;
  });

  Widget view(Attachment attachment) => AttachmentView(
    attachment: attachment,
    read: (uri) {
      log.add('read ${uri.split('/').last}');
      return read(uri);
    },
    onOpen: (bytes) => log.add(bytes == null ? 'open file' : 'open picture'),
    onSave: () => log.add('save'),
    onLongPress: () => log.add('menu'),
  );

  Future<void> show(
    WidgetTester tester,
    List<Attachment> attachments, {
    Look look = Look.portrait,
  }) => tester.showInBubble([
    for (final attachment in attachments) view(attachment),
  ], look: look);

  group('a picture', () {
    testWidgets('is shown, opened and held', (tester) async {
      await show(tester, [_beach]);
      await tester.decodePictures();
      expect(find.bySemanticsLabel('Picture beach.jpg'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Picture beach.jpg'));
      await tester.longPress(find.bySemanticsLabel('Picture beach.jpg'));
      expect(log, ['read 1', 'open picture', 'menu']);
    });

    testWidgets('keeps its place while it is read', (tester) async {
      final answer = Completer<Uint8List?>();
      read = (_) => answer.future;
      await show(tester, [_beach]);
      final picture = find.bySemanticsLabel('Picture beach.jpg');
      final before = tester.getRect(picture);
      await tester.tap(picture);
      await tester.longPress(picture);
      expect(log, ['read 1', 'menu'], reason: 'nothing to open yet');
      answer.complete(pixel);
      await tester.pumpAndSettle();
      await tester.decodePictures();
      expect(tester.getRect(picture), before);
    });

    final unreadable = <String, Future<Uint8List?> Function(String uri)>{
      'gone': (_) async => null,
      'refused': (_) async => throw PlatformException(code: 'failed'),
      'broken': (_) async => Uint8List.fromList([1, 2, 3]),
    };
    for (final MapEntry(key: what, value: answer) in unreadable.entries) {
      testWidgets('that is $what becomes a file', (tester) async {
        read = answer;
        await show(tester, [_beach]);
        await tester.decodePictures();
        expect(find.text('beach.jpg'), findsOneWidget);
        expect(find.text('Picture'), findsOneWidget);
        expect(find.byType(ErrorWidget), findsNothing);
        await tester.tapText('beach.jpg');
        await tester.tapTip('Save beach.jpg');
        expect(log, ['read 1', 'open file', 'save']);
      });
    }

    testWidgets('is not read again when the messages are', (tester) async {
      await show(tester, [_beach]);
      await show(tester, [_beach]);
      expect(log, ['read 1']);
    });

    testWidgets('gives way to another one', (tester) async {
      final answers = {
        _beach.uri: Completer<Uint8List?>(),
        _dog.uri: Completer<Uint8List?>(),
      };
      read = (uri) => answers[uri]!.future;
      await show(tester, [_beach]);
      await show(tester, [_dog]);
      answers[_dog.uri]!.complete(pixel);
      answers[_beach.uri]!.complete(null);
      await tester.pumpAndSettle();
      await tester.decodePictures();
      expect(find.bySemanticsLabel('Picture dog.jpg'), findsOneWidget);
      expect(find.text('dog.jpg'), findsNothing, reason: 'the late answer');
    });

    testWidgets('may arrive after the page was closed', (tester) async {
      final answer = Completer<Uint8List?>();
      read = (_) => answer.future;
      await show(tester, [_beach]);
      await show(tester, []);
      answer.complete(pixel);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('a file', () {
    testWidgets('is opened, saved and held', (tester) async {
      await show(tester, [_report]);
      await tester.tapText('report.pdf');
      await tester.tapTip('Save report.pdf');
      await tester.longPress(find.text('report.pdf'));
      expect(log, ['open file', 'save', 'menu']);
    });

    const kinds = {
      'video/3gpp': 'Video',
      'audio/amr': 'Audio',
      'text/x-vCard': 'Contact',
      'text/vcard': 'Contact',
      'text/x-vCalendar': 'Event',
      'text/calendar': 'Event',
      'application/pdf': 'PDF',
      'application/zip': 'File',
    };
    for (final MapEntry(key: type, value: kind) in kinds.entries) {
      testWidgets('of type $type is called $kind', (tester) async {
        await show(tester, [
          Attachment(uri: 'content://mms/part/4', type: type, name: 'x'),
        ]);
        expect(find.text(kind), findsOneWidget);
      });
    }
  });

  for (final look in Look.values) {
    testWidgets('fits ${look.name}', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, [
        _beach,
        _report,
        Attachment(
          uri: 'content://mms/part/5',
          type: 'application/octet-stream',
          name: '${'a very long name ' * 6}.bin',
        ),
      ], look: look);
      await tester.decodePictures();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantics.dispose();
    });
  }
}
