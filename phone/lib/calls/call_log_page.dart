import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/access.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/app/when.dart';
import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/calls/dial_pad_page.dart';
import 'package:suite_phone/calls/dialer.dart';
import 'package:suite_phone/calls/history_page.dart';
import 'package:suite_phone/contacts/avatar.dart';
import 'package:suite_phone/contacts/empty.dart';

const readCallLog = 'android.permission.READ_CALL_LOG';
const writeCallLog = 'android.permission.WRITE_CALL_LOG';

/// The name to show for a logged number.
String callerName(Services services, LoggedCall call) {
  if (call.number.isEmpty) return 'Hidden number';
  final contact = services.directory.byNumber(call.number);
  if (contact != null) return contact.name;
  return call.cachedName.isEmpty ? call.number : call.cachedName;
}

/// The Calls tab.
class CallLogPage extends StatefulWidget {
  const new({required this.services, super.key});

  final Services services;

  @override
  State<CallLogPage> createState() => _CallLogPageState();
}

class _CallLogPageState extends State<CallLogPage> {
  List<LoggedCall>? _calls;
  String? _error;
  var _inFront = false;
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<void>? _changes;

  Services get _services => widget.services;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_load()));
    _changes = _services.android.changes.listen((_) => _load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final inFront = Visibility.of(context);
    if (inFront && !_inFront) unawaited(_load());
    _inFront = inFront;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_changes?.cancel());
    super.dispose();
  }

  Future<void> _load() async {
    final android = _services.android;
    List<LoggedCall>? calls;
    String? error;
    try {
      if (!await android.hasPermissions([readCallLog])) return;
      calls = await _services.log.all();
    } on PlatformException catch (e) {
      error = e.message ?? e.code;
    }
    if (mounted) {
      setState(() {
        _calls = calls;
        _error = error;
      });
    }
    if (error == null) await _clearNotice();
  }

  /// Seeing the list is seeing the missed calls. It is also loaded behind
  /// another tab or app, and then the notice has to stay.
  Future<void> _clearNotice() async {
    final app = WidgetsBinding.instance.lifecycleState;
    if (!_inFront || (app ?? .resumed) != .resumed) return;
    final android = _services.android;
    try {
      if (await android.isDefaultDialer()) await android.clearMissedCalls();
    } on PlatformException {
      // The list is what counts; the notice goes the next time.
    }
  }

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _clear() async {
    final sure = await confirmDestructive(
      context,
      title: 'Delete the whole call log?',
      message: 'Every entry is removed from the phone.',
    );
    if (!sure || !mounted) return;
    await attempt(context, 'delete the log', _services.log.deleteAll);
    await _load();
  }

  Widget _row(CallGroup group, DateTime now) {
    final call = group.latest;
    final name = callerName(_services, call);
    final missed = call.kind == CallKind.missed;
    final count = group.calls.length > 1 ? ' (${group.calls.length})' : '';
    return ListTile(
      leading: Avatar(
        android: _services.android,
        name: name,
        photoUri: _services.directory.byNumber(call.number)?.photoUri,
      ),
      title: Text(
        '$name$count',
        style: missed
            ? TextStyle(color: Theme.of(context).colorScheme.error)
            : null,
      ),
      subtitle: Row(
        children: [
          Icon(callKindIcons[call.kind], size: AppSpacing.md),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              '${callKindNames[call.kind]} · ${timeOf(context, call.at)}',
            ),
          ),
        ],
      ),
      trailing: call.number.isEmpty
          ? null
          : IconButton(
              tooltip: 'Call $name',
              icon: const Icon(Icons.call),
              onPressed: () => dial(context, _services.android, call.number),
            ),
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => HistoryPage(services: _services, group: group),
          ),
        );
        await _load();
      },
    );
  }

  Widget _list() {
    if (_error != null) {
      return Empty(
        icon: Icons.error_outline,
        title: 'The call log could not be read',
        message: '$_error Open the app again to retry.',
      );
    }
    final calls = _calls;
    if (calls == null) return const Center(child: CircularProgressIndicator());
    if (calls.isEmpty) {
      return const Empty(
        icon: Icons.history,
        title: 'No calls yet',
        message: 'Open the dial pad to make one.',
      );
    }
    final now = DateTime.now();
    final groups = groupCalls(calls);
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: groups.length,
      itemBuilder: (context, i) {
        final day = dayOf(groups[i].latest.at);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (i == 0 || dayOf(groups[i - 1].latest.at) != day)
              SectionHeader(
                dayName(day, now),
                padding: SectionHeader.defaultPadding,
              ),
            _row(groups[i], now),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Calls'),
      actions: [
        if (_calls?.isNotEmpty ?? false)
          IconButton(
            tooltip: 'Delete all',
            icon: const Icon(Icons.delete_sweep),
            onPressed: _clear,
          ),
      ],
    ),
    floatingActionButton: FloatingActionButton(
      heroTag: null,
      tooltip: 'Dial pad',
      onPressed: () => _open(DialPadPage(services: _services)),
      child: const Icon(Icons.dialpad),
    ),
    body: PermissionGate(
      android: _services.android,
      permissions: const [readCallLog, writeCallLog],
      icon: Icons.history,
      title: 'Your call log',
      reason: 'To list your calls, Phone needs access to the call log.',
      onGranted: () {
        unawaited(_load());
        unawaited(_services.directory.reload());
      },
      child: ListenableBuilder(
        listenable: _services.directory,
        builder: (context, _) => _list(),
      ),
    ),
  );
}
