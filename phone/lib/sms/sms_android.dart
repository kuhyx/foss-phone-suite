import 'dart:typed_data';

/// A SIM that can send messages.
class SmsSim {
  const new(this.id, this.label, {this.isDefault = false});

  /// Android's subscription id.
  final int id;
  final String label;
  final bool isDefault;
}

/// One picture or file of an MMS that is about to be sent.
class MmsPart {
  const new({required this.bytes, required this.type, required this.name});

  final Uint8List bytes;

  /// MIME type, such as `image/jpeg`.
  final String type;
  final String name;
}

/// What is known about a file another app shared or the user picked.
class FileInfo {
  const new({required this.type, required this.name, required this.size});

  final String type;
  final String name;

  /// In bytes, -1 when the other app does not say.
  final int size;
}

/// What a link, another app or a notification asked Messages to open.
class SmsLaunch {
  const new({
    this.link = '',
    this.text = '',
    this.files = const [],
    this.threadId,
  });

  final String link;
  final String text;
  final List<String> files;
  final int? threadId;

  bool get isEmpty =>
      link.isEmpty && text.isEmpty && files.isEmpty && threadId == null;
}

/// Everything Messages asks of Android beyond the shared `Android` interface.
///
/// `ChannelSmsAndroid` sends these over the method channel [channelName]; the
/// names, arguments and results below are the contract with Kotlin. Reading
/// messages, marking them read and deleting them do not need Kotlin of their
/// own: Dart does that with `Android.query` and `Android.batch`.
///
/// Conventions
/// - "no arguments" means `call.arguments` is null; otherwise it is a map with
///   exactly the listed keys. Keys marked `?` are always present and may be
///   null. A Dart `int` arrives as Int or Long: read it as `Number`.
/// - "returns nothing" means `result.success(null)`.
/// - Work that touches a provider, the network or a file runs off the main
///   thread. Results and events are delivered on the main thread.
/// - Errors are `result.error(code, message, null)`. The message is one short
///   English sentence with a full stop that says what to do, because the user
///   sees it. Codes:
///   - `not_default`: the app does not hold the SMS role and the call needs it
///   - `no_sim`: there is no active SIM, or the asked one is gone
///   - `not_found`: the row or file does not exist (any more)
///   - `failed`: anything else
/// - `sendText`, `sendMms` and `retry` may throw only while nothing was
///   written. Once the row exists they succeed, and what happened to the
///   message is read from the row. So an error always means "still in the
///   text field" and never "maybe sent".
abstract interface class SmsAndroid {
  static const channelName = 'suite_phone/sms';

  /// Whether this app is the default SMS app.
  ///
  /// Method `isDefault`, no arguments, returns bool.
  Future<bool> isDefault();

  /// Shows Android's dialog that offers the SMS role.
  ///
  /// Method `requestDefault`, no arguments, returns bool: whether the app
  /// holds the role once the dialog is closed (true at once if it already
  /// does, false when the device has no such role).
  Future<bool> requestDefault();

  /// The active SIMs, in slot order.
  ///
  /// Method `sims`, no arguments, returns a list of maps
  /// `{id: int, label: String, isDefault: bool}`. `id` is the subscription id
  /// and `isDefault` marks the default SIM for SMS. Without READ_PHONE_STATE or
  /// without a SIM the list is empty; that is not an error.
  Future<List<SmsSim>> sims();

  /// The conversation with exactly these people, created if there is none.
  ///
  /// Method `threadFor`, `{numbers: List<String>}`, returns int
  /// (`Telephony.Threads.getOrCreateThreadId`). Errors: `failed`.
  Future<int> threadFor(List<String> numbers);

