import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/channel_sms_android.dart';
import 'package:suite_phone/sms/sms_android.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final asked = <MethodCall>[];
  Object? answer;
  late ChannelSmsAndroid android;

  setUp(() {
    asked.clear();
    answer = null;
    android = ChannelSmsAndroid();
    messenger.setMockMethodCallHandler(
      const MethodChannel(SmsAndroid.channelName),
      (call) {
        asked.add(call);
        return Future.syncValue(answer);
      },
    );
  });

  /// What `SmsPlugin.kt` does when something happens on the phone.
  Future<void> fromAndroid(String method, [Object? args]) =>
      messenger.handlePlatformMessage(
        SmsAndroid.channelName,
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );

  void expectAsked(String method, [Object? args]) {
    expect(asked.single.method, method);
    expect(asked.single.arguments, args);
    asked.clear();
  }

  test('asks for the role', () async {
    answer = true;
    expect(await android.isDefault(), isTrue);
    expectAsked('isDefault');
    expect(await android.requestDefault(), isTrue);
    expectAsked('requestDefault');
  });

  test('lists the SIMs', () async {
    answer = [
      {'id': 3, 'label': 'Orange', 'isDefault': true},
    ];
    final sim = (await android.sims()).single;
    expect((sim.id, sim.label, sim.isDefault), (3, 'Orange', true));
    expectAsked('sims');
  });

  test('finds the conversation with some people', () async {
    answer = 7;
    expect(await android.threadFor(['1', '2']), 7);
    expectAsked('threadFor', {
      'numbers': ['1', '2'],
    });
  });

  test('sends a text', () async {
    answer = ['content://sms/1'];
    expect(
      await android.sendText(
        threadId: 7,
        numbers: ['1'],
        text: 'hi',
        deliveryReport: true,
        simId: 3,
      ),
      ['content://sms/1'],
    );
    expectAsked('sendText', {
      'threadId': 7,
      'numbers': ['1'],
      'text': 'hi',
      'simId': 3,
      'deliveryReport': true,
    });
  });

  test('sends pictures', () async {
    answer = 'content://mms/1';
    final bytes = Uint8List.fromList([1]);
    expect(
      await android.sendMms(
        threadId: 7,
        numbers: ['1'],
        text: '',
        parts: [MmsPart(bytes: bytes, type: 'image/jpeg', name: 'a.jpg')],
      ),
      'content://mms/1',
    );
    expectAsked('sendMms', {
      'threadId': 7,
      'numbers': ['1'],
      'text': '',
      'parts': [
        {'bytes': bytes, 'type': 'image/jpeg', 'name': 'a.jpg'},
      ],
      'simId': null,
    });
  });

  test('retries and downloads', () async {
    await android.retry('content://sms/1');
    expectAsked('retry', {'uri': 'content://sms/1'});
    await android.download('content://mms/1');
    expectAsked('download', {'uri': 'content://mms/1'});
  });

  test('prepares pictures', () async {
    answer = 307200;
    expect(await android.maxMmsSize(simId: 3), 307200);
    expectAsked('maxMmsSize', {'simId': 3});
    answer = ['content://p/1'];
    expect(await android.pickPictures(), ['content://p/1']);
    expectAsked('pickPictures');
    expect(await android.pickFiles(), ['content://p/1']);
    expectAsked('pickFiles');
    answer = {'type': 'image/png', 'name': 'a.png', 'size': 12};
    final info = await android.fileInfo('content://p/1');
    expect((info.type, info.name, info.size), ('image/png', 'a.png', 12));
    expectAsked('fileInfo', {'uri': 'content://p/1'});
    answer = Uint8List.fromList([5]);
    expect(await android.jpeg('content://p/1', maxSide: 640, quality: 80), [5]);
    expectAsked('jpeg', {
      'uri': 'content://p/1',
      'maxSide': 640,
      'quality': 80,
    });
    answer = null;
    expect(await android.jpeg('x', maxSide: 640, quality: 80), isNull);
  });

  test('hands files to other apps', () async {
    await android.share(text: 'hi');
    expectAsked('share', {
      'text': 'hi',
      'uri': null,
      'type': null,
      'name': null,
    });
    await android.openFile('content://p/1', type: 'image/png', name: 'a.png');
    expectAsked('openFile', {
      'uri': 'content://p/1',
      'type': 'image/png',
      'name': 'a.png',
    });
  });

  test('controls the notifications', () async {
    await android.setOpenThread(null);
    expectAsked('setOpenThread', {'threadId': null});
    await android.clearNotification(7);
    expectAsked('clearNotification', {'threadId': 7});
  });

  test('keeps settings', () async {
    answer = {'pinned.7': '1'};
    expect(await android.prefs(), {'pinned.7': '1'});
    expectAsked('prefs');
    answer = null;
    await android.setPref('pinned.7', null);
    expectAsked('setPref', {'key': 'pinned.7', 'value': null});
  });

  test('says what it was started for', () async {
    expect(await android.initialLaunch(), isNull);
    answer = {'link': 'sms:1', 'text': 'hi', 'files': <String>[]};
    final launch = (await android.initialLaunch())!;
    expect((launch.link, launch.text), ('sms:1', 'hi'));
    expect(launch.isEmpty, isFalse);
  });

  test('passes on what happens', () async {
    final launch = android.launches.first;
    await fromAndroid('launched', {
      'files': ['content://p/1'],
      'threadId': 7,
    });
    expect((await launch).files, ['content://p/1']);
    expect((await launch).threadId, 7);

    final change = expectLater(android.changes, emits(null));
    await fromAndroid('changed');
    await change;
  });
}
