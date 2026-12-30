import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/app/consent.dart';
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
      problem = e.message ?? 'Retry';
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
      title: 'Unlink?',
      message: '✕ RCS',
      confirmLabel: 'Unlink',
    );
    if (!sure || !mounted) return;
    await attempt(context, 'Unlink', _relay.unpair);
    await _access.check();
  }

  List<Widget> _linked() => [
    if (_access.isDefault) ...[_linkedNote(), ..._choose()] else _linkedNote(),
    OutlinedButton(onPressed: _unlink, child: const Text('Unlink')),
  ];

  Widget _linkedNote() => const Row(
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: AppSpacing.sm,
    children: [Icon(Icons.link), Text('Linked')],
  );

  /// Google Messages answers nobody while another app has its place.
  List<Widget> _choose() => [
    const Text('Google Messages', textAlign: TextAlign.center),
    FilledButton.icon(
      onPressed: () => attempt(context, 'Default', _relay.openDefaultApps),
      icon: const Icon(Icons.sms),
      label: const Text('Default'),
    ),
  ];

  List<Widget> _unlinked() => [
    if (_access.isDefault)
      ..._choose()
    else if (_emoji case final emoji?)
      ..._confirm(emoji)
    else if (_busy)
      const Center(child: AppProgress())
    else
      ..._signIn(),
  ];

  List<Widget> _signIn() => [
    const Text(linkConsent),
    const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: AppSpacing.sm,
      children: [Icon(Icons.warning_amber), Text('Unofficial')],
    ),
    if (_problem case final problem?)
      Text(
        '✕ $problem',
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    FilledButton.icon(
      onPressed: _link,
      icon: const Icon(Icons.login),
      label: const Text('Google'),
    ),
  ];

  List<Widget> _confirm(String emoji) => [
    const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: AppSpacing.sm,
      children: [Icon(Icons.touch_app), Text('Tap')],
    ),
    Center(child: Text(emoji, style: const TextStyle(fontSize: 96))),
    const LinearProgressIndicator(),
    FilledButton.icon(
      onPressed: () => attempt(context, 'Open', _relay.openGoogleMessages),
      icon: const Icon(Icons.open_in_new),
      label: const Text('Google Messages'),
    ),
    OutlinedButton(
      onPressed: () => setState(_stop),
      child: const Text('Cancel'),
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('RCS')),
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
