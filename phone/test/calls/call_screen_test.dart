import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/app/features.dart';
import 'package:suite_phone/calls/call_screen.dart';
import 'package:suite_phone/calls/call_state.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

void main() {
  late FakeAndroid android;

  setUp(() => android = FakeAndroid());

  Future<void> show(
    WidgetTester tester,
    CallsState state, {
    Messaging messaging = messaging,
  }) async {
    android.state = state;
    await tester.open(
      android,
      (services) => CallScreen(services: services),
      messaging: messaging,
    );
    android.log.clear();
  }

  Future<void> change(WidgetTester tester, CallsState state) async {
    android.callController.add(state);
    await tester.pumpAndSettle();
  }

  const ringing = Call(id: 'r', status: CallStatus.ringing, number: '600');

  group('an incoming call', () {
    testWidgets('is answered', (tester) async {
      await show(tester, const CallsState(calls: [ringing]));
      expect(find.text('Incoming call'), findsOneWidget);
      expect(find.text('600'), findsOneWidget);
      await tester.tapTip('Answer');
      expect(android.log, ['callAction answer r']);
    });

    testWidgets('comes with a warning of its caller', (tester) async {
      await show(tester, const CallsState(calls: [ringing]));
      const warned = Call(
        id: 'r',
        status: CallStatus.ringing,
        number: '600',
        warning: 'Suspected spam',
      );
      await change(tester, const CallsState(calls: [warned]));
      final text = tester.widget<Text>(find.text('Suspected spam'));
      final context = tester.element(find.text('600'));
      expect(text.style?.color, Theme.of(context).colorScheme.error);
    });

    testWidgets('is declined', (tester) async {
      await show(tester, const CallsState(calls: [ringing]));
      expect(find.text('Decline with a text'), findsNothing);
      await tester.tapTip('Decline');
      expect(android.log, ['callAction decline r']);
    });

    testWidgets('is declined with a text', (tester) async {
      final texts = <String>[];
      late VoidCallback pick;
      await show(
        tester,
        const CallsState(calls: [ringing]),
        messaging: Messaging(
          write: writeInSystemSmsApp,
          declineWithText: (_, _, number, {required decline}) async {
            texts.add(number);
            pick = decline;
          },
        ),
      );
      await tester.tapText('Decline with a text');
      expect(texts, ['600']);
      expect(android.log, isEmpty, reason: 'No answer is picked yet.');
      pick();
      await tester.pump();
      expect(android.log, ['callAction decline r']);
    });

    testWidgets('from a hidden number cannot get a text', (tester) async {
      await show(
        tester,
        const CallsState(
          calls: [Call(id: 'r', status: CallStatus.ringing)],
        ),
        messaging: Messaging(
          write: writeInSystemSmsApp,
          declineWithText: (_, _, _, {required decline}) async {},
        ),
      );
      expect(find.text('Hidden number'), findsOneWidget);
      expect(find.text('Decline with a text'), findsNothing);
    });

    testWidgets('during a call puts that one on hold', (tester) async {
      await show(
        tester,
        const CallsState(
          calls: [
            Call(id: 'a', status: CallStatus.active, number: '700'),
            ringing,
          ],
        ),
      );
      expect(find.text('600'), findsOneWidget);
      expect(find.text('700'), findsOneWidget);
      expect(find.text('In call'), findsOneWidget);
      await tester.tapTip('Hold and answer');
      expect(android.log, ['callAction answer r']);
    });

    testWidgets('says so when Android refuses the button', (tester) async {
      android.failing.add('callAction');
      await show(tester, const CallsState(calls: [ringing]));
      await tester.tapTip('Answer');
      expect(find.textContaining('Could not do that'), findsOneWidget);
    });
  });

  group('who is calling', () {
    testWidgets('is the contact, with the number', (tester) async {
      android
        ..sampleContacts()
        ..granted.add('android.permission.READ_CONTACTS');
      await show(
        tester,
        const CallsState(
          calls: [
            Call(
              id: 'r',
              status: CallStatus.ringing,
              number: '+48600100200',
              name: 'NETWORK NAME',
            ),
          ],
        ),
      );
      expect(find.text('Anna Nowak'), findsOneWidget);
      expect(find.text('+48600100200'), findsOneWidget);
      expect(find.text('NETWORK NAME'), findsNothing);
    });

    testWidgets('is the name the network sent, else', (tester) async {
      await show(
        tester,
        const CallsState(
          calls: [
            Call(
              id: 'r',
              status: CallStatus.ringing,
              number: '600',
              name: 'City hall',
            ),
          ],
        ),
      );
      expect(find.text('City hall'), findsOneWidget);
      expect(find.text('600'), findsOneWidget);
    });
  });

  testWidgets('an outgoing call asks for the SIM', (tester) async {
    android.simList = const [Sim('a', 'Home'), Sim('b', 'Work')];
    await show(
      tester,
      const CallsState(
        calls: [Call(id: 'o', status: CallStatus.selectSim, number: '600')],
      ),
    );
    expect(find.text('Choose a SIM'), findsOneWidget);
    await tester.tapText('Work');
    await tester.tapText('Cancel');
    expect(android.log, ['callAction selectSim o b', 'callAction hangUp o']);
  });

  testWidgets('says so when the SIMs cannot be listed', (tester) async {
    android.failing.add('sims');
    await show(
      tester,
      const CallsState(
        calls: [Call(id: 'o', status: CallStatus.selectSim, number: '600')],
      ),
    );
    expect(find.textContaining('Could not list the SIMs'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  group('a running call', () {
    CallsState running({
      bool canHold = true,
      bool muted = false,
      AudioRoute route = AudioRoute.earpiece,
      Set<AudioRoute> routes = const {AudioRoute.earpiece, AudioRoute.speaker},
      CallStatus status = CallStatus.active,
    }) => CallsState(
      muted: muted,
      route: route,
      routes: routes,
      calls: [
        Call(
          id: 'a',
          status: status,
          number: '600',
          connectedAt: DateTime.now(),
          canHold: canHold,
        ),
      ],
    );

    testWidgets('counts its length', (tester) async {
      await show(tester, running());
      expect(find.text('0:00'), findsOneWidget);
      android.state = const CallsState();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1100)),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('0:01'), findsOneWidget);
    });

    testWidgets('mutes, holds, adds a call and ends', (tester) async {
      await show(tester, running());
      await tester.tapTip('Mute');
      await tester.tapTip('Hold');
      await tester.tapTip('Add call');
      await tester.tapTip('End call');
      expect(android.log, [
        'callAction mute true',
        'callAction hold a',
        'openDialPad',
        'callAction hangUp a',
      ]);
    });

    testWidgets('unmutes and resumes', (tester) async {
      await show(tester, running(muted: true, status: CallStatus.holding));
      expect(find.text('On hold'), findsOneWidget);
      await tester.tapTip('Mute');
      await tester.tapTip('Resume');
      expect(android.log, ['callAction mute false', 'callAction unhold a']);
    });

    testWidgets('cannot be held when the network does not allow it', (
      tester,
    ) async {
      await show(tester, running(canHold: false));
      await tester.tapTip('Hold');
      expect(android.log, isEmpty);
    });

    testWidgets('switches the speaker on and off', (tester) async {
      await show(tester, running());
      await tester.tapTip('Speaker');
      expect(android.log, ['callAction route speaker']);
      await change(tester, running(route: AudioRoute.speaker));
      android.log.clear();
      await tester.tapTip('Speaker');
      expect(android.log, ['callAction route earpiece']);
    });

    testWidgets('offers a list when Bluetooth is there too', (tester) async {
      await show(
        tester,
        running(
          routes: const {
            AudioRoute.earpiece,
            AudioRoute.speaker,
            AudioRoute.bluetooth,
          },
        ),
      );
      await tester.tapTip('Audio');
      await tester.tapOutside();
      expect(android.log, isEmpty);
      await tester.tapTip('Audio');
      await tester.tapText('Bluetooth');
      expect(android.log, ['callAction route bluetooth']);
    });

    testWidgets('goes from the speaker back to the headset', (tester) async {
      await show(
        tester,
        running(
          route: AudioRoute.speaker,
          routes: const {AudioRoute.wired, AudioRoute.speaker},
        ),
      );
      await tester.tapTip('Speaker');
      expect(android.log, ['callAction route wired']);
    });

    testWidgets('asks before it sends the digits after a pause', (
      tester,
    ) async {
      CallsState waiting(String digits) => CallsState(
        calls: [
          Call(
            id: 'a',
            status: CallStatus.active,
            number: '600',
            postDial: digits,
          ),
        ],
      );
      await show(tester, waiting('42#'));
      expect(find.text('Send 42# now?'), findsOneWidget);
      await tester.tapText('Send');
      await tester.tapText('Do not send');
      expect(android.log, [
        'callAction postDial a true',
        'callAction postDial a false',
      ]);
      await change(tester, waiting(''));
      expect(find.text('Send'), findsNothing);
    });

    testWidgets('sends 0 also when it is held, there is no + tone', (
      tester,
    ) async {
      await show(tester, running());
      await tester.tapTip('Keypad');
      await tester.longPress(find.text('0'));
      await tester.pumpAndSettle();
      expect(android.log, ['callAction dtmf a 0']);
    });

    testWidgets('sends typed keys as tones and shows them', (tester) async {
      await show(tester, running());
      await tester.tapTip('Keypad');
      expect(find.byTooltip('Mute'), findsNothing);
      await tester.tapText('4');
      await tester.tapText('#');
      expect(find.text('4#'), findsOneWidget);
      expect(android.log, ['callAction dtmf a 4', 'callAction dtmf a #']);
      await tester.tapTip('Hide keys');
      expect(find.byTooltip('Mute'), findsOneWidget);
    });

    testWidgets('blanks the screen at the ear only', (tester) async {
      await show(tester, const CallsState(calls: [ringing]));
      await change(tester, running());
      await change(tester, running(muted: true));
      expect(android.log, ['setProximity true']);
      await change(tester, running(route: AudioRoute.speaker));
      expect(android.log, ['setProximity true', 'setProximity false']);
    });

    testWidgets('closes the screen when it is over', (tester) async {
      await show(tester, running(route: AudioRoute.speaker));
      await change(tester, running(status: CallStatus.ending));
      expect(find.text('Call ended'), findsOneWidget);
      expect(android.log, isEmpty);
      await change(tester, const CallsState());
      expect(android.log, ['closeCallScreen']);
      expect(find.text('Call ended'), findsNothing);
    });
  });

  group('two calls', () {
    const active = Call(
      id: 'a',
      status: CallStatus.active,
      number: '600',
      canMerge: true,
    );
    const held = Call(id: 'h', status: CallStatus.holding, number: '700');

    testWidgets('are swapped or merged', (tester) async {
      await show(tester, const CallsState(calls: [active, held]));
      expect(find.text('On hold'), findsOneWidget);
      await tester.tapTip('Swap');
      await tester.tapTip('Merge');
      expect(android.log, ['callAction unhold h', 'callAction merge a']);
    });

    testWidgets('become a conference', (tester) async {
      await show(
        tester,
        const CallsState(
          calls: [
            Call(id: 'c', status: CallStatus.active, conference: true),
            Call(id: 'a', status: CallStatus.active, parentId: 'c'),
            Call(id: 'h', status: CallStatus.active, parentId: 'c'),
          ],
        ),
      );
      expect(find.text('Conference'), findsOneWidget);
      expect(find.byTooltip('Swap'), findsNothing);
    });

    testWidgets('each have their own keypad', (tester) async {
      await show(tester, const CallsState(calls: [active, held]));
      await tester.tapTip('Keypad');
      await tester.tapText('4');
      await tester.tapText('2');
      expect(find.text('42'), findsOneWidget);
      await change(
        tester,
        const CallsState(
          calls: [
            Call(id: 'a', status: CallStatus.holding, number: '600'),
            Call(id: 'h', status: CallStatus.active, number: '700'),
          ],
        ),
      );
      expect(find.text('42'), findsNothing);
    });
  });
}
