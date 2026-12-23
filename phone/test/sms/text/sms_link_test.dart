import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/text/sms_link.dart';

void main() {
  void expectLink(String link, List<String> numbers, String body) {
    final found = parseSmsLink(link);
    expect(found?.numbers, numbers, reason: link);
    expect(found?.body, body, reason: link);
  }

  test('reads numbers and text from every kind of message link', () {
    expectLink('sms:600700800', ['600700800'], '');
    expectLink('smsto:+48%20600%20700%20800', ['+48 600 700 800'], '');
    expectLink('MMS:1,2;%203', ['1', '2', '3'], '');
    expectLink('mmsto:112?body=Cze%C5%9B%C4%87+ty&x=1', ['112'], 'Cześć+ty');
    expectLink('sms:112?subject=a&body=b%26c', ['112'], 'b&c');
    expectLink('sms://112', ['112'], '');
  });

  test('takes the iPhone way of writing it, and no number at all', () {
    expectLink('sms:112&body=hi', ['112'], 'hi');
    expectLink('sms:?body=hi', [], 'hi');
  });

  test('keeps a badly encoded text instead of failing', () {
    expectLink('sms:112?body=100%', ['112'], '100%');
  });

  test('other links are not message links', () {
    expect(parseSmsLink('tel:112'), isNull);
    expect(parseSmsLink('sms'), isNull);
  });
}
