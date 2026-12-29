import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/app/channel_android.dart';
import 'package:suite_phone/calls/call_state.dart';

const _name = 'suite_phone/android';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final asked = <MethodCall>[];
  Object? answer;
  late ChannelAndroid android;

  setUp(() {
    asked.clear();
    answer = null;
    android = ChannelAndroid();
    messenger.setMockMethodCallHandler(const MethodChannel(_name), (call) {
      asked.add(call);
      return Future.syncValue(answer);
    });
  });

  /// What `Bridge.kt` does when something happens on the phone.
  Future<void> fromAndroid(String method, [Object? args]) =>
      messenger.handlePlatformMessage(
        _name,
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );

  void expectAsked(String method, [Object? args]) {
    expect(asked.single.method, method);
    expect(asked.single.arguments, args);
    asked.clear();
  }

  test('queries a provider', () async {
    answer = [
      {'_id': 1, 'name': 'Anna'},
    ];
    final rows = await android.query(
      'content://x',
      projection: ['_id'],
      selection: 'a = ?',
      args: ['1'],
      sort: '_id',
    );
    expect(rows.single['name'], 'Anna');
    expectAsked('query', {
      'uri': 'content://x',
      'projection': ['_id'],
      'selection': 'a = ?',
      'args': ['1'],
      'sort': '_id',
    });
  });

  test('sends a transaction with every kind of step', () async {
    answer = ['content://x/7', null, null];
    // Not const: a constructor that only runs in the compiler is counted as
    // covered in some runs and not in others.
    String uri(String path) => 'content://x$path';
    final results = await android.batch('contacts', [
      Op.insert(uri(''), const {'a': 1}, backRefs: const {'raw': 0}),
      Op.update(
        uri(''),
        const {'a': 2},
        selection: '_id = ?',
        args: const ['7'],
      ),
      Op.delete(uri('/7')),
    ]);
    expect(results, ['content://x/7', null, null]);
    final sent = asked.single.arguments as Map<Object?, Object?>;
    expect(sent['authority'], 'contacts');
    expect(sent['ops'], [
      {
        'type': 'insert',
        'uri': 'content://x',
        'values': {'a': 1},
        'selection': null,
        'args': <String>[],
        'backRefs': {'raw': 0},
      },
      {
        'type': 'update',
        'uri': 'content://x',
        'values': {'a': 2},
        'selection': '_id = ?',
        'args': ['7'],
        'backRefs': <String, int>{},
      },
      {
        'type': 'delete',
        'uri': 'content://x/7',
        'values': <String, Object?>{},
        'selection': null,
        'args': <String>[],
        'backRefs': <String, int>{},
      },
    ]);
  });

  test('passes yes and no questions through', () async {
    answer = true;
    expect(await android.hasPermissions(['a']), isTrue);
    expectAsked('hasPermissions', ['a']);
    expect(await android.requestPermissions(['a']), isTrue);
    expectAsked('requestPermissions', ['a']);
    expect(await android.isDefaultDialer(), isTrue);
    expectAsked('isDefaultDialer');
    expect(await android.requestDefaultDialer(), isTrue);
    expectAsked('requestDefaultDialer');
    expect(await android.getFlag('f'), isTrue);
    expectAsked('getFlag', 'f');
    expect(await android.isEmergency('112'), isTrue);
    expectAsked('isEmergency', '112');
  });

  test('passes lists through', () async {
    answer = ['a'];
    expect(await android.getList('l'), ['a']);
    expectAsked('getList', 'l');
  });

  test('passes orders through', () async {
    final orders = <(Future<void> Function(), String, Object?)>[
      (() => android.setFlag('f'), 'setFlag', 'f'),
      (
        () => android.setList('l', ['a']),
        'setList',
        {
          'key': 'l',
          'values': ['a'],
        },
      ),
      (android.openAppSettings, 'openAppSettings', null),
      (
        () => android.placeCall('1', simId: 's'),
        'placeCall',
        {'number': '1', 'simId': 's'},
      ),
      (android.callVoicemail, 'callVoicemail', null),
      (() => android.systemDial('1'), 'systemDial', '1'),
      (() => android.sendSpecialCode('4636'), 'sendSpecialCode', '4636'),
      (android.openDeviceInfo, 'openDeviceInfo', null),
      (() => android.openUri('sms:1'), 'openUri', 'sms:1'),
      (android.openDialPad, 'openDialPad', null),
      (
        () => android.share('content://x', 'text/x-vcard'),
        'share',
        {'uri': 'content://x', 'type': 'text/x-vcard'},
      ),
      (android.clearMissedCalls, 'clearMissedCalls', null),
      (
        () => android.callAction('dtmf', {'id': 'c', 'key': '5'}),
        'callAction',
        {'action': 'dtmf', 'id': 'c', 'key': '5'},
      ),
      (android.closeCallScreen, 'closeCallScreen', null),
      (
        () => android.warnOfCaller('600', 'Spam'),
        'warnOfCaller',
        {'number': '600', 'warning': 'Spam'},
      ),
      (() => android.setProximity(on: true), 'setProximity', true),
    ];
    for (final (order, method, args) in orders) {
      await order();
      expectAsked(method, args);
    }
  });

  test('reads and writes files', () async {
    final bytes = Uint8List.fromList([1, 2]);
    answer = bytes;
    expect(await android.readBytes('content://x'), bytes);
    expectAsked('readBytes', 'content://x');
    answer = 'page';
    expect(await android.fetch('https://x'), 'page');
    expectAsked('fetch', 'https://x');
    answer = bytes;
    expect(await android.openDocument(['text/vcard']), bytes);
    expectAsked('openDocument', ['text/vcard']);
    expect(await android.pickImage(), bytes);
    expectAsked('pickImage');
    answer = true;
    expect(await android.saveDocument('a.vcf', 'text/vcard', bytes), isTrue);
    expectAsked('saveDocument', {
      'name': 'a.vcf',
      'type': 'text/vcard',
      'bytes': bytes,
    });
    answer = null;
    expect(await android.pickImage(), isNull, reason: 'the user backed out');
  });

  test('lists SIMs and read-only accounts', () async {
    answer = [
      {'id': 'a', 'label': 'Home', 'isDefault': true},
      {'id': 'b', 'label': 'Work', 'isDefault': false},
    ];
    final sims = await android.sims();
    expect(sims.map((s) => (s.id, s.label, s.isDefault)), [
      ('a', 'Home', true),
      ('b', 'Work', false),
    ]);
    answer = ['com.whatsapp'];
    expect(await android.readOnlyAccountTypes(), ['com.whatsapp']);
  });

  test('tells what the app was opened with', () async {
    answer = {'action': 'DIAL', 'data': 'tel:1', 'type': null};
    final launch = await android.initialLaunch();
    expect((launch.action, launch.data, launch.type), ('DIAL', 'tel:1', ''));
  });

  test('reads the running calls', () async {
    answer = {
      'calls': [
        {'id': 'c', 'status': 'active', 'number': '1'},
      ],
      'routes': ['earpiece'],
    };
    final state = await android.calls();
    expect(state.primary!.status, CallStatus.active);
  });

  test('announces launches, calls and changes', () async {
    final launches = <Launch>[];
    final calls = <CallsState>[];
    var changes = 0;
    android.launches.listen(launches.add);
    android.callChanges.listen(calls.add);
    android.changes.listen((_) => changes++);

    await fromAndroid('launched', {'action': 'VIEW', 'type': 'text/vcard'});
    await fromAndroid('calls', {'calls': <Object?>[], 'muted': true});
    await fromAndroid('changed');
    await fromAndroid('somethingNewer');
    await pumpEventQueue();

    expect(launches.single.type, 'text/vcard');
    expect(launches.single.data, isEmpty);
    expect(calls.single.muted, isTrue);
    expect(changes, 1);
  });
}
