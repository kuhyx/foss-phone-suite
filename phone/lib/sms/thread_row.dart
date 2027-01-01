import 'dart:math';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/when.dart';
import 'package:suite_phone/contacts/avatar.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/sms.dart';

/// The picture of a person or a group.
class PeopleAvatar extends StatelessWidget {
  const new({required this.sms, required this.numbers, super.key});

  final Sms sms;
  final List<String> numbers;

  @override
  Widget build(BuildContext context) {
    if (numbers.length > 1) {
      return const CircleAvatar(child: Icon(Icons.group));
    }
    final number = numbers.firstOrNull ?? '';
    final contact = sms.people.contactOf(number);
    return Avatar(
      android: sms.services.android,
      // A digit says nothing; the letter of a sender such as "InPost" does.
      name: contact?.name ?? (canAnswer(numbers) ? '' : number),
      photoUri: contact?.photoUri,
    );
  }
}

/// A conversation in a list.
class ThreadRow extends StatelessWidget {
  const new({
    required this.sms,
    required this.thread,
    required this.onTap,
    this.onLongPress,
    this.selected = false,
    super.key,
  });

  final Sms sms;
  final Thread thread;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bold = thread.unread ? FontWeight.bold : null;
    final draft = sms.prefs.draft(thread.id);
    // A selected row is filled with the accent, so its marks take the colour
    // of its text.
    final marked = selected ? colors.onPrimary : null;
    return ListTile(
      selected: selected,
      leading: selected
          ? const CircleAvatar(
              child: Icon(Icons.check, semanticLabel: 'Selected'),
            )
          : PeopleAvatar(sms: sms, numbers: thread.numbers),
      title: Row(
        spacing: AppSpacing.xs,
        children: [
          Expanded(
            child: Text(
              sms.people.titleOf(thread.numbers),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: bold),
            ),
          ),
          for (final (icon, label, shown) in [
            (Icons.push_pin, 'Pinned', sms.prefs.isPinned(thread.id)),
            (Icons.notifications_off, 'Muted', sms.prefs.isMuted(thread.id)),
          ])
            if (shown) Icon(icon, size: 16, semanticLabel: label),
          Text(
            shortTime(context, thread.date),
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: marked, fontWeight: bold),
          ),
        ],
      ),
      subtitle: Row(
        spacing: AppSpacing.xs,
        children: [
          if (thread.failed)
            Icon(
              Icons.error,
              size: 16,
              color: marked ?? colors.error,
              semanticLabel: 'Not sent',
            ),
          Expanded(
            child: Text(
              draft.isEmpty
                  ? thread.snippet.replaceAll('\n', ' ')
                  : 'Draft: ${draft.replaceAll('\n', ' ')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: bold,
                fontStyle: draft.isEmpty ? null : FontStyle.italic,
              ),
            ),
          ),
          if (thread.unread)
            Icon(
              Icons.circle,
              size: 12,
              color: marked ?? colors.primary,
              semanticLabel: 'Unread',
            ),
        ],
      ),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

/// Lets the last row of a list scroll clear of the corner buttons or of the
/// keyboard, which covers them. The page itself keeps its size: held
/// sideways, a phone has no room left above the keyboard for a search field and
/// a list.
EdgeInsets listPadding(BuildContext context) => EdgeInsets.only(
  bottom: max(
    AppPage.room.bottom + kMinInteractiveDimension + AppSpacing.sm,
    MediaQuery.viewInsetsOf(context).bottom,
  ),
);

/// Says in a list why it is empty, with a way to try again.
class ReadFailure extends StatelessWidget {
  const new({
    required this.title,
    required this.reason,
    required this.onRetry,
    super.key,
  });

  final String title;
  final String reason;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      EmptyState(icon: Icons.error_outline, title: title, message: reason),
      FilledButton(onPressed: onRetry, child: const Text('Retry')),
    ],
  );
}

/// The time today, the day before that.
String shortTime(BuildContext context, DateTime date) {
  final day = shortDayName(date, DateTime.now());
  return day == 'Today' ? timeOf(context, date) : day;
}
