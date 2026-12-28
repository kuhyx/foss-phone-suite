import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/relay/channel_relay.dart';
import 'package:suite_phone/sms/relay/relay_android.dart';
import 'package:suite_phone/sms/sms_android.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final asked = <MethodCall>[];
  Object? answer;
  late ChannelRelay relay;

  setUp(() {
    asked.clear();
    answer = null;
    relay = ChannelRelay();
    messenger.setMockMethodCallHandler(
      const MethodChannel(RelayAndroid.channelName),
      (call) {
        asked.add(call);
        return Future.syncValue(answer);
      },
    );
  });

  // Other tests in the same program start the whole app.
  tearDown(
    () => messenger.setMockMethodCallHandler(
      const MethodChannel(RelayAndroid.channelName),
      null,
    ),
  );

  void expectAsked(String method, [Object? args]) {
    expect(asked.single.method, method);
    expect(asked.single.arguments, args);
    asked.clear();
  }

  test('links and unlinks', () async {
    answer = true;
    expect(await relay.isPaired(), isTrue);
    expectAsked('isPaired');
    answer = '🦊';
    expect(await relay.signIn(), '🦊');
    expectAsked('signIn');
    answer = null;
    expect(await relay.signIn(), isNull);
    expectAsked('signIn');
    await relay.confirm();
    expectAsked('confirm');
    await relay.stopPairing();
    expectAsked('stopPairing');
    await relay.unpair();
    expectAsked('unpair');
  });

  test('sends, marks read and deletes', () async {
    final bytes = Uint8List.fromList([1, 2]);
    await relay.send(
      numbers: ['1', '2'],
      text: 'hi',
      files: [MmsPart(bytes: bytes, type: 'image/jpeg', name: 'a.jpg')],
    );
    expectAsked('send', {
      'numbers': ['1', '2'],
      'text': 'hi',
      'files': [
        {'bytes': bytes, 'type': 'image/jpeg', 'name': 'a.jpg'},
      ],
    });
    await relay.markRead(['1']);
    expectAsked('markRead', {
      'numbers': ['1'],
    });
    await relay.deleteThread(['1']);
    expectAsked('deleteThread', {
      'numbers': ['1'],
    });
    await relay.deleteMessage(
      ['1'],
      date: DateTime.fromMillisecondsSinceEpoch(5000),
      text: 'hi',
    );
    expectAsked('deleteMessage', {
      'numbers': ['1'],
      'date': 5000,
      'text': 'hi',
    });
    await relay.sendPlain(['1'], 'hi');
    expectAsked('sendPlain', {
      'numbers': ['1'],
      'text': 'hi',
    });
    await relay.openDefaultApps();
    expectAsked('openDefaultApps');
    await relay.openGoogleMessages();
    expectAsked('openGoogleMessages');
  });

  test('passes on what happens to the link', () async {
    final states = <String>[];
    relay.states.listen(states.add);
    for (final call in const [
      MethodCall('state', 'paired'),
      MethodCall('other'),
    ]) {
      await messenger.handlePlatformMessage(
        RelayAndroid.channelName,
        const StandardMethodCodec().encodeMethodCall(call),
        (_) {},
      );
    }
    expect(states, ['paired']);
  });
}
