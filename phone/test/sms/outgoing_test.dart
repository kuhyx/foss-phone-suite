import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/sms/outgoing.dart';
import 'package:suite_phone/sms/people.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/sms_access.dart';
import 'package:suite_phone/sms/sms_android.dart';
import 'package:suite_phone/sms/sms_prefs.dart';

import '../support/fake_android.dart';
import '../support/sample.dart';
import 'support/fake_relay.dart';
import 'support/fake_sms_android.dart';

OutgoingFile _file(String type, String name) =>
    (uri: 'content://f/$name', info: FileInfo(type: type, name: name, size: 1));

void main() {
  late FakeAndroid android;
  late FakeSmsAndroid sms;
  late FakeRelay relay;
  late SmsAccess access;
  late SmsPrefs prefs;
  late Outgoing outgoing;

  setUp(() {
    android = FakeAndroid();
    sms = FakeSmsAndroid();
    relay = FakeRelay();
    final all = Sms(Services(android), sms, relay);
    access = all.access;
    prefs = all.prefs;
    outgoing = all.outgoing;
  });

  Future<void> send(
    List<String> numbers, [
    List<OutgoingFile> files = const [],
  ]) => outgoing.send(threadId: 1, numbers: numbers, text: 'hi', files: files);

  Matcher problem(String text) => throwsA(
    isA<PlatformException>().having(
      (e) => e.message,
      'message',
      contains(text),
    ),
  );

  test('sends text to one person as SMS', () async {
    await prefs.setDeliveryReports(on: true);
    await send(['111']);
    expect(sms.log, ['sendText 1 111 "hi" null with report']);
  });

  test('sends to a group as MMS, or one by one if so set', () async {
    await send(['111', '222']);
    await prefs.setGroupAsSms(on: true);
    await send(['111', '222']);
    expect(sms.log, [
      'sendMms 1 111,222 "hi" [] null',
      'sendText 1 111,222 "hi" null',
    ]);
  });

  test('shrinks a picture until it fits', () async {
    sms.jpegSize = (side, quality) => side > 640 ? 900000 : 100000;
    await send(['111'], [_file('image/png', 'a.png')]);
    expect(sms.log.last, 'sendMms 1 111 "hi" [image/jpeg a.jpg] null');
    expect(sms.sentParts.single.single.bytes, hasLength(100000));
  });

  test('keeps a small GIF and shrinks a large one', () async {
    android.files['content://f/a.gif'] = Uint8List(10);
    await send(['111'], [_file('image/gif', 'a.gif')]);
    expect(sms.log.single, contains('image/gif a.gif'));
    android.files['content://f/a.gif'] = Uint8List(900000);
    await send(['111'], [_file('image/gif', 'a.gif')]);
    expect(sms.log.last, contains('image/jpeg a.jpg'));
  });

  test('says what cannot be sent and stores nothing', () async {
    android.files['content://f/v.mp4'] = Uint8List(900000);
    await expectLater(
      send(['1'], [_file('video/mp4', 'v.mp4')]),
      problem('too large'),
    );
    sms.jpegSize = (_, _) => null;
    await expectLater(
      send(['1'], [_file('image/png', 'a.png')]),
      problem('cannot be read'),
    );
    sms.jpegSize = (_, _) => 900000;
    await expectLater(
      send(['1'], [_file('image/png', 'a.png')]),
      problem('Send fewer'),
    );
    expect(sms.sentParts, isEmpty);
  });

  test('names people by their numbers', () async {
    android
      ..granted.add(readContacts)
      ..sampleContacts();
    final directory = ContactDirectory(android);
    final people = People(directory);
    expect(people.nameOf('600100200'), '600100200');
    await directory.reload();
    expect(people.titleOf(['+48600100200', '997']), 'Anna Nowak, 997');
    expect(people.titleOf(['InPost']), 'InPost');
    expect(people.titleOf([]), 'Unknown sender');
  });

  group('linked to Google Messages', () {
    setUp(() async {
      sms.isRole = false;
      relay.paired = true;
      await access.check();
    });

    test('leaves the choice between RCS, MMS and SMS to it', () async {
      android.files['content://f/v.mp4'] = Uint8List(900000);
      await send(['111']);
      await send(
        ['111', '222'],
        [_file('image/png', 'a.png'), _file('video/mp4', 'v.mp4')],
      );
      expect(relay.log, [
        'send 111 "hi" []',
        'send 111,222 "hi" [image/jpeg a.jpg,video/mp4 v.mp4]',
      ]);
      expect(sms.log, ['jpeg content://f/a.png 2560 85']);
    });

    test('says what is too large for it', () async {
      android.files['content://f/v.mp4'] = Uint8List(10 * 1024 * 1024 + 1);
      await expectLater(
        send(['1'], [_file('video/mp4', 'v.mp4')]),
        problem('v.mp4 is too large to be sent here.'),
      );
      expect(relay.log, isEmpty);
    });

    test('sends a plain SMS past it, once Android allows that', () async {
      android.grantsRequests = false;
      await expectLater(
        outgoing.sendPlain(['111'], 'hi'),
        problem('Android does not let Phone send SMS.'),
      );
      expect(relay.log, isEmpty);
      android.grantsRequests = true;
      await outgoing.sendPlain(['111'], 'hi');
      await outgoing.sendPlain(['111'], 'again');
      expect(relay.log, ['sendPlain 111 "hi"', 'sendPlain 111 "again"']);
      expect(
        android.log.where((line) => line == 'requestPermissions $sendSms'),
        hasLength(2),
      );
    });
  });

  group('access', () {
    test('comes with the role', () async {
      sms.isRole = false;
      await access.check();
      expect((access.known, access.isDefault), (true, false));
      await access.becomeDefault();
      expect(access.isDefault, isTrue);
      expect(android.log, contains(contains('POST_NOTIFICATIONS')));
    });

    test('to read only can be refused and given later', () async {
      android.grantsRequests = false;
      await access.allowReading();
      expect((access.canRead, access.refused), (false, true));
      android.grantsRequests = true;
      await access.allowReading();
      expect((access.canRead, access.refused), (true, false));
      expect(android.log, isNot(contains(contains(sendSms))));
    });

    test('hears of the link to Google Messages', () async {
      sms.isRole = false;
      await access.check();
      expect((access.linked, access.canWrite), (false, false));
      relay.tapEmoji();
      await pumpEventQueue();
      expect((access.linked, access.canWrite), (true, true));
      await access.allowReading();
      expect(android.log, contains('requestPermissions $readSms,$sendSms'));
      sms.isRole = true;
      await access.check();
      expect((access.linked, access.canWrite), (false, true));
    });
  });
}
