import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/contacts_note.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/open.dart';
import 'package:suite_phone/sms/outgoing.dart';
import 'package:suite_phone/sms/recipient_field.dart';
import 'package:suite_phone/sms/recipient_row.dart';
import 'package:suite_phone/sms/recipients.dart';
import 'package:suite_phone/sms/search_list.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/thread_row.dart';

/// Chooses whom to write to. [text] and [files] go along.
class NewMessagePage extends StatefulWidget {
  const new({
    required this.sms,
    this.text = '',
    this.files = const [],
    super.key,
  });

  final Sms sms;
  final String text;
  final List<OutgoingFile> files;

  @override
  State<NewMessagePage> createState() => _NewMessagePageState();
}

class _NewMessagePageState extends State<NewMessagePage> {
  final _query = TextEditingController();
  final _scroll = ScrollController();

  /// Who is chosen for a new group; null while one tap opens a conversation.
  List<Recipient>? _group;
  var _opening = false;

  Sms get _sms => widget.sms;

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<Recipient> _find() =>
      findRecipients(_sms.services.directory.contacts, _query.text.trim());

  void _showOther() {
    _scroll.jumpTo(0);
    setState(() {});
  }

  Future<void> _open(Future<void> Function() action) async {
    if (_opening) return;
    _opening = true;
    await action();
    _opening = false;
  }

  Future<void> _write(List<Recipient> to) => _open(
    () => writeTo(
      context,
      _sms,
      [for (final recipient in to) recipient.number],
      text: widget.text,
      files: widget.files,
      replace: true,
    ),
  );

  Recipient? _chosen(Recipient recipient) =>
      _group?.where((r) => r.isNumber(recipient.number)).firstOrNull;

  void _pick(Recipient recipient) {
    final group = _group;
    if (group == null) {
      unawaited(_write([recipient]));
      return;
    }
    final chosen = _chosen(recipient);
    chosen == null ? group.add(recipient) : group.remove(chosen);
    _readyForNext();
  }

  /// The search is done; the next name can be typed.
  void _readyForNext() {
    if (_query.text.isEmpty) return setState(() {});
    _query.clear();
    _showOther();
  }

  bool _enter() {
    if (_query.text.trim().isEmpty) return false;
    final found = _find();
    final typed = typedNumber(_query.text);
    final recipient = typed == null
        ? found.singleOrNull
        : found.where((r) => r.isNumber(typed)).firstOrNull ?? Recipient(typed);
    if (recipient == null) return false;
    // Enter only adds; it would be odd if it took somebody out of the group.
    _chosen(recipient) == null ? _pick(recipient) : _readyForNext();
    return true;
  }

  Widget _row(Recipient recipient, {String? title}) => RecipientRow(
    android: _sms.services.android,
    recipient: recipient,
    title: title,
    selected: _chosen(recipient) != null,
    onTap: () => _pick(recipient),
  );

  /// The latest conversations, so that a group need not be put together again.
  List<Widget> _recent() => [
    for (final thread
        in _sms.inbox.threads.where((t) => canAnswer(t.numbers)).take(5))
      ThreadRow(
        sms: _sms,
        thread: thread,
        onTap: () => _open(
          () => openThread(
            context,
            _sms,
            thread.id,
            thread.numbers,
            text: widget.text,
            files: widget.files,
            replace: true,
          ),
        ),
      ),
  ];

  Widget _rows() {
    final query = _query.text.trim();
    final found = _find();
    final typed = typedNumber(query);
    final start = query.isEmpty && _group == null;
    final recent = start ? _recent() : const <Widget>[];
    final top = [
      if (widget.text.trim().isNotEmpty || widget.files.isNotEmpty)
        ToSend(text: widget.text, files: widget.files),
      ContactsNote(services: _sms.services),
      if (typed != null && !found.any((r) => r.isNumber(typed)))
        _row(
          Recipient(typed),
          title: '${_group == null ? 'Write to' : 'Add'} $typed',
        ),
      if (start)
        ListTile(
          leading: const CircleAvatar(child: Icon(Icons.group_add)),
          title: const Text('New group'),
          onTap: () => setState(() => _group = []),
        ),
      if (recent.isNotEmpty) ...[
        const SectionHeader('Recent', padding: SectionHeader.defaultPadding),
        ...recent,
        if (found.isNotEmpty)
          const SectionHeader(
            'Contacts',
            padding: SectionHeader.defaultPadding,
          ),
      ],
      if (_sms.services.directory.loaded && found.isEmpty && typed == null)
        if (query.isEmpty)
          const EmptyState(
            icon: Icons.people_outline,
            title: 'No contacts with a number',
            message: 'Type a number above to write to it.',
          )
        else
          const EmptyState(
            icon: Icons.search_off,
            title: 'Nobody found',
            message: 'Try another name, or type the whole number.',
          ),
    ];
    return SliverList.builder(
      itemCount: top.length + found.length,
      itemBuilder: (_, i) =>
          i < top.length ? top[i] : _row(found[i - top.length]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final group = _group;
    return PopScope(
      canPop: group == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _group = null);
      },
      child: Scaffold(
        // See [listPadding].
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          title: Text(group == null ? 'New message' : 'New group'),
          actions: [
            if (group != null)
              TextButton(
                onPressed: group.isEmpty ? null : () => _write(group),
                child: const Text('Next'),
              ),
          ],
        ),
        body: SearchList(
          controller: _scroll,
          field: RecipientField(
            query: _query,
            group: group ?? const [],
            onChanged: _showOther,
            onEnter: _enter,
            onRemove: _pick,
          ),
          rows: ListenableBuilder(
            listenable: Listenable.merge([_sms.services.directory, _sms.inbox]),
            builder: (_, _) => _rows(),
          ),
        ),
      ),
    );
  }
}
