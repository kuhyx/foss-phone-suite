import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/contacts/contact_store.dart';
import 'package:suite_phone/sms/conversation_page.dart';
import 'package:suite_phone/sms/new_message_page.dart';
import 'package:suite_phone/sms/outgoing.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/sms_android.dart';

import '../support/pump.dart';
import 'support/bench.dart';

const _pdf = FileInfo(type: 'application/pdf', name: 'a.pdf', size: 9);
const List<OutgoingFile> twoFiles = [
  (uri: 'content://f/1', info: _pdf),
  (uri: 'content://f/2', info: _pdf),
];

/// The list of Messages with the new message page above it, as in the app.
class Start extends StatelessWidget {
  const new(this.sms, this.text, this.files, {super.key});

  final Sms sms;
  final String text;
  final List<OutgoingFile> files;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => pushPage(
          context,
          NewMessagePage(sms: sms, text: text, files: files),
        ),
        child: const Text('go'),
      ),
    ),
  );
}

final Finder field = find.byType(TextField);
final Finder conversation = find.byType(ConversationPage);

ConversationPage shown(WidgetTester tester) => tester.widget(conversation);

Future<Sms> start(
  WidgetTester tester,
  Bench bench, {
  String text = '',
  List<OutgoingFile> files = const [],
  Look look = Look.portrait,
}) async {
  final sms = await tester.openSms(
    bench,
    (sms) => Start(sms, text, files),
    look: look,
  );
  if (sms.access.canRead) await sms.inbox.reload();
  await tester.tapText('go');
  return sms;
}

/// Anna also has a number at work and shares the one at home with Łukasz.
Bench family() => Bench()
  ..android.tables[phonesUri] = const [
    {'contact_id': 1, 'data1': '600 100 200'},
    {'contact_id': 1, 'data1': '+48600100200'},
    {'contact_id': 1, 'data1': '601 000 000'},
    {'contact_id': 1, 'data1': '22 100 20 30'},
    {'contact_id': 2, 'data1': '+48 22 100 20 30'},
    {'contact_id': 2, 'data1': '+48 700 200 300'},
  ];

Future<void> search(WidgetTester tester, String text) async {
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester) async {
  await tester.testTextInput.receiveAction(TextInputAction.go);
  await tester.pumpAndSettle();
}
