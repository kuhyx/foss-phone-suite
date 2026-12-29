import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/app/features.dart' as features;
import 'package:suite_phone/app/features.dart' show Messaging;
import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/calls/ratings.dart';
import 'package:suite_phone/calls/spam.dart';
import 'package:suite_phone/contacts/blocked_store.dart';
import 'package:suite_phone/contacts/contact_store.dart';
import 'package:suite_phone/contacts/directory.dart';

/// What the screens work with.
class Services {
  new(this.android, {this.messaging = features.messaging})
    : contacts = ContactStore(android),
      log = CallLogStore(android),
      blocked = BlockedStore(android),
      spam = SpamStore(android),
      ratings = RatingStore(android),
      directory = ContactDirectory(android);

  final Android android;
  final Messaging messaging;
  final ContactStore contacts;
  final CallLogStore log;
  final BlockedStore blocked;
  final SpamStore spam;
  final RatingStore ratings;
  final ContactDirectory directory;

  Future<void> message(BuildContext context, String number) => attempt(
    context,
    'write a message',
    () => messaging.write(context, this, number),
  );
}
