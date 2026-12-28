import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/attach.dart';
import 'package:suite_phone/sms/outgoing.dart';
import 'package:suite_phone/sms/sms.dart';

import '../support/pump.dart';
import 'support/bench.dart';

void main() {
  testWidgets('a shared file that is gone does not hold up the others', (
    tester,
  ) async {
    final bench = Bench()..sms.failing['fileInfo'] = 'Choose it again.';
    var files = <OutgoingFile>[];
    await tester.openAction(bench.android, (context, services) async {
      final sms = Sms(services, bench.sms, bench.relay);
      files = await describeFiles(context, sms, ['content://p/1']);
      bench.sms.failing.clear();
      files += await describeFiles(context, sms, ['content://p/2']);
    });
    await tester.tapText('go');
    expect(
      find.text('Could not attach a file. Choose it again.'),
      findsOneWidget,
    );
    expect([for (final file in files) file.uri], ['content://p/2']);
  });
}
