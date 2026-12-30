import 'dart:async';
import 'dart:io';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/pages/check_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

/// Live picture, then a photo to look at closely; the photo is deleted when the page closes.
class CameraPage extends StatefulWidget {
  const new({required this.device, required this.system, required this.front, super.key});

  final Device device;
  final SuiteSystem system;
  final bool front;

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  CameraView? _view;
  String? _photo;
  bool _taking = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  @override
  void dispose() {
    unawaited(widget.device.closeCamera());
    _deletePhoto();
    super.dispose();
  }

  void _deletePhoto() {
    if (_photo case final path?) File(path).deleteSync();
  }

  Future<void> _open() async {
    if (!await widget.system.request([SuitePermission.camera])) {
      if (mounted) context.leave(const Result.untested('Needs the camera permission'));
      return;
    }
    await _orLeave(() async {
      final view = await widget.device.openCamera(front: widget.front);
      if (mounted) setState(() => _view = view);
    });
  }

  Future<void> _take() async {
    setState(() => _taking = true);
    await _orLeave(() async {
      final path = await widget.device.takePhoto();
      if (mounted) {
        setState(() {
          _photo = path;
          _taking = false;
        });
      } else {
        File(path).deleteSync();
      }
    });
  }

  Future<void> _orLeave(Future<void> Function() action) async {
    try {
      await action();
    } on PlatformException catch (e) {
      if (mounted) context.leave(Result.refused(e));
    }
  }

  void _retake() {
    _deletePhoto();
    setState(() => _photo = null);
  }

  @override
  Widget build(BuildContext context) => CheckPage(
    check: widget.front ? Check.frontCamera : Check.rearCamera,
    body: Center(
      child: switch ((_photo, _view)) {
        (final path?, _) => InteractiveViewer(maxScale: 8, child: Image.file(File(path))),
        (_, final view?) => _Live(view),
        _ => const AppProgress(),
      },
    ),
    actions: [
      if (_photo == null)
        FilledButton(onPressed: _view == null || _taking ? null : _take, child: const Text('Take a photo'))
      else ...[
        TextButton(onPressed: _retake, child: const Text('Take another')),
        const Verdict(
          question: 'Is the photo sharp, without spots or stripes?',
          failed: 'Not sharp, or with spots or stripes',
        ),
      ],
    ],
  );
}

class _Live extends StatelessWidget {
  const new(this.view);

  final CameraView view;

  @override
  Widget build(BuildContext context) => FittedBox(
    child: Transform.flip(
      flipX: view.mirror,
      child: RotatedBox(
        quarterTurns: view.turns,
        child: SizedBox(
          width: view.width,
          height: view.height,
          child: Texture(textureId: view.texture),
        ),
      ),
    ),
  );
}
