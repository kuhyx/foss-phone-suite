import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/app/when.dart';
import 'package:suite_phone/calls/call_controls.dart';
import 'package:suite_phone/calls/call_state.dart';
import 'package:suite_phone/contacts/avatar.dart';

const Map<CallStatus, String> _status = {
  CallStatus.ringing: 'Incoming call',
  CallStatus.selectSim: 'Choose a SIM',
  CallStatus.connecting: 'Calling…',
  CallStatus.dialing: 'Calling…',
  CallStatus.active: 'In call',
  CallStatus.holding: 'On hold',
  CallStatus.ending: 'Call ended',
};

/// The screen of a ringing or running call.
class CallScreen extends StatefulWidget {
  const new({required this.services, super.key});

  final Services services;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  CallsState? _state;
  List<Sim> _sims = const [];
  var _atEar = false;
  StreamSubscription<CallsState>? _changes;
  late final Timer _tick;

  Services get _services => widget.services;
  Android get _android => widget.services.android;

  @override
  void initState() {
    super.initState();
    _changes = _android.callChanges.listen(_apply);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_state?.primary?.connectedAt != null) setState(() {});
    });
    unawaited(_start());
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    _tick.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final state = await _android.calls();
    if (mounted && _state == null) _apply(state);
    await _services.directory.reload();
  }

  void _apply(CallsState state) {
    setState(() => _state = state);
    if (state.atEar != _atEar) {
      _atEar = state.atEar;
      unawaited(_android.setProximity(on: _atEar));
    }
    if (state.calls.isEmpty) unawaited(_android.closeCallScreen());
    if (state.primary?.status == CallStatus.selectSim && _sims.isEmpty) {
      unawaited(_loadSims());
    }
  }

  Future<void> _loadSims() async {
    try {
      final sims = await _android.sims();
      if (mounted) setState(() => _sims = sims);
    } on PlatformException catch (e) {
      if (mounted) showError(context, 'Could not list the SIMs. ${e.message}');
    }
  }

  void _act(String action, [Map<String, Object?> args = const {}]) => unawaited(
    attempt(context, 'do that', () => _android.callAction(action, args)),
  );

  String _name(Call call) {
    if (call.conference) return 'Conference';
    final contact = _services.directory.byNumber(call.number);
    if (contact != null) return contact.name;
    if (call.name.isNotEmpty) return call.name;
    return call.number.isEmpty ? 'Hidden number' : call.number;
  }

  Widget _header(Call call) {
    final theme = Theme.of(context).textTheme;
    final red = Theme.of(context).colorScheme.error;
    final name = _name(call);
    final connected = call.connectedAt;
    final timer = call.status == CallStatus.active && connected != null
        ? clock(DateTime.now().difference(connected))
        : null;
    return Column(
      children: [
        Text(_status[call.status]!, style: theme.titleMedium),
        const SizedBox(height: AppSpacing.md),
        Avatar(
          android: _android,
          name: name,
          photoUri: _services.directory.byNumber(call.number)?.photoUri,
          radius: AppSpacing.xxl,
        ),
        const SizedBox(height: AppSpacing.md),
        Text(name, style: theme.headlineMedium, textAlign: TextAlign.center),
        if (name != call.number && call.number.isNotEmpty)
          Text(call.number, style: theme.titleMedium),
        if (call.warning case final warning?)
          Text(
            warning,
            style: theme.titleMedium?.copyWith(color: red),
            textAlign: TextAlign.center,
          ),
        if (timer != null) Text(timer, style: theme.titleLarge),
      ],
    );
  }

  Widget _controls(CallsState state, Call call) {
    switch (call.status) {
      case CallStatus.ringing:
        return RingingControls(
          holds: state.visible.length > 1,
          onAnswer: () => _act('answer', {'id': call.id}),
          onDecline: () => _act('decline', {'id': call.id}),
          onReply:
              _services.messaging.declineWithText == null || call.number.isEmpty
              ? null
              : () => unawaited(
                  _services.messaging.declineWithText!(
                    context,
                    _services,
                    call.number,
                    decline: () => _act('decline', {'id': call.id}),
                  ),
                ),
        );
      case CallStatus.selectSim:
        return Column(
          children: [
            for (final sim in _sims)
              ListTile(
                leading: const Icon(Icons.sim_card),
                title: Text(sim.label),
                onTap: () => _act('selectSim', {'id': call.id, 'sim': sim.id}),
              ),
            TextButton(
              onPressed: () => _act('hangUp', {'id': call.id}),
              child: const Text('Cancel'),
            ),
          ],
        );
      case CallStatus.connecting ||
          CallStatus.dialing ||
          CallStatus.active ||
          CallStatus.holding ||
          CallStatus.ending:
        return OngoingControls(
          // The keypad and its digits belong to one call.
          key: ValueKey(call.id),
          state: state,
          call: call,
          onAction: _act,
          onAddCall: () => unawaited(
            attempt(context, 'open the dial pad', _android.openDialPad),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final call = state?.primary;
    if (state == null || call == null) return const Scaffold();
    final other = state.secondary;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _services.directory,
          builder: (context, _) => LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth > box.maxHeight;
              final top = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (other != null)
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        title: Text(_name(other)),
                        subtitle: Text(_status[other.status]!),
                      ),
                    ),
                  _header(call),
                ],
              );
              final bottom = _controls(state, call);
              Widget scroll(Widget child) => Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: child,
                ),
              );
              if (wide) {
                return Row(
                  children: [
                    Expanded(child: scroll(top)),
                    Expanded(child: scroll(bottom)),
                  ],
                );
              }
              return scroll(
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: box.maxHeight - AppSpacing.md * 2,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [top, bottom],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
