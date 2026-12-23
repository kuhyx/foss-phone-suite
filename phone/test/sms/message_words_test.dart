import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/message_words.dart';

String outcome(List<Copy> copies) => outcomeOf(
  Message(copies: copies, threadId: 1, date: DateTime(2026), text: 'Hello'),
  (number) => 'Person $number',
);

void main() {
  test('a failure says why when Android tells', () {
    String of(int error) => outcome([Copy('a', '1', .failed, error: error)]);
    expect(of(0), 'Not sent');
    expect(of(1), 'Not sent');
    expect(of(2), 'Not sent: the phone is in airplane mode');
    expect(of(4), 'Not sent: no network');
    expect(of(5), 'Not sent: too many messages at once');
    expect(of(6), 'Not sent: the SIM allows only some numbers');
    expect(of(7), 'Not sent: this number is not allowed');
    expect(of(8), 'Not sent: this number is not allowed');
  });

  test('when only some did not get it, they are named', () {
    const fine = Copy('a', '1', .delivered);
    expect(outcome([fine]), 'Delivered');
    expect(
      outcome([fine, const Copy('b', '2', .failed, error: 4)]),
      'Not sent to Person 2: no network',
    );
    expect(
      outcome([
        fine,
        const Copy('b', '2', .undelivered),
        const Copy('c', '3', .undelivered),
      ]),
      'Not delivered to Person 2, Person 3',
    );
    expect(outcome([fine, const Copy('b', '2', .sending)]), 'Sending…');
  });

  test('sizes are short', () {
    expect(sizeName(1), '1 KB');
    expect(sizeName(300 * 1024), '300 KB');
    expect(sizeName(1536 * 1024), '1.5 MB');
  });
}
