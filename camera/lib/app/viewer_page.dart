import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/app/format.dart';
import 'package:suite_camera/app/media_view.dart';
import 'package:suite_camera/core/camera_model.dart';
import 'package:suite_camera/core/types.dart';

/// The shots, newest first.
class ViewerPage extends StatefulWidget {
  const new({required this.model, super.key});

  final CameraModel model;

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  List<MediaItem>? _items;
  int _index = 0;
  bool _zoomed = false;

  /// Two fingers are a pinch, which the page would take for a swipe.
  int _fingers = 0;

  CameraModel get model => widget.model;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  void _touch(int change) {
    final pinching = _fingers > 1;
    _fingers += change;
    if (pinching != _fingers > 1) setState(() {});
  }

  Future<void> _load() async {
    final items = await model.gallery();
    if (mounted) setState(() => _items = items);
  }

  Future<void> _delete(MediaItem item) async {
    if (!await model.delete(item) || !mounted) return;
    setState(() {
      _items = [..._items!]..remove(item);
      if (_index >= _items!.length && _index > 0) _index--;
      _zoomed = false;
    });
    if (_items!.isEmpty) Navigator.of(context).pop();
  }

  Future<void> _details(MediaItem item) async {
    final details = await model.device.details(item.uri);
    if (!mounted) return;
    if (details == null) {
      showError(context, 'Details are not available for this file.');
      return;
    }
    final lines = [
      item.name,
      day(details.takenAt),
      '${details.width} × ${details.height}',
      megabytes(details.bytes),
      if (details.duration case final duration?) 'Length ${clock(duration)}',
      if (!item.isVideo)
        if (details.hasLocation) 'Has location' else 'No location',
      'DCIM/Camera',
    ];
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Details'),
        content: SingleChildScrollView(child: Text(lines.join('\n'))),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final item = items == null || items.isEmpty ? null : items[_index];
    return Scaffold(
      appBar: AppBar(
        title: Text(item == null ? '' : '${_index + 1} of ${items!.length}'),
        actions: [
          if (item != null) ...[
            // Sharing needs other apps, which stay behind the lock screen.
            if (!model.secure)
              IconButton(
                tooltip: 'Share',
                icon: const Icon(Icons.share),
                onPressed: () => unawaited(model.device.share(item)),
              ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete),
              onPressed: () => unawaited(_delete(item)),
            ),
            IconButton(
              tooltip: 'Details',
              icon: const Icon(Icons.info_outline),
              onPressed: () => unawaited(_details(item)),
            ),
          ],
        ],
      ),
      body: SafeArea(child: _body(items)),
    );
  }

  Widget _body(List<MediaItem>? items) {
    if (items == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty) {
      return const EmptyState(
        icon: Icons.photo_library_outlined,
        title: 'Nothing here yet',
        message: 'Take a photo or a video and it shows here.',
      );
    }
    return Listener(
      onPointerDown: (_) => _touch(1),
      onPointerUp: (_) => _touch(-1),
      onPointerCancel: (_) => _touch(-1),
      child: PageView.builder(
        itemCount: items.length,
        physics: _zoomed || _fingers > 1
            ? const NeverScrollableScrollPhysics()
            : null,
        onPageChanged: (index) => setState(() => _index = index),
        itemBuilder: (context, index) => MediaView(
          key: ValueKey(items[index].uri),
          device: model.device,
          item: items[index],
          onZoomed: (zoomed) => setState(() => _zoomed = zoomed),
        ),
      ),
    );
  }
}
