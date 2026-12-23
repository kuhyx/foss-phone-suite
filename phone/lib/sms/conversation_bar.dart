import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/calls/dialer.dart';
import 'package:suite_phone/contacts/block.dart';
import 'package:suite_phone/contacts/contact_page.dart';
import 'package:suite_phone/contacts/edit_page.dart';
import 'package:suite_phone/contacts/fold.dart';
import 'package:suite_phone/sms/actions_sheet.dart';
import 'package:suite_phone/sms/delete_thread.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/open.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/thread_row.dart';

/// Who a conversation is with, and what one can do about them.
class ConversationBar extends StatelessWidget implements PreferredSizeWidget {
  const new({
    required this.sms,
    required this.threadId,
    required this.numbers,
    super.key,
  });

  final Sms sms;
  final int threadId;
  final List<String> numbers;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  bool get _isGroup => numbers.length > 1;

  /// The one it is with; empty for a group or a hidden sender.
  String get _number => numbers.length == 1 ? numbers.single : '';

  void _push(BuildContext context, Widget page) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => page),
  ).ignore();

  void _call(BuildContext context, String number) =>
      dial(context, sms.services.android, number).ignore();

  Future<void> _openPeople(BuildContext context) => _isGroup
      ? showActions(context, title: '${numbers.length} people', [
          for (final number in numbers)
            (
              icon: Icons.person,
              label: sms.people.nameOf(number),
              run: () => _openPerson(context, number),
            ),
        ])
      : _openPerson(context, _number);

  Future<void> _openPerson(BuildContext context, String number) async {
    final services = sms.services;
    if (sms.people.contactOf(number) case final contact?) {
      return _push(context, ContactPage(services: services, id: contact.id));
    }
    await showActions(context, title: number, [
      if (canAnswer([number])) ...[
        if (_isGroup) ...[
          (icon: Icons.call, label: 'Call', run: () => _call(context, number)),
          (
            icon: Icons.message,
            label: 'Send message',
            run: () => writeTo(context, sms, [number]),
          ),
        ],
        (
          icon: Icons.person_add,
          label: 'Add to contacts',
          run: () =>
              _push(context, EditPage(services: services, number: number)),
        ),
      ],
      (
        icon: Icons.copy,
        label: 'Copy',
        run: () => Clipboard.setData(ClipboardData(text: number)),
      ),
    ]);
  }

  Future<void> _openMenu(BuildContext context) async {
    final blocked = await _blockedIds();
    // The user may have tapped twice, or gone back.
    if (!context.mounted || !ModalRoute.of(context)!.isCurrent) return;
    await showActions(context, [
      if (_number.isNotEmpty)
        if (blocked.isEmpty)
          (
            icon: Icons.block,
            label: 'Block',
            run: () => blockNumber(context, sms.services, _number),
          )
        else
          (
            icon: Icons.check_circle_outline,
            label: 'Unblock',
            run: () => _unblock(context, blocked),
          ),
      // Android lets only the default app delete.
      if (sms.access.isDefault)
        (
          icon: Icons.delete,
          label: 'Delete conversation',
          run: () => _delete(context),
        ),
    ]);
  }

  /// The entries of Android's block list that keep this sender out.
  Future<List<int>> _blockedIds() async {
    if (_number.isEmpty) return const [];
    try {
      final all = await sms.services.blocked.all();
      return [
        for (final MapEntry(key: id, value: entry) in all.entries)
          // The digits of "Play24" are not a number.
          if (entry == _number ||
              canAnswer([entry, _number]) && sameNumber(entry, _number))
            id,
      ];
    } on PlatformException {
      return const []; // Blocking then says what it needs.
    }
  }

  Future<void> _unblock(BuildContext context, List<int> ids) async {
    final done = await attempt(
      context,
      'unblock the number',
      () => Future.forEach(ids, sms.services.blocked.unblock),
    );
    if (done && context.mounted) showToast(context, '$_number is unblocked.');
  }

  Future<void> _delete(BuildContext context) async {
    final gone = await deleteThread(context, sms, threadId);
    if (!gone || !context.mounted) return;
    // Gone back already: do not close the page below as well.
    if (ModalRoute.of(context)!.isCurrent) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([sms.services.directory, sms.access]),
    builder: (_, _) => AppBar(
      titleSpacing: 0,
      title: PeopleTitle(
        sms: sms,
        numbers: numbers,
        onTap: _isGroup || _number.isNotEmpty
            ? () => _openPeople(context)
            : null,
      ),
      actions: [
        if (!_isGroup && canAnswer(numbers))
          IconButton(
            tooltip: 'Call',
            onPressed: () => _call(context, _number),
            icon: const Icon(Icons.call),
          ),
        if (_number.isNotEmpty || sms.access.isDefault)
          IconButton(
            tooltip: 'More',
            onPressed: () => _openMenu(context),
            icon: const Icon(Icons.more_vert),
          ),
      ],
    ),
  );
}

/// The picture and names of the people in a conversation.
class PeopleTitle extends StatelessWidget {
  const new({
    required this.sms,
    required this.numbers,
    required this.onTap,
    super.key,
  });

  final Sms sms;
  final List<String> numbers;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final names = sms.people.titleOf(numbers);
    return Tooltip(
      message: names, // There is often no room for all of it.
      excludeFromSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: SizedBox(
          height: kMinInteractiveDimension,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PeopleAvatar(sms: sms, numbers: numbers),
              const SizedBox(width: AppSpacing.sm),
              Flexible(child: Text(names, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      ),
    );
  }
}
