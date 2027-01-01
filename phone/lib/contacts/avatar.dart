import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/android.dart';

/// A contact's photo, or the first letter of the name.
class Avatar extends StatefulWidget {
  const new({
    required this.android,
    required this.name,
    this.photoUri,
    this.version,
    this.radius = 20,
    super.key,
  });

  final Android android;
  final String name;
  final String? photoUri;

  /// Reads the photo again when this changes: a new photo keeps its address.
  final Object? version;
  final double radius;

  @override
  State<Avatar> createState() => _AvatarState();
}

class _AvatarState extends State<Avatar> {
  Uint8List? _photo;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(Avatar old) {
    super.didUpdateWidget(old);
    final other = old.photoUri != widget.photoUri;
    if (other) _photo = null; // Never the face of the row's last contact.
    if (other || old.version != widget.version) unawaited(_load());
  }

  Future<void> _load() async {
    final uri = widget.photoUri;
    Uint8List? photo;
    if (uri != null) {
      try {
        photo = await widget.android.readBytes(uri);
      } on Exception {
        photo = null; // The letter stands in.
      }
    }
    if (mounted && uri == widget.photoUri) setState(() => _photo = photo);
  }

  @override
  Widget build(BuildContext context) {
    final letter = widget.name.trim().characters.firstOrNull?.toUpperCase();
    return CircleAvatar(
      radius: widget.radius,
      foregroundImage: _photo == null ? null : MemoryImage(_photo!),
      child: ExcludeSemantics(
        child:
            letter == null || !RegExp(r'\p{L}', unicode: true).hasMatch(letter)
            ? Icon(Icons.person, size: widget.radius)
            // Grows with the phone's text size, as far as the circle lets it.
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  letter,
                  style: TextStyle(fontSize: widget.radius * 0.9),
                ),
              ),
      ),
    );
  }
}
