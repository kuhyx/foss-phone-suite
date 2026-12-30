import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/app/when.dart';
import 'package:suite_phone/calls/call_log_page.dart';
import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/calls/dialer.dart';
import 'package:suite_phone/calls/spam.dart';
import 'package:suite_phone/contacts/block.dart';
import 'package:suite_phone/contacts/contact_page.dart';
import 'package:suite_phone/contacts/edit_page.dart';

/// The calls behind one row of the log.
class HistoryPage extends StatefulWidget {
  const new({
    required this.services,
    required this.group,
    this.spam,
    super.key,
  });

  final Services services;
  final CallGroup group;
  final SpamReason? spam;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late final List<LoggedCall> _calls = [...widget.group.calls];

  late SpamReason? _spam = widget.spam;

  Services get _services => widget.services;

  Future<void> _mark({required bool spam}) async {
    if (await attempt(
          context,
          'Remember',
          () => _services.spam.mark(widget.group.number, spam: spam),
        ) &&
        mounted) {
      setState(() => _spam = spam ? SpamReason.marked : null);
    }
  }

  Future<void> _delete(List<LoggedCall> calls) async {
    final number = widget.group.number;
    final who =
        _services.directory.byNumber(number)?.name ??
        (number.isEmpty ? 'Hidden' : number);
    final sure = await confirmDestructive(
      context,
      title: 'Delete?',
      message: '$who × ${calls.length}',
    );
    if (!sure || !mounted) return;
    if (!await attempt(context, 'Delete', () => _services.log.delete(calls)) ||
        !mounted) {
      return;
    }
    setState(() => _calls.removeWhere(calls.contains));
    if (_calls.isEmpty) Navigator.pop(context);
  }

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  Widget _action(IconData icon, String label, VoidCallback onPressed) =>
      TextButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // "Add contact" leads back here with a name to show.
    listenable: _services.directory,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final latest = widget.group.latest;
    final number = latest.number;
    final contact = _services.directory.byNumber(number);
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          IconButton(
            tooltip: 'Delete',
            // The count tells it apart from the delete of one row.
            icon: Badge.count(
              count: _calls.length,
              child: const Icon(Icons.delete_sweep),
            ),
            onPressed: () => _delete([..._calls]),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.md,
        ),
        children: [
          ListTile(
            title: Text(
              callerName(_services, latest),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            subtitle: number.isEmpty ? null : SelectableText(number),
          ),
          if (number.isNotEmpty)
            OverflowBar(
              alignment: MainAxisAlignment.spaceEvenly,
              children: [
                _action(
                  Icons.call,
                  'Call',
                  () => dial(context, _services.android, number),
                ),
                _action(
                  Icons.message,
                  'Message',
                  () => _services.message(context, number),
                ),
                if (contact == null)
                  _action(
                    Icons.person_add,
                    'Add',
                    () => _open(EditPage(services: _services, number: number)),
                  )
                else
                  _action(
                    Icons.person,
                    'Contact',
                    () =>
                        _open(ContactPage(services: _services, id: contact.id)),
                  ),
                _action(
                  Icons.block,
                  'Block',
                  () => blockNumber(context, _services, number),
                ),
              ],
            ),
          // Not a fifth button: the four just fill a phone's width.
          if (_spam case final spam?)
            ListTile(
              leading: const Icon(Icons.report),
              iconColor: Theme.of(context).colorScheme.error,
              title: Text(spam.label),
              subtitle: Text(spam.words),
              trailing: TextButton(
                onPressed: () => _mark(spam: false),
                child: const Text('Trust'),
              ),
            )
          else if (number.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.report_outlined),
              title: const Text('Spam'),
              onTap: () => _mark(spam: true),
            ),
          const Divider(),
          for (final call in _calls)
            ListTile(
              leading: Icon(callKindIcons[call.kind]),
              title: Text(
                [
                  callKindNames[call.kind]!,
                  if (call.length > Duration.zero) clock(call.length),
                ].join(', '),
              ),
              subtitle: Text(
                '${dayName(call.at, now)} ${timeOf(context, call.at)}',
              ),
              trailing: IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.close),
                onPressed: () => _delete([call]),
              ),
            ),
        ],
      ),
    );
  }
}
