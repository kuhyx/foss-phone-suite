import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/sms/drafts.dart';
import 'package:suite_phone/sms/outgoing.dart';
import 'package:suite_phone/sms/sms.dart';

/// Looks up what the files behind [uris] are. The user is told about those
/// that cannot be read, and the others go along.
Future<List<OutgoingFile>> describeFiles(
  BuildContext context,
  Sms sms,
  Iterable<String> uris,
) => _describe(sms, uris, (what, action) => attempt(context, what, action));

Future<List<OutgoingFile>> _describe(
  Sms sms,
  Iterable<String> uris,
  Future<bool> Function(String what, Future<void> Function() action) attempt,
) async {
  final files = <OutgoingFile>[];
  for (final uri in uris) {
    await attempt(
      'attach a file',
      () async => files.add((uri: uri, info: await sms.android.fileInfo(uri))),
    );
  }
  return files;
}

/// Adds pictures and other files to a draft.
class AttachButton extends StatelessWidget {
  const new({required this.sms, required this.draft, super.key});

  final Sms sms;
  final Draft draft;

  Future<void> _attach(Future<List<String>> Function() pick) async {
    var uris = const <String>[];
    draft.forgetProblem();
    await draft.attempt('open your files', () async => uris = await pick());
    final known = {for (final file in draft.files) file.uri};
    draft.addFiles(
      await _describe(sms, uris.toSet().difference(known), draft.attempt),
    );
  }

  @override
  Widget build(BuildContext context) =>
      PopupMenuButton<Future<List<String>> Function()>(
        tooltip: 'Attach',
        icon: const Icon(Icons.add),
        enabled: !draft.sending,
        // The keyboard stays open.
        requestFocus: false,
        onSelected: _attach,
        itemBuilder: (_) => [
          for (final (icon, name, pick) in [
            (Icons.image_outlined, 'Pictures', sms.android.pickPictures),
            (Icons.attach_file, 'Files', sms.android.pickFiles),
          ])
            PopupMenuItem(
              value: pick,
              child: ListTile(leading: Icon(icon), title: Text(name)),
            ),
        ],
      );
}