  /// Sends one SMS to each number.
  ///
  /// Method `sendText`, returns a list with the row URI (`content://sms/<id>`)
  /// for each number, in order. `simId` null means the default SIM. Arguments:
  /// ```text
  /// {threadId: int, numbers: List<String>, text: String, simId: int?,
  ///  deliveryReport: bool}
  /// ```
  ///
  /// For each number a row is written to `content://sms` BEFORE sending:
  /// `address`, `body`, `thread_id` = threadId, `type` 4 (outbox), `read` 1,
  /// `seen` 1, `sub_id`, `status` 32 when a delivery report is wanted, else -1,
  /// and `date` in milliseconds. `date` is the SAME value in all rows of one
  /// call: Dart shows rows of one thread with equal date and body as a single
  /// message to a group.
  ///
  /// Then, as the sent results come in: any failed part sets `type` 5 and
  /// `error_code` to the `SmsManager.RESULT_*` code; the last part succeeding
  /// sets `type` 2 only while it is still 4. A delivery report sets `status`
  /// 0 (delivered) or 64 (failed).
  /// Errors: `not_default`, `no_sim`, `failed`.
  Future<List<String>> sendText({
    required int threadId,
    required List<String> numbers,
    required String text,
    required bool deliveryReport,
    int? simId,
  });

  /// Sends one MMS to all numbers together.
  ///
  /// Method `sendMms`, returns the row URI (`content://mms/<id>`). `text` may
  /// be empty and `parts` may be empty, but not both. Kotlin adds the text as a
  /// UTF-8 `text/plain` part and the SMIL part. Arguments:
  /// ```text
  /// {threadId: int, numbers: List<String>, text: String, simId: int?,
  ///  parts: List<{bytes: ByteArray, type: String, name: String}>}
  /// ```
  ///
  /// The row is persisted with `msg_box` 4 (outbox), `m_type` 128 and `read` 1
  /// before sending; the result sets `msg_box` 2 (sent) or 5 (failed).
  /// Errors: `not_default`, `no_sim`, `failed`.
  Future<String> sendMms({
    required int threadId,
    required List<String> numbers,
    required String text,
    required List<MmsPart> parts,
    int? simId,
  });

  /// Sends a message again from its own row, without writing a new one.
  ///
  /// Method `retry`, `{uri: String}` with `content://sms/<id>` or
  /// `content://mms/<id>`, returns nothing. The row goes back to the outbox
  /// (`type` 4 or `msg_box` 4) with `date` set to now, and then as in
  /// [sendText] or [sendMms], on the row's own `sub_id`.
  /// Errors: `not_default`, `no_sim`, `not_found`, `failed`.
  Future<void> retry(String uri);

  /// Fetches an announced MMS that is not downloaded yet.
  ///
  /// Method `download`, `{uri: String}`, the `content://mms/<id>` row with
  /// `m_type` 130. Returns nothing once the download has STARTED. Kotlin keeps
  /// the row's `st` column current, also for its own automatic downloads: 129
  /// while downloading, 130 after a failure that may be tried again, 135 when
  /// the message is gone for good. When it worked, the retrieved message
  /// (`m_type` 132, inbox) replaces the row.
  /// Errors: `not_default`, `not_found`, `failed`.
  Future<void> download(String uri);

  /// The largest MMS the carrier takes, in bytes.
  ///
  /// Method `maxMmsSize`, `{simId: int?}`, returns int
  /// (`SmsManager.MMS_CONFIG_MAX_MESSAGE_SIZE`, 307200 when not set).
  Future<int> maxMmsSize({int? simId});

  /// Lets the user choose pictures in Android's photo picker.
  ///
  /// Method `pickPictures`, no arguments, returns a list of `content://` URIs,
  /// empty when the user backs out. The URIs stay readable while the app
  /// runs. Errors: `failed`.
  Future<List<String>> pickPictures();

  /// Lets the user choose files of any type in Android's file picker.
  ///
  /// Method `pickFiles`, no arguments, returns as [pickPictures]
  /// (`ACTION_OPEN_DOCUMENT`, `*/*`, openable, several at once).
  /// Errors: `failed`.
  Future<List<String>> pickFiles();

  /// What a shared or picked file is.
  ///
  /// Method `fileInfo`, `{uri: String}`, returns
  /// `{type: String, name: String, size: int}`: `application/octet-stream`,
  /// `file` and -1 when not known. Errors: `not_found`.
  Future<FileInfo> fileInfo(String uri);

