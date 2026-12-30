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
    expect(of(0), 'Unsent');
    expect(of(1), 'Unsent');
    expect(of(2), 'Unsent: ✈');
    expect(of(4), 'Unsent: Offline');
    expect(of(5), 'Unsent: Throttled');
    expect(of(6), 'Unsent: SIM-restricted');
    expect(of(7), 'Unsent: Forbidden');
    expect(of(8), 'Unsent: Forbidden');
  });

  test('when only some did not get it, they are named', () {
    const fine = Copy('a', '1', .delivered);
    expect(outcome([fine]), 'Delivered');
    expect(
      outcome([fine, const Copy('b', '2', .failed, error: 4)]),
      'Unsent → Person 2: Offline',
    );
    expect(
      outcome([
        fine,
        const Copy('b', '2', .undelivered),
        const Copy('c', '3', .undelivered),
      ]),
      'Undelivered → Person 2, Person 3',
    );
    expect(outcome([fine, const Copy('b', '2', .sending)]), 'Sending…');
  });

  test('sizes are short', () {
    expect(sizeName(1), '1 KB');
    expect(sizeName(300 * 1024), '300 KB');
    expect(sizeName(1536 * 1024), '1.5 MB');
  });
}
