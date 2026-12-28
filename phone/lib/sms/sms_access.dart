import 'package:flutter/foundation.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/sms/relay/relay_android.dart';
import 'package:suite_phone/sms/sms_android.dart';

const readSms = 'android.permission.READ_SMS';
const sendSms = 'android.permission.SEND_SMS';
const _notifications = 'android.permission.POST_NOTIFICATIONS';
const _ownNumber = 'android.permission.READ_PHONE_NUMBERS';

/// What Android lets Messages do. Only the default app may send and delete, or
/// one that is linked to it.
class SmsAccess extends ChangeNotifier {
  new(this._android, this._sms, this._relay) {
    _relay.states.listen((_) => check());
  }

  final Android _android;
  final SmsAndroid _sms;
  final RelayAndroid _relay;

  /// False until the first [check].
  bool known = false;
  bool isDefault = false;
  bool canRead = false;

  /// Google Messages has accepted this app.
  bool paired = false;

  /// Google Messages sends and deletes for this app.
  bool get linked => paired && !isDefault;

  /// Messages can be sent and deleted here, by whichever way.
  bool get canWrite => isDefault || paired;

  /// The user said no. Android soon stops asking, so that only the system
  /// settings help.
  bool refused = false;

  Future<void> check() async {
    isDefault = await _sms.isDefault();
    paired = await _relay.isPaired();
    canRead = await _android.hasPermissions([readSms]);
    known = true;
    notifyListeners();
  }

  Future<void> becomeDefault() async {
    refused = !await _sms.requestDefault();
    if (!refused) {
      // Without these a new message could not be announced, and the user would
      // be listed in every group.
      await _android.requestPermissions([_notifications, _ownNumber]);
    }
    await check();
  }

  Future<void> allowReading() async {
    // The second is for texts that Google Messages cannot take.
    refused = !await _android.requestPermissions([
      readSms,
      if (paired) sendSms,
    ]);
    await check();
  }
}
