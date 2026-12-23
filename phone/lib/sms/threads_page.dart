import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/contacts/blocked_page.dart';
import 'package:suite_phone/sms/access_notes.dart';
import 'package:suite_phone/sms/new_message_page.dart';
import 'package:suite_phone/sms/open.dart';
import 'package:suite_phone/sms/search_list.dart';
import 'package:suite_phone/sms/search_results.dart';
import 'package:suite_phone/sms/settings_page.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/sms_access.dart';
import 'package:suite_phone/sms/sms_android.dart';
import 'package:suite_phone/sms/thread_row.dart';

/// The Messages tab.
class ThreadsPage extends StatefulWidget {
  const new({required this.sms, required this.show, super.key});

  final Sms sms;

  /// Brings this tab to the front.
  final VoidCallback show;

  @override
  State<ThreadsPage> createState() => _ThreadsPageState();
}

class _ThreadsPageState extends State<ThreadsPage> {
  late final StreamSubscription<SmsLaunch> _launches;
  late final StreamSubscription<void> _changes;
  late final AppLifecycleListener _lifecycle;
  final _query = TextEditingController();
  final _scroll = ScrollController();
  final _selected = <int>{};

  Sms get _sms => widget.sms;

  @override
  void initState() {
    super.initState();
    _launches = _sms.android.launches.listen(_handle);
    _changes = _sms.android.changes.listen((_) => _sms.refresh());
    _lifecycle = AppLifecycleListener(
      onShow: () {
        _sms.setVisible(visible: true);
        unawaited(_sms.refresh());
      },
      onHide: () => _sms.setVisible(visible: false),
    );
    _sms.inbox.addListener(_dropGone);
    unawaited(_start());
  }

  @override
  void dispose() {
    unawaited(_launches.cancel());
    unawaited(_changes.cancel());
    _sms.inbox.removeListener(_dropGone);
    _lifecycle.dispose();
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    await _sms.prepare();
    unawaited(_sms.refresh());
    final launch = await _sms.android.initialLaunch();
    if (launch != null) _handle(launch);
  }

  void _handle(SmsLaunch launch) {
    if (!mounted) return;
    widget.show();
    unawaited(openLaunch(context, _sms, launch));
  }

  void _push(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  void _toggle(int id) => setState(
    () => _selected.contains(id) ? _selected.remove(id) : _selected.add(id),
  );

  void _stopSelecting() => setState(_selected.clear);

  /// A conversation may be deleted elsewhere while it is chosen.
  void _dropGone() {
    if (_selected.isEmpty) return;
    final shown = {for (final thread in _sms.inbox.threads) thread.id};
    setState(() => _selected.retainAll(shown));
  }

  /// The results do not show what is chosen, and nothing hidden may be deleted.
  void _showOther() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _stopSelecting();
  }

  void _clearQuery() {
    _query.clear();
    _showOther();
  }

  void _back() => _selected.isEmpty ? _clearQuery() : _stopSelecting();

  /// Runs [action] for each chosen conversation and lets go of them.
  Future<void> _forChosen(
    String what,
    Future<void> Function(int threadId) action,
  ) => _finish(what, (ids) => Future.forEach(ids, action));

  Future<void> _finish(
    String what,
    Future<void> Function(List<int> ids) action,
  ) async {
    final ids = [..._selected];
    _stopSelecting();
    await attempt(context, what, () => action(ids));
    await _sms.refresh();
  }

  Future<void> _markRead(int id) async {
    await _sms.store.markRead(id);
    await _sms.android.clearNotification(id);
  }

  Future<void> _markUnread(int id) async {
    if (await _sms.store.markUnread(id) || !mounted) return;
    showToast(context, 'There is no received message to mark as unread.');
  }

  Future<void> _markAllRead() async {
    await attempt(context, 'mark the messages as read', () async {
      for (final thread in _sms.inbox.threads.where((t) => t.unread)) {
        await _markRead(thread.id);
      }
    });
    await _sms.refresh();
  }

  Future<void> _delete() async {
    final sure = await confirmDestructive(
      context,
      title: _selected.length == 1
          ? 'Delete this conversation?'
          : 'Delete ${_selected.length} conversations?',
      message: 'All their messages are removed from this phone for good.',
    );
    if (!sure || !mounted) return;
    await _finish('delete the messages', (ids) async {
      await _sms.store.deleteThreads(ids);
      for (final id in ids) {
        await _sms.android.clearNotification(id);
        await _sms.drafts.forget(id);
      }
    });
  }

