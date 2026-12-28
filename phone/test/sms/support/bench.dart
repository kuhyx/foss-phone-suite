import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/features.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/sms/messaging.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/sms_access.dart';

import '../../support/fake_android.dart';
import '../../support/pump.dart';
import '../../support/sample.dart';
import 'fake_relay.dart';
import 'fake_sms_android.dart';
import 'messages.dart';

const anna = '+48600100200';
const jan = '+48700200300';

/// An icon that says something, such as "Pinned" or "Unread".
Finder mark(String label) => find.byWidgetPredicate(
  (widget) => widget is Icon && widget.semanticLabel == label,
);

/// A phone with contacts and a message database.
class Bench {
  new({bool isDefault = true, bool canRead = true, bool isPaired = false}) {
    android.granted.addAll([
      'android.permission.READ_CONTACTS',
      'android.permission.WRITE_CONTACTS',
      if (canRead) readSms,
    ]);
    sms.isRole = isDefault;
    relay.paired = isPaired;
    messages = FakeMessages(android);
  }

  final android = FakeAndroid()..sampleContacts();
  final sms = FakeSmsAndroid();
  final relay = FakeRelay();
  late final FakeMessages messages;
  late final Messaging messaging = smsMessaging(sms, relay);
}

extension OpenSms on WidgetTester {
  /// Shows the Messages tab.
  Future<void> openInbox(
    Bench bench, {
    Look look = Look.portrait,
    VoidCallback? show,
  }) async {
    final services = await open(
      bench.android,
      (services) => bench.messaging.tab!(services, show ?? () {}),
      look: look,
      messaging: bench.messaging,
      settle: false,
    );
    await services.directory.reload();
    await pumpAndSettle();
  }

  /// Shows [page], which works with a prepared [Sms].
  Future<Sms> openSms(
    Bench bench,
    Widget Function(Sms sms) page, {
    Look look = Look.portrait,
  }) async {
    final services = Services(bench.android, messaging: bench.messaging);
    final sms = Sms(services, bench.sms, bench.relay);
    await sms.prepare();
    await services.directory.reload();
    await open(bench.android, (_) => page(sms), look: look);
    return sms;
  }
}
