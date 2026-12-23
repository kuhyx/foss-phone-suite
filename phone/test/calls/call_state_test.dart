import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/calls/call_state.dart';

void main() {
  test('reads what Android reports', () {
    final state = CallsState.fromMap(const {
      'calls': [
        {
          'id': 'a',
          'status': 'active',
          'number': '600',
          'name': 'ACME',
          'connectedAt': 1000,
          'parentId': 'p',
          'conference': false,
          'canHold': true,
          'canMerge': true,
        },
      ],
      'muted': true,
      'route': 'bluetooth',
      'routes': ['earpiece', 'bluetooth', 'hologram'],
    });
    final call = state.calls.single;
    expect((call.id, call.number, call.name), ('a', '600', 'ACME'));
    expect(call.connectedAt, DateTime.fromMillisecondsSinceEpoch(1000));
    expect(call.parentId, 'p');
    expect((call.conference, call.canHold, call.canMerge), (false, true, true));
    expect(state.muted, isTrue);
    expect(state.route, AudioRoute.bluetooth);
    expect(state.routes, {AudioRoute.earpiece, AudioRoute.bluetooth});
  });

  test('survives a report with nothing in it', () {
    final state = CallsState.fromMap(const {});
    expect(state.calls, isEmpty);
    expect(state.primary, isNull);
    expect(state.secondary, isNull);
    expect(state.route, AudioRoute.earpiece);
    final call = Call.fromMap(const {'id': 'x', 'connectedAt': 0});
    expect(call.status, CallStatus.ending);
    expect(call.connectedAt, isNull);
  });

  test('a ringing call comes first and a held one after the active', () {
    const ringing = Call(id: 'r', status: CallStatus.ringing);
    const active = Call(id: 'a', status: CallStatus.active);
    const held = Call(id: 'h', status: CallStatus.holding);
    expect(const CallsState(calls: [held, active]).primary, active);
    expect(const CallsState(calls: [held, active]).secondary, held);
    expect(const CallsState(calls: [held, active, ringing]).primary, ringing);
    // Each status has its place, so two calls never swap at random.
    for (final status in CallStatus.values) {
      final state = CallsState(
        calls: [
          Call(id: 'x', status: status),
          ringing,
        ],
      );
      expect(state.primary, status == CallStatus.ringing ? isNotNull : ringing);
    }
  });

  test('people in a conference are shown as one call', () {
    const parent = Call(id: 'p', status: CallStatus.active, conference: true);
    const state = CallsState(
      calls: [
        Call(id: '1', status: CallStatus.active, parentId: 'p'),
        Call(id: '2', status: CallStatus.active, parentId: 'p'),
        parent,
      ],
    );
    expect(state.visible, [parent]);
    expect(state.secondary, isNull);
  });

  test('the screen goes dark at the ear only while talking', () {
    CallsState at(CallStatus status, [AudioRoute route = .earpiece]) =>
        CallsState(
          calls: [Call(id: 'a', status: status)],
          route: route,
        );
    expect(at(CallStatus.active).atEar, isTrue);
    expect(at(CallStatus.dialing).atEar, isTrue);
    expect(at(CallStatus.connecting).atEar, isTrue);
    expect(at(CallStatus.ringing).atEar, isFalse);
    expect(at(CallStatus.ending).atEar, isFalse);
    expect(at(CallStatus.active, AudioRoute.speaker).atEar, isFalse);
  });
}
