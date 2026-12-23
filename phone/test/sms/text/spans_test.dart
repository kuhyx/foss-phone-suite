import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/text/spans.dart';

void main() {
  List<(String, String)> targets(String text) {
    final spans = spansOf(text);
    expect(spans.map((s) => s.text).join(), text, reason: 'no text is lost');
    return [
      for (final span in spans)
        if (span.kind != SpanKind.text) (span.kind.name, span.target),
    ];
  }

  group('spansOf', () {
    test('plain text is one span, no text is none', () {
      expect(spansOf('Hej, co tam?'), [
        (text: 'Hej, co tam?', kind: SpanKind.text, target: ''),
      ]);
      expect(spansOf(''), isEmpty);
    });

    test('links open, without the punctuation around them', () {
      expect(targets('Zobacz https://a.pl/x?y=1&z=2. Fajne!'), [
        ('link', 'https://a.pl/x?y=1&z=2'),
      ]);
      expect(targets('(HTTP://a.pl/b), "www.b.com"'), [
        ('link', 'HTTP://a.pl/b'),
        ('link', 'https://www.b.com'),
      ]);
      expect(targets('https://pl.wikipedia.org/wiki/Kot_(gra)'), [
        ('link', 'https://pl.wikipedia.org/wiki/Kot_(gra)'),
      ]);
      expect(targets('paczka: inpost.pl/sledz i jan.kot@poczta.pl'), [
        ('link', 'https://inpost.pl/sledz'),
        ('link', 'mailto:jan.kot@poczta.pl'),
      ]);
    });

    test('a missing space after a full stop is not a link', () {
      expect(targets('Koniec.To wszystko. Wiesz.co'), isEmpty);
    });

    test('phone numbers can be called', () {
      expect(
        targets('Dzwon 600 700 800, +48 600-700-800 lub (12) 345 67 89.'),
        [
          ('phone', '600700800'),
          ('phone', '+48600700800'),
          ('phone', '123456789'),
        ],
      );
      expect(targets('0048600700800'), [('phone', '0048600700800')]);
    });

    test('dates, amounts, accounts, codes and parcels are not phones', () {
      for (final text in [
        '2026-12-23',
        '23-12-2026',
        '23.12.2026',
        '1 234 567,89 PLN',
        '192.168.100.1',
        '123456',
        'PL61109010140000071219812874',
        '61 1090 1014 0000 0712 1981 2874',
        '20261223123456',
        '600700800abc',
      ]) {
        expect(targets(text), isEmpty, reason: text);
      }
    });
  });

  group('codeIn', () {
    test('finds one-time codes in Polish and English', () {
      for (final (text, code) in [
        ('Kod: 123456', '123456'),
        ('Twój kod do logowania to 4821. Nie podawaj go nikomu.', '4821'),
        ('G-123456 is your Google verification code.', '123456'),
        ('Your code is 123 456', '123456'),
        ('Your WhatsApp code: 123-456', '123456'),
        (
          'Operacja nr 1 z dn. 23-12-2026 na 1500,00 PLN haslo: 47821993',
          '47821993',
        ),
        ('Przelew 1500 PLN na konto *1234. Kod SMS nr 3: 987654', '987654'),
        ('Kod odbioru paczki 654321, czeka do 23.12.2026 12:30', '654321'),
        ('HASŁO\n55667788', '55667788'),
      ]) {
        expect(codeIn(text), code, reason: text);
      }
    });

    test('leaves other numbers alone', () {
      for (final text in [
        'Spotkajmy sie o 1730',
        'Kod rabatowy SWIETA2026',
        'Kod pocztowy 00-001',
        'Podaj kod, zadzwon 600 700 800',
        'Kod wyslemy po wplacie 1500 PLN',
        'Kodeks z 1997',
        'Kod',
      ]) {
        expect(codeIn(text), isNull, reason: text);
      }
    });
  });
}
