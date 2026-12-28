import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/sms/relay/qr_view.dart';
import 'package:suite_phone/sms/relay/relay_android.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/sms_access.dart';

/// Links this app to Google Messages, which then sends RCS chats for it, or
/// ends the link.
class LinkPage extends StatefulWidget {
  const new({required this.sms, super.key});

  final Sms sms;

  @override
  State<LinkPage> createState() => _LinkPageState();
}

class _LinkPageState extends State<LinkPage> {
  /// A code lasts about half a minute.
  static const _lifetime = Duration(seconds: 25);

  late final AppLifecycleListener _lifecycle;
  Timer? _renewal;
  String? _code;
  String? _problem;
  var _asking = false;
  var _visible = true;

  RelayAndroid get _relay => widget.sms.relay;
  SmsAccess get _access => widget.sms.access;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: _show, onHide: _hide);
    _access.addListener(_update);
    _update();
  }

  @override
  void dispose() {
    _renewal?.cancel();
    _lifecycle.dispose();
    _access.removeListener(_update);
    _relay.stopPairing().ignore();
    super.dispose();
  }

  void _show() {
    _visible = true;
    _code = null;
    // The user may come back from Android's list of default apps.
    unawaited(_access.check());
  }

  /// The code on a photo must stay good while Google Messages scans it.
  void _hide() {
    _visible = false;
    _renewal?.cancel();
  }

  void _update() {
    if (_access.paired) {
      _renewal?.cancel();
      _code = null;
      _problem = null;
    } else if (_code == null && _problem == null) {
      unawaited(_renew());
    }
  }

  Future<void> _renew() async {
    if (_asking) return;
    _asking = true;
    String? code;
    String? problem;
    try {
      code = await _relay.pair();
    } on PlatformException catch (e) {
      problem = e.message ?? 'Try again.';
    }
    _asking = false;
    if (!mounted || _access.paired) return;
    setState(() {
      _code = code;
      _problem = problem;
    });
    if (code != null && _visible) _renewal = Timer(_lifetime, _renew);
  }

  void _retry() {
    setState(() => _problem = null);
    unawaited(_renew());
  }

  Future<void> _unlink() async {
    final sure = await confirmDestructive(
      context,
      title: 'Unlink Google Messages?',
      message: 'Phone then sends no RCS chats until you link it again.',
      confirmLabel: 'Unlink',
    );
    if (!sure || !mounted) return;
    await attempt(context, 'tell Google Messages', _relay.unpair);
    await _access.check();
  }

  List<Widget> _linked() => [
    if (_access.isDefault) ...[
      const Text(
        'Phone is linked. One step is left: Google Messages sends only while '
        'it is the default SMS app. Phone still shows all messages then.',
      ),
      FilledButton(
        onPressed: () =>
            attempt(context, 'open the default apps', _relay.openDefaultApps),
        child: const Text('Choose the SMS app'),
      ),
    ] else
      const Text(
        'Phone is linked. Google Messages sends what you write here, as an '
        'RCS chat where the other side has it, and tells you about new '
        'messages.',
      ),
    OutlinedButton(onPressed: _unlink, child: const Text('Unlink')),
  ];

  List<Widget> _unlinked() => [
    const Text(
      'Only Google Messages can send RCS chats on Android. It sends them for '
      'Phone as well once the two are linked. They talk over a server of '
      'Google, encrypted, so that needs the internet.',
    ),
    const Text(
      'In Google Messages tap your picture, then Device pairing, and scan '
      'this code. It has to be on another screen for that, such as on a photo '
      'taken with a second device. It changes every half minute.',
    ),
    if (_problem case final problem?) ...[
      Text(
        'Could not get a code. $problem',
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      FilledButton(onPressed: _retry, child: const Text('Try again')),
    ] else
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: switch (_code) {
            final code? => QrView(code),
            null => const CircularProgressIndicator(),
          },
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('RCS chats')),
    body: ListenableBuilder(
      listenable: _access,
      builder: (context, _) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: _access.paired ? _linked() : _unlinked(),
          ),
        ),
      ),
    ),
  );
}
