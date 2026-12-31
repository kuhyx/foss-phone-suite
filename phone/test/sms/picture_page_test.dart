import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/picture_page.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';
import 'picture_support.dart';

const _beach = Attachment(
  uri: 'content://mms/part/1',
  type: 'image/jpeg',
  name: 'beach.jpg',
);

Finder get _picture => find.bySemanticsLabel('Picture beach.jpg');

void main() {
  late List<String> log;

  setUp(() => log = []);

  Future<void> show(
    WidgetTester tester, {
    Uint8List? bytes,
    Attachment attachment = _beach,
    Look look = Look.portrait,
  }) async {
    await tester.openAction(
      FakeAndroid(),
      (context, _) => pushPage(
        context,
        PicturePage(
          attachment: attachment,
          bytes: bytes ?? pixel,
          onSave: () => log.add('save'),
          onShare: () => log.add('share'),
        ),
      ),
      look: look,
    );
    await tester.tapText('go');
    await tester.decodePictures();
  }

  testWidgets('shows a picture to save and share, and closes', (tester) async {
    await show(tester);
    expect(_picture, findsOneWidget);
    expect(find.text('beach.jpg'), findsOneWidget);
    await tester.tapTip('Save');
    await tester.tapTip('Share');
    expect(log, ['save', 'share']);
    await tester.systemBack();
    expect(_picture, findsNothing);
  });

  testWidgets('has no top bar and light icons over the dark', (tester) async {
    await show(tester);
    expect(find.byType(AppBar), findsNothing);
    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find
          .ancestor(
            of: _picture,
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .first,
    );
    expect(region.value.statusBarIconBrightness, Brightness.light);
  });

  testWidgets('a double tap goes to that place and back', (tester) async {
    await show(tester);
    final whole = tester.getRect(_picture);
    final place = whole.topLeft + const Offset(100, 200);

    Future<void> doubleTap() async {
      await tester.tapAt(place);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(place);
      await tester.pumpAndSettle();
    }

    await doubleTap();
    final zoomed = tester.getRect(_picture);
    expect(zoomed.width, closeTo(whole.width * 2.5, 0.1));
    // What was under the finger stays there.
    expect(place.dx - zoomed.left, closeTo(100 * 2.5, 0.1));
    expect(place.dy - zoomed.top, closeTo(200 * 2.5, 0.1));

    await doubleTap();
    expect(tester.getRect(_picture), whole);
  });

  testWidgets('two fingers zoom and one moves it', (tester) async {
    await show(tester);
    final whole = tester.getRect(_picture);
    final left = await tester.startGesture(whole.center - const Offset(20, 0));
    final right = await tester.startGesture(whole.center + const Offset(20, 0));
    for (var i = 0; i < 5; i++) {
      await left.moveBy(const Offset(-20, 0));
      await right.moveBy(const Offset(20, 0));
      await tester.pump();
    }
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    final zoomed = tester.getRect(_picture);
    expect(zoomed.width, greaterThan(whole.width * 2));

    await tester.dragFrom(whole.center, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(_picture).left, greaterThan(zoomed.left));
  });

  testWidgets('says what to do with an unreadable one', (tester) async {
    await show(tester, bytes: Uint8List.fromList([1, 2, 3]));
    expect(find.text('Unshowable'), findsOneWidget);
    expect(find.byType(ErrorWidget), findsNothing);
    await tester.tapTip('Share');
    expect(log, ['share']);
  });

  for (final look in Look.values) {
    testWidgets('fits ${look.name}', (tester) async {
      final semantics = tester.ensureSemantics();
      final attachment = Attachment(
        uri: 'content://mms/part/1',
        type: 'image/jpeg',
        name: '${'a very long name ' * 6}.jpg',
      );
      await show(tester, look: look, attachment: attachment);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await tester.systemBack();
      await show(
        tester,
        look: look,
        attachment: attachment,
        bytes: Uint8List.fromList([4, 5, 6]),
      );
      expect(find.text('Unshowable'), findsOneWidget);
      semantics.dispose();
    });
  }
}
