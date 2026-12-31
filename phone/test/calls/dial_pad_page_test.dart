import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/calls/dial_pad_page.dart';
import 'package:suite_phone/calls/dialer.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

void main() {
  late FakeAndroid android;

  setUp(
    () => android = FakeAndroid()
      ..sampleContacts()
      ..granted.addAll([
        callPhone,
        readPhoneState,
        'android.permission.READ_CONTACTS',
      ]),
  );

  Future<void> show(
    WidgetTester tester, {
    String number = '',
    Look look = Look.portrait,
  }) => tester.open(
    android,
    (services) => DialPadPage(services: services, number: number),
    look: look,
  );

  TextEditingController field(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!;

  Future<void> type(WidgetTester tester, String keys) async {
    for (final key in keys.split('')) {
      await tester.tapText(key);
    }
  }

  final erase = find.byIcon(Icons.backspace);

  testWidgets('the number stands in a plain field', (tester) async {
    await show(tester);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.style, isNull);
    expect(
      tester
          .widget<InputDecorator>(find.byType(InputDecorator))
          .decoration
          .filled,
      isTrue,
    );
  });

  testWidgets('types a number and calls it', (tester) async {
    await show(tester);
    await type(tester, '*100#');
    await tester.tapTip('Call');
    expect(android.log.last, 'placeCall *100#');
  });

  testWidgets('a number from a link waits for the call button', (tester) async {
    await show(tester, number: '+48 600');
    expect(field(tester).text, '+48 600');
    expect(android.log.where((entry) => entry.contains('all ')), isEmpty);
    await type(tester, '1');
    expect(field(tester).text, '+48 6001');
    await tester.tapTip('Call');
    expect(android.log.last, 'placeCall +48 6001');
  });

  testWidgets('holding 0 types + and holding 1 calls voicemail', (
    tester,
  ) async {
    await show(tester);
    await tester.longPress(find.text('0'));
    await tester.pumpAndSettle();
    expect(field(tester).text, '+');
    await tester.longPress(find.text('1'));
    await tester.pumpAndSettle();
    expect(field(tester).text, '+');
    expect(android.log.last, 'callVoicemail');
  });

  testWidgets('erases one digit, or all when held', (tester) async {
    await show(tester, number: '12345');
    await tester.tapOn(erase);
    expect(field(tester).text, '1234');
    await tester.longPress(erase);
    await tester.pumpAndSettle();
    expect(field(tester).text, isEmpty);
    await tester.tapOn(erase);
    expect(field(tester).text, isEmpty);
  });

  testWidgets('edits at the cursor and over a selection', (tester) async {
    await show(tester, number: '12345');
    field(tester).selection = const TextSelection.collapsed(offset: 2);
    await type(tester, '9');
    expect(field(tester).text, '129345');
    await tester.tapOn(erase);
    expect(field(tester).text, '12345');
    field(tester).selection = const TextSelection(
      baseOffset: 1,
      extentOffset: 4,
    );
    await tester.tapOn(erase);
    expect(field(tester).text, '15');
  });

  testWidgets('still edits at the cursor after the field lost the focus', (
    tester,
  ) async {
    await show(tester, number: '12345');
    field(tester).selection = const TextSelection.collapsed(offset: 2);
    tester.testTextInput.closeConnection();
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    expect(
      tester
          .state<EditableTextState>(find.byType(EditableText))
          .widget
          .focusNode
          .hasFocus,
      isFalse,
    );
    await type(tester, '9');
    expect(field(tester).text, '129345');
    await tester.tapOn(erase);
    expect(field(tester).text, '12345');
  });

  testWidgets('drops what is not part of a number from a paste', (
    tester,
  ) async {
    await show(tester);
    await tester.enterText(find.byType(TextField), 'tel: +48 600x1');
    expect(field(tester).text, ' +48 6001');
  });

  testWidgets('calls on the Enter key of a keyboard', (tester) async {
    await show(tester, number: '600');
    await tester.showKeyboard(find.byType(TextField));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(android.log.last, 'placeCall 600');
  });

  testWidgets('suggests contacts by the letters on the keys', (tester) async {
    await show(tester);
    expect(find.text('Anna Nowak'), findsNothing);
    await type(tester, '2662'); // ANNA
    expect(find.text('Łukasz'), findsNothing);
    await tester.tapText('Anna Nowak');
    expect(android.log.last, 'placeCall 600 100 200');
  });

  testWidgets('suggests contacts by a part of their number', (tester) async {
    await show(tester);
    await type(tester, '7002');
    expect(find.text('+48 700 200 300'), findsOneWidget);
    expect(find.text('Anna Nowak'), findsNothing);
    await tester.tapText('Łukasz');
    expect(android.log.last, 'placeCall +48 700 200 300');
  });

  testWidgets('draws no bar and no back button in landscape', (tester) async {
    await show(tester, look: Look.landscape);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    await type(tester, '2662');
    expect(find.text('Anna Nowak'), findsOneWidget);
  });

  testWidgets('empties after it placed a call', (tester) async {
    await show(tester);
    await type(tester, '600');
    await tester.tapTip('Call');
    expect(android.log.last, 'placeCall 600');
    expect(field(tester).text, isEmpty);
  });

  testWidgets('empties after a call to a suggested contact', (tester) async {
    await show(tester);
    await type(tester, '2662');
    await tester.tapText('Anna Nowak');
    expect(field(tester).text, isEmpty);
  });

  testWidgets('empties after it placed an emergency call', (tester) async {
    android.isDialer = true;
    await show(tester, number: '112');
    await tester.tapTip('Call');
    expect(field(tester).text, isEmpty);
  });

  testWidgets('keeps the number when the SIM choice is cancelled', (
    tester,
  ) async {
    android.simList = const [Sim('a', 'One'), Sim('b', 'Two')];
    await show(tester, number: '600');
    await tester.tapTip('Call');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('SIM'), findsNothing);
    expect(field(tester).text, '600');
  });

  testWidgets('keeps the number when only the other phone app opened', (
    tester,
  ) async {
    android.failing.add('placeCall');
    await show(tester, number: '600');
    await tester.tapTip('Call');
    expect(android.log.last, 'systemDial 600');
    expect(field(tester).text, '600');
  });

  testWidgets('keeps an emergency number the other phone app got', (
    tester,
  ) async {
    await show(tester, number: '112');
    await tester.tapTip('Call');
    expect(android.log.last, 'systemDial 112');
    expect(field(tester).text, '112');
  });

  testWidgets('keeps a code that is not a call', (tester) async {
    await show(tester, number: '*#*#4636#*#*');
    await tester.tapTip('Call');
    expect(field(tester).text, '*#*#4636#*#*');
  });

  testWidgets('a call that outlives the page does no harm', (tester) async {
    final answer = Completer<void>();
    android.waitFor['placeCall'] = answer.future;
    await show(tester, number: '600');
    await tester.tapTip('Call');
    await tester.pumpWidget(const SizedBox());
    answer.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
