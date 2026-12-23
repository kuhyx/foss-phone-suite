import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/when.dart';
import 'package:suite_phone/sms/message.dart';

const Map<MessageState, String> stateNames = {
  MessageState.received: 'Received',
  MessageState.delivered: 'Delivered',
  MessageState.sent: 'Sent',
  MessageState.undelivered: 'Not delivered',
  MessageState.sending: 'Sending…',
  MessageState.failed: 'Not sent',
};

/// What the user can make of Android's reason, `SmsManager.RESULT_*`. Empty
/// when it would tell them nothing.
String failureReason(int error) => switch (error) {
  2 => 'the phone is in airplane mode',
  4 => 'no network',
  5 => 'too many messages at once',
  6 => 'the SIM allows only some numbers',
  7 || 8 => 'this number is not allowed',
  _ => '',
};

/// What became of a message the user sent, such as "Not sent: no network" or,
/// when others got it, "Not sent to Anna Nowak".
String outcomeOf(Message message, String Function(String number) nameOf) {
  final state = message.state;
  final concerned = message.copies.where((copy) => copy.state == state);
  final bad = state == .failed || state == .undelivered;
  final to = bad && concerned.length < message.copies.length
      ? ' to ${concerned.map((copy) => nameOf(copy.number)).join(', ')}'
      : '';
  final reason = state == .failed ? failureReason(message.error) : '';
  return '${stateNames[state]}$to${reason.isEmpty ? '' : ': $reason'}';
}

/// "Today, 14:05".
String dayAndTime(BuildContext context, DateTime time, DateTime now) =>
    '${dayName(time, now)}, ${timeOf(context, time)}';

String sizeName(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).ceil()} KB'
    : '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
