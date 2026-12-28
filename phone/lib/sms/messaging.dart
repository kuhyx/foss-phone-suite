import 'package:suite_phone/app/features.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/sms/decline.dart';
import 'package:suite_phone/sms/open.dart';
import 'package:suite_phone/sms/relay/relay_android.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/sms_android.dart';
import 'package:suite_phone/sms/threads_page.dart';

/// Text messages as a part of the phone app.
Messaging smsMessaging(SmsAndroid android, RelayAndroid relay) {
  Sms? made;
  Sms of(Services services) => made ??= Sms(services, android, relay);
  return Messaging(
    write: (context, services, to) async {
      final sms = of(services);
      await sms.prepare();
      if (context.mounted) await writeTo(context, sms, [to]);
    },
    tab: (services, show) => ThreadsPage(sms: of(services), show: show),
    declineWithText: (context, services, number, {required decline}) =>
        declineWithText(context, of(services), number, decline: decline),
  );
}