  AppBar _selectionBar() {
    final prefs = _sms.prefs;
    final pinned = _selected.every(prefs.isPinned);
    final muted = _selected.every(prefs.isMuted);
    final unread = _selected.any((id) => _sms.inbox.byId(id)?.unread ?? false);
    return AppBar(
      leading: IconButton(
        tooltip: 'Stop selecting',
        onPressed: _stopSelecting,
        icon: const Icon(Icons.close),
      ),
      title: Text('${_selected.length}'),
      actions: [
        IconButton(
          tooltip: pinned ? 'Unpin' : 'Pin',
          onPressed: () =>
              _forChosen('pin it', (id) => prefs.pin(id, on: !pinned)),
          icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined),
        ),
        IconButton(
          tooltip: 'Delete',
          onPressed: _delete,
          icon: const Icon(Icons.delete_outline),
        ),
        PopupMenuButton<VoidCallback>(
          tooltip: 'More',
          onSelected: (action) => action(),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: () => _forChosen(
                'mark the messages',
                unread ? _markRead : _markUnread,
              ),
              child: Text(unread ? 'Mark as read' : 'Mark as unread'),
            ),
            PopupMenuItem(
              value: () =>
                  _forChosen('mute it', (id) => prefs.mute(id, on: !muted)),
              child: Text(muted ? 'Unmute' : 'Mute'),
            ),
            PopupMenuItem(
              value: () => setState(
                () => _selected.addAll(_sms.inbox.threads.map((t) => t.id)),
              ),
              child: const Text('Select all'),
            ),
          ],
        ),
      ],
    );
  }

  AppBar _bar() => AppBar(
    title: const Text('Messages'),
    actions: [
      PopupMenuButton<VoidCallback>(
        tooltip: 'More',
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          if (_sms.access.isDefault)
            PopupMenuItem(
              value: _markAllRead,
              child: const Text('Mark all as read'),
            ),
          PopupMenuItem(
            value: () => _push(SmsSettingsPage(sms: _sms)),
            child: const Text('Settings'),
          ),
          PopupMenuItem(
            value: () => _push(BlockedPage(services: _sms.services)),
            child: const Text('Blocked numbers'),
          ),
        ],
      ),
    ],
  );

  Widget _rows() {
    final inbox = _sms.inbox;
    if (inbox.error case final error?) {
      return SliverToBoxAdapter(
        child: ReadFailure(
          title: 'Messages could not be read',
          reason: error,
          onRetry: _sms.refresh,
        ),
      );
    }
    if (!inbox.loaded) {
      return const SliverToBoxAdapter(
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final threads = inbox.threads;
    final top = [
      if (!_sms.access.isDefault) RoleNote(sms: _sms),
      if (threads.isEmpty)
        EmptyState(
          icon: Icons.message_outlined,
          title: 'No messages yet',
          message: _sms.access.isDefault
              ? 'Write one with the button below.'
              : 'The ones you get will be here.',
        ),
    ];
    return SliverList.builder(
      itemCount: top.length + threads.length,
      itemBuilder: (_, i) {
        if (i < top.length) return top[i];
        final thread = threads[i - top.length];
        return ThreadRow(
          sms: _sms,
          thread: thread,
          selected: _selected.contains(thread.id),
          onTap: () => _selected.isEmpty
              ? openThread(context, _sms, thread.id, thread.numbers)
              : _toggle(thread.id),
          // Only the default app may delete and mark messages.
          onLongPress: _sms.access.isDefault ? () => _toggle(thread.id) : null,
        );
      },
    );
  }

  Widget _searchField() => SafeArea(
    top: false,
    bottom: false,
    minimum: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      0,
      AppSpacing.md,
      AppSpacing.sm,
    ),
    child: TextField(
      controller: _query,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        hintText: 'Search messages',
        suffixIcon: _query.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear',
                onPressed: _clearQuery,
                icon: const Icon(Icons.close),
              ),
      ),
      onChanged: (_) => _showOther(),
    ),
  );

  Widget _page() {
    final access = _sms.access;
    final query = _query.text.trim();
    return Scaffold(
      // See [listPadding].
      resizeToAvoidBottomInset: false,
      appBar: _selected.isEmpty ? _bar() : _selectionBar(),
      floatingActionButton: access.canRead
          ? FloatingActionButton(
              heroTag: null,
              tooltip: 'New message',
              onPressed: () => _push(NewMessagePage(sms: _sms)),
              child: const Icon(Icons.edit),
            )
          : null,
      body: switch (access) {
        SmsAccess(known: false) => const SizedBox.shrink(),
        SmsAccess(canRead: false) => AskAccess(sms: _sms),
        _ => SearchList(
          controller: _scroll,
          field: _searchField(),
          rows: query.isEmpty
              ? _rows()
              : SearchResults(sms: _sms, query: query),
        ),
      },
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Behind another tab nobody can see what back would do here.
    canPop:
        !Visibility.of(context) || (_selected.isEmpty && _query.text.isEmpty),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: ListenableBuilder(
      listenable: Listenable.merge([
        _sms.access,
        _sms.inbox,
        _sms.prefs,
        _sms.services.directory,
      ]),
      builder: (_, _) => _page(),
    ),
  );
}
