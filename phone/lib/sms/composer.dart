import 'dart:async';
import 'dart:math';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/sms/access_notes.dart';
import 'package:suite_phone/sms/attach.dart';
import 'package:suite_phone/sms/conversation_people.dart';
import 'package:suite_phone/sms/drafts.dart';
import 'package:suite_phone/sms/file_tile.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/message_cost.dart';
import 'package:suite_phone/sms/open.dart';
import 'package:suite_phone/sms/sim_button.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/sms_android.dart';

/// Writes and sends messages to one conversation, or says why it cannot.
///
/// It takes up to half of the height it is offered, and more only when that
/// is too little to write in.
class Composer extends StatelessWidget {
  const new({
    required this.sms,
    required this.threadId,
    required this.numbers,
    this.onSent,
    super.key,
  });

  final Sms sms;
  final int threadId;
  final List<String> numbers;

  /// Called once the message is stored in the conversation.
  final VoidCallback? onSent;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: LayoutBuilder(
      builder: (context, room) {
        final height = min(
          room.maxHeight,
          max<double>(160, room.maxHeight / 2),
        );
        // Large text needs more height for the same.
        final lines = 15 * MediaQuery.textScalerOf(context).scale(16);
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: height),
          child: ListenableBuilder(
            listenable: sms.access,
            builder: (context, _) => _content(context, isLow: height < lines),
          ),
        );
      },
    ),
  );

  Widget _content(BuildContext context, {required bool isLow}) {
    final people = ConversationPeople(
      sms: sms,
      threadId: threadId,
      numbers: numbers,
      named: true,
    );
    if (!canAnswer(numbers)) {
      return SingleChildScrollView(
        child: Column(
          children: [
            people,
            const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                children: [Icon(Icons.block), Text('Unanswerable')],
              ),
            ),
          ],
        ),
      );
    }
    if (sms.access.canWrite) return _Writer(this, isLow: isLow);
    final text = sms.drafts.of(threadId).field.text;
    return SingleChildScrollView(
      child: Column(
        children: [
          people,
          RoleNote(
            sms: sms,
            onOther: () => attempt(
              context,
              'Open',
              () => openInOtherApp(sms, numbers, text),
            ),
          ),
        ],
      ),
    );
  }
}

class _Writer extends StatefulWidget {
  const new(this.of, {required this.isLow});

  final Composer of;

  /// Little height is left, so only the most needed is shown.
  final bool isLow;

  @override
  State<_Writer> createState() => _WriterState();
}

class _WriterState extends State<_Writer> {
  late final Sms _sms = widget.of.sms;
  late final int _threadId = widget.of.threadId;
  late final Draft _draft = _sms.drafts.of(_threadId);
  late final Future<void> _simsKnown = _loadSims();
  List<SmsSim> _sims = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_simsKnown);
  }

  @override
  void dispose() {
    // Later, because the list of conversations shows the draft and may not
    // be built again while this page is being taken down.
    scheduleMicrotask(() => _sms.drafts.save(_threadId));
    super.dispose();
  }

  Future<void> _loadSims() async {
    _sims = await _sms.android.sims();
    if (mounted) setState(() {});
  }

  bool get _linked => _sms.access.linked;

  /// The SIM to send from, null when there is nothing to choose.
  SmsSim? get _sim {
    if (_sims.length < 2) return null;
    final chosen = _sms.prefs.sim(_threadId);
    return _sims.where((sim) => sim.id == chosen).firstOrNull ??
        _sims.where((sim) => sim.isDefault).firstOrNull ??
        _sims.first;
  }

  Future<void> _send() => _sendBy(() async {
    await _simsKnown;
    await _sms.outgoing.send(
      threadId: _threadId,
      numbers: widget.of.numbers,
      text: _draft.field.text,
      files: _draft.files,
      simId: _sim?.id,
    );
  });

  /// Without Google Messages, which did not take it.
  Future<void> _sendPlain() => _sendBy(
    () => _sms.outgoing.sendPlain(widget.of.numbers, _draft.field.text),
  );

  Future<void> _sendBy(Future<void> Function() action) async {
    if (!await _draft.send(action)) return;
    if (mounted) widget.of.onSent?.call();
    await _sms.drafts.save(_threadId);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_draft, _sms.prefs]),
    builder: (context, _) {
      final problem = _draft.problem;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (problem != null) _problem(problem),
          if (problem == null || !widget.isLow) _strip(widget.isLow ? 48 : 72),
          Flexible(child: _row()),
        ],
      );
    },
  );

  Widget _problem(String problem) {
    final color = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                problem,
                maxLines: widget.isLow ? 2 : 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color),
              ),
            ),
          ),
          // To several people it would be one SMS each, not a group.
          if (_linked && _draft.canGoPlain && widget.of.numbers.length == 1)
            TextButton.icon(
              onPressed: _sendPlain,
              icon: const Icon(Icons.send),
              label: const Text('SMS'),
            ),
          IconButton(
            tooltip: 'Hide',
            onPressed: _draft.forgetProblem,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  /// What goes along with the text, and what it costs. Google Messages chooses
  /// the SIM itself, and does not tell before what a message will be.
  Widget _strip(double height) {
    final sim = _sim;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final file in _draft.files)
                    FileTile(
                      key: ValueKey(file.uri),
                      android: _sms.android,
                      file: file,
                      height: height,
                      onRemove: _draft.sending
                          ? null
                          : () => _draft.removeFile(file),
                    ),
                ],
              ),
            ),
          ),
          if (sim != null && !_linked)
            SimButton(
              sims: _sims,
              chosen: sim,
              onChosen: (id) => _sms.prefs.setSim(_threadId, id),
            ),
          if (!_draft.isEmpty && !_linked)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: MessageCost(
                text: _draft.field.text,
                isMms: _sms.outgoing.isMms(widget.of.numbers, _draft.files),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row() => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      ConversationPeople(
        sms: _sms,
        threadId: _threadId,
        numbers: widget.of.numbers,
      ),
      AttachButton(sms: _sms, draft: _draft),
      Expanded(
        child: TextField(
          controller: _draft.field,
          // Nothing to read yet, so the user came to write.
          autofocus: (_sms.inbox.byId(_threadId)?.count ?? 0) == 0,
          minLines: 1,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          // A read-only field would close the keyboard at every message.
          inputFormatters: [
            if (_draft.sending)
              TextInputFormatter.withFunction((old, _) => old),
          ],
          // Who it goes to stays in sight, with nothing above the messages.
          decoration: InputDecoration(
            labelText: _sms.people.titleOf(widget.of.numbers),
            floatingLabelBehavior: FloatingLabelBehavior.always,
            hintText: _linked ? 'Message' : 'SMS',
          ),
        ),
      ),
      IconButton(
        tooltip: 'Send',
        onPressed: _draft.isEmpty || _draft.sending ? null : _send,
        icon: _draft.sending
            ? const AppProgress.small()
            : const Icon(Icons.send),
      ),
    ],
  );
}
