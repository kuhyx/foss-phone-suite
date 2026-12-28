import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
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
  late final AppLifecycleListener _lifecycle;

  /// Counts the tries to link: an answer to an older one is of no use.
  int _try = 0;
  bool _busy = false;
  String? _emoji;
  String? _problem;

  RelayAndroid get _relay => widget.sms.relay;
  SmsAccess get _access => widget.sms.access;

  @override
  void initState() {
    super.initState();
    // The user may come back from Android's list of default apps.
    _lifecycle = AppLifecycleListener(onShow: _access.check);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    if (_busy) _stop();
    super.dispose();
  }

  void _stop() {
    _try++;
    _busy = false;
    _emoji = null;
    _relay.stopPairing().ignore();
  }

  Future<void> _link() async {
    final mine = ++_try;
    setState(() {
      _busy = true;
      _problem = null;
    });
    String? problem;
    try {
      final emoji = await _relay.signIn();
      // Stopped meanwhile: Google Messages must not go on asking.
      if (mine != _try) return _relay.stopPairing().ignore();
      if (emoji != null) {
        setState(() => _emoji = emoji);
        await _relay.confirm();
        await _access.check();
      }
    } on PlatformException catch (e) {
      problem = e.message ?? 'Try again.';
    }
    if (mine != _try) return;
    setState(() {
      _busy = false;
      _emoji = null;
      _problem = problem;
    });
  }

  Future<void> _unlink() async {
    final sure = await confirmDestructive(
      context,
      title: 'Unlink Google Messages?',
      message:
          'Phone then forgets the Google login and sends no RCS chats until '
          'you link it again.',
      confirmLabel: 'Unlink',
    );
    if (!sure || !mounted) return;
    await attempt(context, 'tell Google Messages', _relay.unpair);
    await _access.check();
  }

  List<Widget> _linked() => [
    if (_access.isDefault)
      ..._choose('Phone is linked, but')
    else
      const Text(
        'Phone is linked. Google Messages sends what you write here, as an '
        'RCS chat where the other side has it, and tells you about new '
        'messages.',
      ),
    OutlinedButton(onPressed: _unlink, child: const Text('Unlink')),
  ];

  /// Google Messages answers nobody while another app has its place.
  List<Widget> _choose(String start) => [
    Text(
      '$start Google Messages sends only while it is the default SMS app. '
      'Phone still shows all messages then.',
    ),
    FilledButton(
      onPressed: () =>
          attempt(context, 'open the default apps', _relay.openDefaultApps),
      child: const Text('Choose the SMS app'),
    ),
  ];

  List<Widget> _unlinked() => [
    const Text(
      'Only Google Messages can send RCS chats on Android. It sends them for '
      'Phone as well once the two are linked. They talk over a server of '
      'Google, encrypted, so that needs the internet.',
    ),
    if (_access.isDefault)
      ..._choose('First choose it as the SMS app:')
    else if (_emoji case final emoji?)
      ..._confirm(emoji)
    else if (_busy)
      const Center(child: CircularProgressIndicator())
    else
      ..._signIn(),
  ];

  List<Widget> _signIn() => [
    const Text(
      'To link them, sign in with the Google account that Google Messages '
      'uses.',
    ),
    const Text(
      'Phone then keeps a login to your whole Google account, not only to '
      'your messages. It stays on this phone, in no backup, until you unlink.',
    ),
    const Text(
      'Google does not offer this to other apps. It may stop working at any '
      'time.',
    ),
    if (_problem case final problem?)
      Text(
        'Could not link. $problem',
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    FilledButton(onPressed: _link, child: const Text('Sign in to Google')),
  ];

  List<Widget> _confirm(String emoji) => [
    const Text('Tap this emoji in Google Messages now. Then come back.'),
    Center(child: Text(emoji, style: const TextStyle(fontSize: 96))),
    const LinearProgressIndicator(),
    FilledButton(
      onPressed: () =>
          attempt(context, 'open Google Messages', _relay.openGoogleMessages),
      child: const Text('Open Google Messages'),
    ),
    OutlinedButton(
      onPressed: () => setState(_stop),
      child: const Text('Cancel'),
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
