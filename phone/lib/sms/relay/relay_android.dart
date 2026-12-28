import 'package:suite_phone/sms/sms_android.dart';

/// Whether a plain SMS can go instead after the error [code]: nothing was sent,
/// and Google Messages is out of reach.
bool plainInstead(String? code) =>
    const {'offline', 'unpaired', 'not_default'}.contains(code);

/// The link to Google Messages, which sends for this app.
///
/// Android lets no other app send RCS, but Google Messages sends for a "web
/// client" that is linked to it. Kotlin (`RelayPlugin.kt`) passes these calls
/// to `phone/relay`, over the method channel [channelName]. Reading needs none
/// of it: Google Messages stores its messages in Android's database.
///
/// Errors are as in [SmsAndroid], with these codes. Only after `maybe_sent`
/// may something have been sent.
/// - `offline`: Google Messages or its server does not answer
/// - `unpaired`: there is no link (any more)
/// - `not_default`: Google Messages is not the default SMS app
/// - `maybe_sent`: the message went out and nobody confirmed it
/// - `not_found`: Google Messages does not have that conversation or message
/// - `no_sim`, `failed`
abstract interface class RelayAndroid {
  static const channelName = 'suite_phone/relay';

  /// Method `isPaired`, no arguments, returns bool.
  Future<bool> isPaired();

  /// Opens Google's sign-in page and asks Google Messages to accept this app.
  /// Returns the emoji to tap there, or null when the user closed the page.
  ///
  /// Method `signIn`, no arguments, returns String?.
  Future<String?> signIn();

  /// Waits until the user has tapped the emoji of [signIn], which links the
  /// app. Method `confirm`, no arguments.
  Future<void> confirm();

  /// Ends the waiting of [confirm] with an error. Method `stopPairing`, no
  /// arguments.
  Future<void> stopPairing();

  /// Ends the link on both sides. Method `unpair`, no arguments.
  Future<void> unpair();

  /// Sends one message to all numbers together, as RCS where everyone has it
  /// and as SMS or MMS otherwise.
  ///
  /// Method `send`:
  /// ```text
  /// {numbers: List<String>, text: String,
  ///  files: List<{bytes: ByteArray, type: String, name: String}>}
  /// ```
  Future<void> send({
    required List<String> numbers,
    required String text,
    List<MmsPart> files = const [],
  });

  /// Method `markRead`, `{numbers: List<String>}`.
  Future<void> markRead(List<String> numbers);

  /// Method `deleteThread`, `{numbers: List<String>}`.
  Future<void> deleteThread(List<String> numbers);

  /// Deletes the message of that [date] (in milliseconds) and [text].
  ///
  /// Method `deleteMessage`:
  /// ```text
  /// {numbers: List<String>, date: int, text: String}
  /// ```
  Future<void> deleteMessage(
    List<String> numbers, {
    required DateTime date,
    required String text,
  });

  /// Sends an SMS to each number without Google Messages, which any app may.
  /// Android stores it itself.
  ///
  /// Method `sendPlain`, `{numbers: List<String>, text: String}`.
  Future<void> sendPlain(List<String> numbers, String text);

  /// Opens Android's list of default apps, where Google Messages can become
  /// the messages app. Method `openDefaultApps`, no arguments.
  Future<void> openDefaultApps();

  /// Opens Google Messages, where the emoji of [signIn] waits for a tap.
  /// Method `openGoogleMessages`, no arguments.
  Future<void> openGoogleMessages();

  /// Event `state` with a String: `paired`, `unpaired`, `silent` (Google
  /// Messages stopped answering) or `back`.
  Stream<String> get states;
}
