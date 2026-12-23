import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/sms_android.dart';

import '../support/pump.dart';
import 'support/bench.dart';

void main() {
  Future<void> go(WidgetTester tester, Bench bench) async {
    await tester.openAction(
      bench.android,
      (context, services) => bench.messaging.write(context, services, anna),
    );
    await tester.tapText('go');
  }

  testWidgets('the message button opens the conversation', (tester) async {
    final bench = Bench();
    bench.sms.threads[anna] = 7;
    bench.messages
      ..addThread(7, [anna])
      ..addSms(7, 'See you at six');
    await go(tester, bench);
    expect(find.text('See you at six'), findsOneWidget);
  });

  testWidgets('a text is written and sent', (tester) async {
    final bench = Bench();
    bench.sms.threads[anna] = 7;
    await go(tester, bench);
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    await tester.tapTip('Send');
    expect(bench.sms.log, contains('sendText 7 $anna "Hello" null'));
    expect(find.text('Hello'), findsNothing);
  });

  testWidgets('without any access the other app writes', (tester) async {
    final bench = Bench(isDefault: false, canRead: false);
    await go(tester, bench);
    expect(bench.android.log, contains('openUri sms:%2B48600100200'));
  });

  testWidgets('a notification opens its conversation', (tester) async {
    final bench = Bench();
    bench.sms.launch = const SmsLaunch(threadId: 7);
    bench.messages
      ..addThread(7, [anna], snippet: 'See you')
      ..addSms(7, 'See you at six');
    var shown = false;
    await tester.openInbox(bench, show: () => shown = true);
    expect(shown, isTrue);
    expect(find.text('See you at six'), findsOneWidget);
    expect(find.text('Anna Nowak'), findsOneWidget);
  });
}
