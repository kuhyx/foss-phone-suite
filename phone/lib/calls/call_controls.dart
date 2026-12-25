import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/calls/call_state.dart';
import 'package:suite_phone/calls/key_pad.dart';

/// A large button with its name underneath: hit without looking.
class CallButton extends StatelessWidget {
  const new({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.tone,
    this.selected = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final AppButtonTone? tone;
  final bool selected;

  Widget _button() {
    final tone = this.tone;
    if (tone != null) {
      // one-look: big coloured button to answer or end a call
      return IconButton.filled(
        tooltip: label,
        style: AppButton.filled(tone).merge(AppButton.big),
        onPressed: onPressed,
        icon: Icon(icon),
      );
    }
    final button = selected ? IconButton.filled : IconButton.new;
    // one-look: call buttons are big to hit during a call
    return button(
      tooltip: label,
      style: AppButton.big,
      isSelected: selected,
      onPressed: onPressed,
      icon: Icon(icon),
    );
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 96,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _button(),
        ExcludeSemantics(child: Text(label, textAlign: TextAlign.center)),
      ],
    ),
  );
}

class RingingControls extends StatelessWidget {
  const new({
    required this.holds,
    required this.onAnswer,
    required this.onDecline,
    this.onReply,
    super.key,
  });

  /// Answering puts the running call on hold.
  final bool holds;
  final VoidCallback onAnswer;
  final VoidCallback onDecline;
  final VoidCallback? onReply;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (onReply != null)
        TextButton.icon(
          onPressed: onReply,
          icon: const Icon(Icons.message),
          label: const Text('Decline with a text'),
        ),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: AppSpacing.xxl,
        runSpacing: AppSpacing.md,
        children: [
          CallButton(
            icon: Icons.call_end,
            label: 'Decline',
            tone: AppButtonTone.danger,
            onPressed: onDecline,
          ),
          CallButton(
            icon: Icons.call,
            label: holds ? 'Hold and answer' : 'Answer',
            tone: AppButtonTone.success,
            onPressed: onAnswer,
          ),
        ],
      ),
    ],
  );
}

const Map<AudioRoute, String> _routeNames = {
  AudioRoute.earpiece: 'Phone',
  AudioRoute.wired: 'Headset',
  AudioRoute.speaker: 'Speaker',
  AudioRoute.bluetooth: 'Bluetooth',
};

const Map<AudioRoute, IconData> _routeIcons = {
  AudioRoute.earpiece: Icons.phone_in_talk,
  AudioRoute.wired: Icons.headset,
  AudioRoute.speaker: Icons.volume_up,
  AudioRoute.bluetooth: Icons.bluetooth_audio,
};

class OngoingControls extends StatefulWidget {
  const new({
    required this.state,
    required this.call,
    required this.onAction,
    required this.onAddCall,
    super.key,
  });

  final CallsState state;
  final Call call;
  final void Function(String action, [Map<String, Object?> args]) onAction;
  final VoidCallback onAddCall;

  @override
  State<OngoingControls> createState() => _OngoingControlsState();
}

class _OngoingControlsState extends State<OngoingControls> {
  var _keypad = false;
  var _typed = '';

  CallsState get _state => widget.state;
  Call get _call => widget.call;

  /// Speaker on and off; with a headset or Bluetooth, a list to pick from.
  Future<void> _audio() async {
    // A plugged-in headset replaces the earpiece.
    final ear = _state.routes.contains(AudioRoute.wired)
        ? AudioRoute.wired
        : AudioRoute.earpiece;
    var route = _state.route == AudioRoute.speaker ? ear : AudioRoute.speaker;
    if (_state.routes.length > 2) {
      final chosen = await showModalBottomSheet<AudioRoute>(
        context: context,
        builder: (context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final option in _state.routes)
                ListTile(
                  leading: Icon(_routeIcons[option]),
                  title: Text(_routeNames[option]!),
                  selected: option == _state.route,
                  onTap: () => Navigator.pop(context, option),
                ),
            ],
          ),
        ),
      );
      if (chosen == null) return;
      route = chosen;
    }
    widget.onAction('route', {'route': route.name});
  }

  void _tone(String typed) {
    final key = typed == '+' ? '0' : typed; // There is no tone for a held 0.
    setState(() => _typed += key);
    widget.onAction('dtmf', {'id': _call.id, 'key': key});
  }

  Widget _pad() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(_typed, style: Theme.of(context).textTheme.headlineSmall),
      SizedBox(height: 240, child: KeyPad(onKey: _tone)),
    ],
  );

  Widget _postDial() => AppCard(
    child: Column(
      children: [
        Text('Send ${_call.postDial} now?'),
        Wrap(
          children: [
            for (final (label, send) in [
              ('Do not send', false),
              ('Send', true),
            ])
              TextButton(
                onPressed: () =>
                    widget.onAction('postDial', {'id': _call.id, 'on': send}),
                child: Text(label),
              ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final held = _call.status == CallStatus.holding;
    final second = _state.secondary;
    final many = _state.routes.length > 2;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_call.postDial.isNotEmpty) _postDial(),
        if (_keypad)
          _pad()
        else
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.md,
            children: [
              CallButton(
                icon: _state.muted ? Icons.mic_off : Icons.mic,
                label: 'Mute',
                selected: _state.muted,
                onPressed: () => widget.onAction('mute', {'on': !_state.muted}),
              ),
              CallButton(
                icon: many ? _routeIcons[_state.route]! : Icons.volume_up,
                label: many ? 'Audio' : 'Speaker',
                selected: _state.route == AudioRoute.speaker,
                onPressed: _audio,
              ),
              CallButton(
                icon: held ? Icons.play_arrow : Icons.pause,
                label: held ? 'Resume' : 'Hold',
                selected: held,
                onPressed: _call.canHold
                    ? () => widget.onAction(held ? 'unhold' : 'hold', {
                        'id': _call.id,
                      })
                    : null,
              ),
              CallButton(
                icon: Icons.add_call,
                label: 'Add call',
                onPressed: widget.onAddCall,
              ),
              if (second?.status == CallStatus.holding)
                CallButton(
                  icon: Icons.swap_calls,
                  label: 'Swap',
                  onPressed: () =>
                      widget.onAction('unhold', {'id': second!.id}),
                ),
              if (second != null && _call.canMerge)
                CallButton(
                  icon: Icons.merge,
                  label: 'Merge',
                  onPressed: () => widget.onAction('merge', {'id': _call.id}),
                ),
            ],
          ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.xxl,
          children: [
            CallButton(
              icon: Icons.dialpad,
              label: _keypad ? 'Hide keys' : 'Keypad',
              selected: _keypad,
              onPressed: () => setState(() => _keypad = !_keypad),
            ),
            CallButton(
              icon: Icons.call_end,
              label: 'End call',
              tone: AppButtonTone.danger,
              onPressed: () => widget.onAction('hangUp', {'id': _call.id}),
            ),
          ],
        ),
      ],
    );
  }
}
