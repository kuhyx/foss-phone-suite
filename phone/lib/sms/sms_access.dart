import 'package:flutter/foundation.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/sms/sms_android.dart';

const readSms = 'android.permission.READ_SMS';
const _notifications = 'android.permission.POST_NOTIFICATIONS';

/// What Android lets Messages do. Only the default app may send and delete.
class SmsAccess extends ChangeNotifier {
  new(this._android, this._sms);

  final Android _android;
  final SmsAndroid _sms;

  /// False until the first [check].
  bool known = false;
  bool isDefault = false;
  bool canRead = false;

  /// The user said no. Android soon stops asking, so that only the system
  /// settings help.
  bool refused = false;

  Future<void> check() async {
    isDefault = await _sms.isDefault();
    canRead = await _android.hasPermissions([readSms]);
    known = true;
    notifyListeners();
  }

  Future<void> becomeDefault() async {
    refused = !await _sms.requestDefault();
    if (!refused) {
      // Without this a new message could not be announced.
      await _android.requestPermissions([_notifications]);
    }
    await check();
  }

  Future<void> allowReading() async {
    refused = !await _android.requestPermissions([readSms]);
    await check();
  }
}
