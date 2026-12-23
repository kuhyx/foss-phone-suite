import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/calls/call_log_page.dart';
import 'package:suite_phone/calls/dial_pad_page.dart';
import 'package:suite_phone/contacts/contacts_page.dart';
import 'package:suite_phone/contacts/transfer.dart';

const _dismissed = 'default_dialer_dismissed';
const _notifications = 'android.permission.POST_NOTIFICATIONS';

/// Behind Calls and Contacts.
const _messagesTab = 2;

/// The tabs, and the offer to become the default phone app.
class HomePage extends StatefulWidget {
  const new({required this.services, super.key});

  final Services services;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  var _tab = 0;
  var _offer = false;
  StreamSubscription<Launch>? _launches;
  late final AppLifecycleListener _lifecycle;

  Services get _services => widget.services;
  Android get _android => widget.services.android;

  @override
  void initState() {
    super.initState();
    _launches = _android.launches.listen(_handle);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(_checkRole());
        unawaited(_services.directory.reload());
      },
    );
    unawaited(_start());
  }

  @override
  void dispose() {
    unawaited(_launches?.cancel());
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    await _checkRole();
    await _services.directory.reload();
    final launch = await _android.initialLaunch();
    if (mounted) _handle(launch);
  }

  Future<void> _checkRole() async {
    final offer =
        !await _android.isDefaultDialer() &&
        !await _android.getFlag(_dismissed);
    if (mounted) setState(() => _offer = offer);
  }

  Future<void> _becomeDefault() async {
    if (await _android.requestDefaultDialer()) {
      // Without this the incoming call could not be announced.
      await _android.requestPermissions([_notifications]);
    }
    await _checkRole();
  }

  Future<void> _dismiss() async {
    await _android.setFlag(_dismissed);
    if (mounted) setState(() => _offer = false);
  }

  /// Any app can send a link, so a broken one must not throw, as
  /// [Uri.decodeComponent] does.
  static String _decode(String text) => text.replaceAllMapped(
    RegExp('%([0-9A-Fa-f]{2})'),
    (code) => String.fromCharCode(int.parse(code[1]!, radix: 16)),
  );

  /// A `tel:` link, a `.vcf` file or the missed-call notification.
  void _handle(Launch launch) {
    final data = launch.data;
    final isDial = switch (launch.action) {
      'android.intent.action.DIAL' => true,
      'android.intent.action.VIEW' => data.startsWith('tel:'),
      _ => false,
    };
    if (launch.action == 'com.kuhy.phone.CALL_LOG') {
      Navigator.popUntil(context, (route) => route.isFirst);
      setState(() => _tab = 0);
    } else if (isDial) {
      final number = data.startsWith('tel:') ? _decode(data.substring(4)) : '';
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => DialPadPage(services: _services, number: number),
        ),
      );
    } else if (launch.action == 'android.intent.action.VIEW' &&
        launch.type.contains('vcard')) {
      setState(() => _tab = 1);
      unawaited(importContacts(context, _services, uri: data));
    }
  }

  Widget _banner() => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.4,
    ),
    child: SingleChildScrollView(
      child: Card(
        margin: const EdgeInsets.all(AppSpacing.sm),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Make Phone your default phone app to get its call screen, '
                'block numbers and see missed calls.',
              ),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: _dismiss, child: const Text('Not now')),
                  FilledButton(
                    onPressed: _becomeDefault,
                    child: const Text('Set as default'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final messages = _services.messaging.tab;
    // Sideways, the banner and the keyboard would leave no room for the page.
    final offer = _offer && MediaQuery.viewInsetsOf(context).bottom == 0;
    final pages = <Widget>[
      CallLogPage(services: _services),
      ContactsPage(services: _services),
      if (messages != null)
        messages(_services, () => setState(() => _tab = _messagesTab)),
    ];
    return Scaffold(
      // Needs the context inside: this Scaffold already made room for the
      // keyboard and the system bar, so the pages must not do it again.
      body: Builder(
        builder: (context) => Column(
          children: [
            if (offer) SafeArea(bottom: false, child: _banner()),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: offer,
                child: IndexedStack(index: _tab, children: pages),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (tab) => setState(() => _tab = tab),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.call), label: 'Calls'),
          const NavigationDestination(
            icon: Icon(Icons.people),
            label: 'Contacts',
          ),
          if (messages != null)
            const NavigationDestination(
              icon: Icon(Icons.message),
              label: 'Messages',
            ),
        ],
      ),
    );
  }
}
