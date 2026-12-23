import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/message.dart';

/// A received or sent picture on the whole screen, to look at closely.
class PicturePage extends StatefulWidget {
  const new({
    required this.attachment,
    required this.bytes,
    required this.onSave,
    required this.onShare,
    super.key,
  });

  final Attachment attachment;

  /// The picture itself, as `AttachmentView.onOpen` gives it.
  final Uint8List bytes;
  final VoidCallback onSave;
  final VoidCallback onShare;

  @override
  State<PicturePage> createState() => _PicturePageState();
}

class _PicturePageState extends State<PicturePage> {
  static const _doubleTapZoom = 2.5;

  /// Larger pictures are scaled down: a small file can hold an enormous one.
  static const _mostPixels = 4096;

  final TransformationController _zoom = TransformationController();
  Offset _tapped = Offset.zero;

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  /// Goes to the place that was tapped, or back to the whole picture.
  void _toggleZoom() {
    final isWhole = _zoom.value.getMaxScaleOnAxis() <= 1;
    final corner = _tapped * (1 - _doubleTapZoom);
    _zoom.value = isWhole
        ? (Matrix4.translationValues(corner.dx, corner.dy, 0)
            ..scaleByDouble(_doubleTapZoom, _doubleTapZoom, 1, 1))
        : Matrix4.identity();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.attachment.name;
    // Dark in both themes, so that nothing outshines the picture.
    return Theme(
      data: buildDarkTheme(),
      child: AnnotatedRegion(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            title: Text(name),
            actions: [
              IconButton(
                tooltip: 'Save',
                onPressed: widget.onSave,
                icon: const Icon(Icons.download),
              ),
              IconButton(
                tooltip: 'Share',
                onPressed: widget.onShare,
                icon: const Icon(Icons.share),
              ),
            ],
          ),
          body: SafeArea(
            child: GestureDetector(
              onDoubleTapDown: (tap) => _tapped = tap.localPosition,
              onDoubleTap: _toggleZoom,
              child: InteractiveViewer(
                transformationController: _zoom,
                maxScale: 8,
                // Zoomed in, it may use the edges of the screen too.
                clipBehavior: Clip.none,
                child: SizedBox.expand(
                  child: Image(
                    image: ResizeImage(
                      MemoryImage(widget.bytes),
                      width: _mostPixels,
                      height: _mostPixels,
                      policy: ResizeImagePolicy.fit,
                    ),
                    semanticLabel: 'Picture $name',
                    errorBuilder: (_, _, _) => const Center(
                      child: SingleChildScrollView(
                        child: EmptyState(
                          icon: Icons.broken_image_outlined,
                          title: 'This picture cannot be shown',
                          message:
                              'Save or share it to open it in another app.',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
