import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/conversation_page.dart';
import 'package:suite_phone/sms/sms.dart';

import '../support/pump.dart';
import 'support/bench.dart';

/// The conversation every test works with.
const thread = 7;

/// This morning at eight, or [minutes] later.
DateTime today([int minutes = 0]) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 8, minutes);
}

/// Now, but never before a [today]: the tests also run before eight.
DateTime latest() {
  final now = DateTime.now();
  final after = today(59);
  return now.isAfter(after) ? now : after;
}

extension OpenConversation on WidgetTester {
  /// What was copied, filled while the test goes on.
  List<String> watchClipboard() {
    final copied = <String>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    return copied;
  }

  /// Holds [text] until its menu opens, then taps [choice].
  Future<void> choose(String text, String choice) async {
    await longPress(find.text(text));
    await pumpAndSettle();
    await tapText(choice);
  }

  Future<Sms> openConversation(
    Bench bench, {
    List<String> numbers = const [anna],
    DateTime? around,
    Look look = Look.portrait,
  }) => openSms(
    bench,
    (sms) => ConversationPage(
      sms: sms,
      threadId: thread,
      numbers: numbers,
      around: around,
    ),
    look: look,
  );

  /// Android reports that stored messages changed.
  Future<void> storedMessagesChanged(Bench bench) async {
    bench.sms.changeController.add(null);
    await pumpAndSettle();
  }
}