  /// A picture turned upright, scaled down to fit and compressed.
  ///
  /// Method `jpeg`, `{uri: String, maxSide: int, quality: int}`, returns the
  /// JPEG as a ByteArray, or null when the file is no picture Android can
  /// read. `maxSide` is in pixels and never enlarges; `quality` is 1-100. Dart
  /// calls it again with smaller values until the picture fits.
  /// Errors: `not_found`.
  Future<Uint8List?> jpeg(
    String uri, {
    required int maxSide,
    required int quality,
  });

  /// Opens Android's share sheet with a text or with a received file.
  ///
  /// Method `share`, `{text: String?, uri: String?, type: String?,
  /// name: String?}`: either `text`, or `uri` with its `type` and `name`. Other
  /// apps cannot read `content://mms/part/<id>`, so Kotlin shares a copy
  /// through its own FileProvider. Returns nothing.
  /// Errors: `not_found`, `failed`.
  Future<void> share({String? text, String? uri, String? type, String? name});

  /// Opens a received file in an app that can show it, from a copy as above.
  ///
  /// Method `openFile`, `{uri: String, type: String, name: String}`, returns
  /// nothing. Errors: `not_found`, `failed` (also when no app can open it).
  Future<void> openFile(
    String uri, {
    required String type,
    required String name,
  });

  /// Tells Kotlin which conversation is on screen, null for none.
  ///
  /// Method `setOpenThread`, `{threadId: int?}`, returns nothing. A new
  /// message in that conversation is stored but not announced. Dart sends null
  /// when the page closes or the app leaves the screen.
  Future<void> setOpenThread(int? threadId);

  /// Removes the notification of a conversation that was read or deleted.
  ///
  /// Method `clearNotification`, `{threadId: int}`, returns nothing.
  Future<void> clearNotification(int threadId);

  /// The stored settings.
  ///
  /// Method `prefs`, no arguments, returns a map of String to String: all of
  /// the SharedPreferences file `sms`. Kotlin itself reads only
  /// - `muted.<threadId>` = `1`: store but do not announce its messages
  /// - `delivery_reports` = `1`: ask for delivery reports, for answers sent
  ///   from a notification or by RespondService
  /// - `group_sms` = `1`: answer a group from the notification with one SMS
  ///   per person; without it with an MMS to all
  Future<Map<String, String>> prefs();

  /// Stores one setting, or removes it when [value] is null.
  ///
  /// Method `setPref`, `{key: String, value: String?}`, returns nothing.
  Future<void> setPref(String key, String? value);

  /// What the app was started for.
  ///
  /// Method `initialLaunch`, no arguments, returns the map of [launches], or
  /// null when it was opened normally. A launch is handed out only once: later
  /// calls return null, also after the activity was recreated.
  Future<SmsLaunch?> initialLaunch();

  /// Requests that arrive while the app is open.
  ///
  /// Event `launched` (Kotlin calls Dart) with this map, '' and [] where there
  /// is nothing:
  /// ```text
  /// {link: String, text: String, files: List<String>, threadId: int?}
  /// ```
  /// - ACTION_SENDTO and ACTION_VIEW with `sms:`, `smsto:`, `mms:`, `mmsto:`:
  ///   `link` is the whole URI as it came, `text` the `sms_body` extra (or
  ///   EXTRA_TEXT)
  /// - ACTION_SEND and ACTION_SEND_MULTIPLE: `text` is EXTRA_TEXT, `files` the
  ///   EXTRA_STREAM URIs
  /// - a tapped message notification: `threadId`
  ///
  /// Every other intent belongs to the rest of the app and is not reported.
  Stream<SmsLaunch> get launches;

  /// Stored messages changed.
  ///
  /// Event `changed`, no arguments: an observer on `content://mms-sms/` (with
  /// descendants) that waits until 300 ms have passed without a change. It
  /// also comes when READ_SMS was granted after the start.
  Stream<void> get changes;
}
