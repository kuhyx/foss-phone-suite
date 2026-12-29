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
import 'package:suite_phone/calls/ratings.dart';
import 'package:suite_phone/calls/spam.dart';
import 'package:suite_phone/contacts/avatar.dart';
import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/contact_page.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/contacts/empty.dart';
import 'package:suite_phone/contacts/fold.dart';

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
  SpamList? _spam;

  /// Whether strangers may be looked up; null until the user chose.
  bool? _lookup;
  var _rating = false;
  var _onlySpam = false;
  var _query = '';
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
    // Until the contacts are known nobody counts as a stranger.
    _services.directory.addListener(_rate);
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
    _services.directory.removeListener(_rate);
    _lifecycle.dispose();
    unawaited(_changes?.cancel());
    super.dispose();
  }

  Future<void> _load() async {
    final android = _services.android;
    List<LoggedCall>? calls;
    SpamList? spam;
    bool? lookup;
    String? error;
    try {
      if (!await android.hasPermissions([readCallLog])) return;
      calls = await _services.log.all();
      spam = await _spamAmong(calls);
      lookup = await _services.ratings.wanted();
    } on PlatformException catch (e) {
      error = e.message ?? e.code;
    }
    if (mounted) {
      setState(() {
        _calls = calls;
        _spam = spam;
        _lookup = lookup;
        _error = error;
      });
      unawaited(_rate());
    }
    if (error == null) await _clearNotice();
  }

  Future<SpamList> _spamAmong(List<LoggedCall> calls) =>
      _services.spam.list(calls, isContact: _services.directory.has);

  /// Looks up the strangers of the last month, then shows what is new.
  Future<void> _rate() async {
    final (calls, spam) = (_calls, _spam);
    if (_rating || _lookup != true || calls == null || spam == null) return;
    _rating = true;
    final now = DateTime.now();
    final recent = calls.where(
      (call) => now.difference(call.at) < const Duration(days: 30),
    );
    try {
      await _services.ratings.keepOnly({
        for (final call in calls) ?polishNumber(call.number),
      });
      await _services.spam.rate(spam, recent.map((call) => call.number), now);
      final news = await _spamAmong(_calls ?? calls);
      if (mounted) setState(() => _spam = news);
    } on PlatformException {
      // The list stays as it is.
    } finally {
      _rating = false;
    }
  }

  Future<void> _setLookup({required bool on}) async {
    final android = _services.android;
    await attempt(context, 'remember this', () async {
      if (on && !await android.requestPermissions([readContacts])) {
        throw PlatformException(
          code: 'denied',
          message: 'Phone has to know your contacts, to leave them out.',
        );
      }
      await _services.ratings.want(on: on);
      await _services.directory.reload();
    });
    await _load();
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
    final spam = _spam?.reasonFor(call.number);
    final red = Theme.of(context).colorScheme.error;
    final count = group.calls.length > 1 ? ' (${group.calls.length})' : '';
    return ListTile(
      leading: Avatar(
        android: _services.android,
        name: name,
        photoUri: _services.directory.byNumber(call.number)?.photoUri,
      ),
      title: Text(
        '$name$count',
        style: missed || spam != null ? TextStyle(color: red) : null,
      ),
      subtitle: Row(
        children: [
          Icon(
            spam == null ? callKindIcons[call.kind] : Icons.report,
            size: AppSpacing.md,
            color: spam == null ? null : red,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              [
                ?spam?.label,
                callKindNames[call.kind],
                timeOf(context, call.at),
              ].join(' · '),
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
            builder: (_) =>
                HistoryPage(services: _services, group: group, spam: spam),
          ),
        );
        await _load();
      },
    );
  }

  bool get _isNumber => RegExp(r'^\s*\+?[0-9 ()-]{3,}$').hasMatch(_query);

  /// The contacts and calls that fit what is typed, or else the closest ones.
  (List<ContactSummary>, List<CallGroup>) _search(List<CallGroup> groups) {
    if (_query.trim().isEmpty) return (const [], groups);
    final contacts = _onlySpam
        ? const <ContactSummary>[]
        : _services.directory.contacts;
    String nameOf(CallGroup group) => callerName(_services, group.latest);
    final people = contacts
        .where((c) => matchesQuery(c.name, c.numbers, _query))
        .toList();
    final found = groups
        .where((g) => matchesQuery(nameOf(g), [g.number], _query))
        .toList();
    if (people.isNotEmpty || found.isNotEmpty) return (people, found);
    return (
      closestTo(
        _query,
        contacts,
        name: (c) => c.name,
        numbers: (c) => c.numbers,
      ),
      closestTo(_query, groups, name: nameOf, numbers: (g) => [g.number]),
    );
  }

  Widget _person(ContactSummary contact) => ListTile(
    leading: Avatar(
      android: _services.android,
      name: contact.name,
      photoUri: contact.photoUri,
      version: contact,
    ),
    title: Text(contact.name),
    subtitle: const Text('Contact'),
    onTap: () => _open(ContactPage(services: _services, id: contact.id)),
  );

  Widget _question() => Padding(
    padding: const EdgeInsets.all(AppSpacing.md),
    child: AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Warn of unknown spam callers?',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'When a stranger with a Polish number calls, Phone can look the '
            'number up on odebractelefon.pl, where people rate callers. The '
            'site sees the number and your IP address. Your contacts and '
            'whoever you talked to are never looked up.',
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerRight,
            child: OverflowBar(
              spacing: AppSpacing.sm,
              children: [
                TextButton(
                  onPressed: () => _setLookup(on: false),
                  child: const Text('No'),
                ),
                FilledButton(
                  onPressed: () => _setLookup(on: true),
                  child: const Text('Turn on'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _switch() => SwitchListTile(
    title: const Text('Look up strangers'),
    subtitle: const Text(
      'odebractelefon.pl tells who is rated badly. It sees the number and '
      'your IP address.',
    ),
    value: _lookup ?? false,
    onChanged: (on) => _setLookup(on: on),
  );

  Widget _filter(String label, {required bool spam}) => ChoiceChip(
    label: Text(label),
    selected: _onlySpam == spam,
    onSelected: (_) => setState(() => _onlySpam = spam),
  );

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
    if (calls.isEmpty && _query.isEmpty) {
      return const Empty(
        icon: Icons.history,
        title: 'No calls yet',
        message: 'Open the dial pad to make one.',
      );
    }
    final now = DateTime.now();
    final all = groupCalls(calls)
        .where((g) => !_onlySpam || _spam?.reasonFor(g.number) != null)
        .toList();
    if (all.isEmpty && _onlySpam) {
      return ListView(
        children: [
          _switch(),
          const Empty(
            icon: Icons.verified_user,
            title: 'No spam',
            message:
                'Numbers you report or block come here, their neighbours, '
                'callers your network warns of, and strangers who call on '
                'several days without a talk.',
          ),
        ],
      );
    }
    final (people, groups) = _search(all);
    final top = [
      if (_query.isEmpty && _onlySpam)
        _switch()
      else if (_query.isEmpty && _lookup == null)
        _question(),
      if (_isNumber)
        ListTile(
          leading: const Icon(Icons.call),
          title: Text('Call ${_query.trim()}'),
          onTap: () => dial(context, _services.android, _query.trim()),
        ),
      ...people.map(_person),
    ];
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: top.length + groups.length,
      itemBuilder: (context, row) {
        if (row < top.length) return top[row];
        final i = row - top.length;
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
      // In the bar, so a keyboard in landscape leaves room for the results.
      title: TextField(
        decoration: const InputDecoration(
          prefixIcon: Icon(Icons.search),
          hintText: 'Search name or number',
        ),
        onChanged: (text) => setState(() => _query = text),
      ),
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
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Wrap(
                spacing: AppSpacing.sm,
                children: [
                  _filter('All', spam: false),
                  _filter('Spam', spam: true),
                ],
              ),
            ),
            // Each filter starts at its top, however far the other scrolled.
            Expanded(
              child: KeyedSubtree(key: ValueKey(_onlySpam), child: _list()),
            ),
          ],
        ),
      ),
    ),
  );
}
