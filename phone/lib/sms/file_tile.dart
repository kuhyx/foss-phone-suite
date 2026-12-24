import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/outgoing.dart';
import 'package:suite_phone/sms/sms_android.dart';

/// A picture or file that waits to be sent.
class FileTile extends StatefulWidget {
  const new({
    required this.android,
    required this.file,
    required this.height,
    required this.onRemove,
    super.key,
  });

  final SmsAndroid android;
  final OutgoingFile file;
  final double height;

  /// Null while it cannot be taken out.
  final VoidCallback? onRemove;

  @override
  State<FileTile> createState() => _FileTileState();
}

class _FileTileState extends State<FileTile> {
  Uint8List? _picture;

  FileInfo get _info => widget.file.info;

  @override
  void initState() {
    super.initState();
    if (_info.type.startsWith('image/')) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final bytes = await widget.android.jpeg(
        widget.file.uri,
        maxSide: 300,
        quality: 80,
      );
      if (mounted) setState(() => _picture = bytes);
    } on PlatformException {
      // The name stands in, and sending says what is wrong.
    }
  }

  @override
  Widget build(BuildContext context) {
    final picture = _picture;
    return AppCard(
      padding: EdgeInsets.zero,
      // The picture reaches the card's corners.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: SizedBox(
          height: widget.height,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (picture == null)
                _name()
              else
                Image.memory(
                  picture,
                  width: widget.height,
                  height: widget.height,
                  fit: BoxFit.cover,
                  semanticLabel: _info.name,
                  errorBuilder: (_, _, _) => _name(),
                ),
              IconButton(
                tooltip: 'Remove ${_info.name}',
                onPressed: widget.onRemove,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _name() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(width: AppSpacing.sm),
      const Icon(Icons.insert_drive_file_outlined),
      const SizedBox(width: AppSpacing.xs),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 120),
        child: Text(_info.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ],
  );
}
