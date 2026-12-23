import 'dart:async';
import 'dart:typed_data';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/message.dart';

/// A picture or another file in a bubble.
class AttachmentView extends StatefulWidget {
  const new({
    required this.attachment,
    required this.read,
    required this.onOpen,
    required this.onSave,
    required this.onLongPress,
    super.key,
  });

  final Attachment attachment;

  /// Gets a picture by its `uri`, null when it is gone.
  final Future<Uint8List?> Function(String uri) read;

  /// Called with the picture for the viewer, or with null for a file or an
  /// unreadable picture, which only another app may be able to open.
  final ValueChanged<Uint8List?> onOpen;
  final VoidCallback onSave;
  final VoidCallback onLongPress;

  @override
  State<AttachmentView> createState() => _AttachmentViewState();
}

class _AttachmentViewState extends State<AttachmentView> {
  static const _side = 200.0;

  Uint8List? _bytes;
  late bool _isFile;

  Attachment get _attachment => widget.attachment;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(AttachmentView old) {
    super.didUpdateWidget(old);
    if (old.attachment.uri != _attachment.uri) _start();
  }

  void _start() {
    _bytes = null;
    _isFile = !_attachment.isPicture;
    if (!_isFile) unawaited(_load());
  }

  Future<void> _load() async {
    final uri = _attachment.uri;
    Uint8List? bytes;
    try {
      bytes = await widget.read(uri);
    } on Exception {
      bytes = null; // The file tile stands in.
    }
    if (!mounted || uri != _attachment.uri) return;
    setState(() {
      _bytes = bytes;
      _isFile = bytes == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (_isFile) return _file(context);
    if (bytes == null) return _box(context);
    // Twice the box, so that a wide picture is sharp when it fills the height.
    final pixels = (_side * 2 * MediaQuery.devicePixelRatioOf(context)).round();
    return Image(
      image: ResizeImage(
        MemoryImage(bytes),
        width: pixels,
        height: pixels,
        policy: ResizeImagePolicy.fit,
      ),
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      frameBuilder: (context, picture, frame, _) => _box(
        context,
        picture: picture,
        onTap: frame == null ? null : () => widget.onOpen(bytes),
      ),
      errorBuilder: (context, _, _) => _file(context),
    );
  }

  /// Always the same size, so that nothing moves when the picture arrives.
  Widget _box(BuildContext context, {Widget? picture, VoidCallback? onTap}) =>
      Semantics(
        container: true,
        image: true,
        button: onTap != null,
        label: 'Picture ${_attachment.name}',
        child: SizedBox.square(
          dimension: _side,
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ?picture,
                // Above the picture, which would hide the touch effect.
                Material(
                  type: MaterialType.transparency,
                  child: InkWell(onTap: onTap, onLongPress: widget.onLongPress),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _file(BuildContext context) {
    final (icon, kind) = _kindOf(_attachment);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: AppSpacing.sm),
          horizontalTitleGap: AppSpacing.sm,
          leading: Icon(icon),
          title: Text(
            _attachment.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(kind),
          trailing: IconButton(
            tooltip: 'Save ${_attachment.name}',
            onPressed: widget.onSave,
            icon: const Icon(Icons.download),
          ),
          onTap: () => widget.onOpen(null),
          onLongPress: widget.onLongPress,
        ),
      ),
    );
  }
}

(IconData, String) _kindOf(Attachment attachment) =>
    switch (attachment.type.toLowerCase()) {
      _ when attachment.isPicture => (Icons.broken_image_outlined, 'Picture'),
      final type when type.startsWith('video/') => (Icons.movie, 'Video'),
      final type when type.startsWith('audio/') => (Icons.audiotrack, 'Audio'),
      final type when type.contains('vcard') => (Icons.person, 'Contact'),
      final type when type.contains('calendar') => (Icons.event, 'Event'),
      'application/pdf' => (Icons.picture_as_pdf, 'PDF'),
      _ => (Icons.insert_drive_file_outlined, 'File'),
    };
