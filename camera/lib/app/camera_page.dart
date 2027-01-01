import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/app/preview_view.dart';
import 'package:suite_camera/app/review_view.dart';
import 'package:suite_camera/app/shutter_controls.dart';
import 'package:suite_camera/app/top_controls.dart';
import 'package:suite_camera/app/viewer_page.dart';
import 'package:suite_camera/core/camera_model.dart';
import 'package:suite_camera/core/device.dart';

class CameraPage extends StatefulWidget {
  const new({required this.device, super.key});

  final CameraDevice device;

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  late final CameraModel _model = CameraModel(widget.device);
  late final AppLifecycleListener _lifecycle;

  /// What is above the shutter: a notice there covers no control of it, and
  /// takes the viewfinder's dark theme.
  final GlobalKey<State<StatefulWidget>> _picture = GlobalKey();

  @override
  void initState() {
    super.initState();
    _model.onNotice = (text, {required error}) {
      if (!mounted) return;
      // Behind the viewer, only the app's own messenger can be seen.
      final front = ModalRoute.isCurrentOf(context) ?? true;
      final at = (front ? _picture.currentContext : null) ?? context;
      error ? showError(at, text) : showToast(at, text);
    };
    _lifecycle = AppLifecycleListener(
      onHide: _model.paused,
      onResume: () => unawaited(_model.resumed()),
    );
    unawaited(_model.start());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _openViewer() async {
    // In the viewer the volume keys change the volume again.
    await widget.device.setShutterKeys(enabled: false);
    if (!mounted) return;
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => ViewerPage(model: _model)));
    await widget.device.setShutterKeys(enabled: true);
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    // Light icons on the black behind the system bars, in both themes.
    value: SystemUiOverlayStyle.light.copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    ),
    child: Theme(
      // A viewfinder is dark whatever the phone's theme is.
      data: buildDarkTheme(),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: ListenableBuilder(
          listenable: _model,
          builder: (context, _) => SafeArea(child: _body(context)),
        ),
      ),
    ),
  );

  Widget _body(BuildContext context) {
    if (_model.review != null) return _noticed(ReviewView(model: _model));
    final sideways = MediaQuery.orientationOf(context) == Orientation.landscape;
    final children = [
      TopControls(model: _model, vertical: sideways),
      Expanded(child: _noticed(PreviewView(model: _model))),
      ShutterControls(
        model: _model,
        vertical: sideways,
        onOpenViewer: _openViewer,
      ),
    ];
    return sideways ? Row(children: children) : Column(children: children);
  }

  Widget _noticed(Widget child) => ScaffoldMessenger(
    child: Scaffold(
      backgroundColor: Colors.black,
      body: KeyedSubtree(key: _picture, child: child),
    ),
  );
}
