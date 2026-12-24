import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/contacts/fold.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/open.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/thread_row.dart';

/// Conversations by name and messages by text, as a sliver.
class SearchResults extends StatefulWidget {
  const new({required this.sms, required this.query, super.key});

  final Sms sms;
  final String query;

  @override
  State<SearchResults> createState() => _SearchResultsState();
}

class _SearchResultsState extends State<SearchResults> {
  Timer? _wait;

  /// Null while they are being looked for.
  List<Message>? _hits;
  String? _error;

  Sms get _sms => widget.sms;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void didUpdateWidget(SearchResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) _search();
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  /// Waits for a pause in typing.
  void _search() {
    _wait?.cancel();
    _hits = null;
    _error = null;
    _wait = Timer(const Duration(milliseconds: 300), () async {
      final query = widget.query;
      var hits = const <Message>[];
      String? error;
      try {
        hits = await _sms.store.search(query);
      } on PlatformException catch (e) {
        error = e.message ?? e.code;
      }
      if (!mounted || query != widget.query) return;
      setState(() {
        _hits = hits;
        _error = error;
      });
    });
  }

  List<String> _numbers(Message hit) =>
      _sms.inbox.byId(hit.threadId)?.numbers ?? [hit.number];

  Widget _hit(Message hit) => ListTile(
    leading: PeopleAvatar(sms: _sms, numbers: _numbers(hit)),
    title: Row(
      spacing: AppSpacing.xs,
      children: [
        Expanded(
          child: Text(
            _sms.people.titleOf(_numbers(hit)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          shortTime(context, hit.date),
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ],
    ),
    subtitle: Text(
      excerpt(hit.text, widget.query),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    onTap: () => openThread(
      context,
      _sms,
      hit.threadId,
      _numbers(hit),
      around: hit.date,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final hits = _hits;
    var threads = _sms.inbox.threads
        .where(
          (thread) => matchesQuery(
            _sms.people.titleOf(thread.numbers),
            thread.numbers,
            widget.query,
          ),
        )
        .toList();
    if (threads.isEmpty && hits != null && hits.isEmpty && _error == null) {
      threads = closestTo(
        widget.query,
        _sms.inbox.threads,
        name: (thread) => _sms.people.titleOf(thread.numbers),
        numbers: (thread) => thread.numbers,
      );
    }
    final rows = <Widget Function()>[
      for (final thread in threads)
        () => ThreadRow(
          sms: _sms,
          thread: thread,
          onTap: () => openThread(context, _sms, thread.id, thread.numbers),
        ),
      if (hits == null)
        () => const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: LinearProgressIndicator(),
        )
      else if (_error case final error?)
        () => ReadFailure(
          title: 'Messages could not be searched',
          reason: error,
          onRetry: () => setState(_search),
        )
      else if (hits.isEmpty && threads.isEmpty)
        () => const EmptyState(
          icon: Icons.search_off,
          title: 'No messages yet',
          message: 'There is nothing to search.',
        )
      else if (hits.isNotEmpty) ...[
        () => const SectionHeader(
          'Messages',
          padding: SectionHeader.defaultPadding,
        ),
        for (final hit in hits) () => _hit(hit),
      ],
    ];
    return SliverList.builder(
      itemCount: rows.length,
      itemBuilder: (_, i) => rows[i](),
    );
  }
}

/// The part of a long message where [query] is.
String excerpt(String text, String query) {
  final line = text.replaceAll('\n', ' ');
  final at = line.toLowerCase().indexOf(query.toLowerCase());
  if (at < 40) return line;
  final start = line.indexOf(' ', at - 30);
  return '…${line.substring(start < 0 || start > at ? at : start).trimLeft()}';
}
