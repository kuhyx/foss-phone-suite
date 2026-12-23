import 'dart:async';

import 'package:flutter/services.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:material_ui/material_ui.dart';

/// Hides Android's bars and keeps edge swipes from leaving while it is on screen.
class FullScreen extends StatefulWidget {
  const new({required this.device, required this.child, super.key});

  final Device device;
  final Widget child;

  @override
  State<FullScreen> createState() => _FullScreenState();
}

class _FullScreenState extends State<FullScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    unawaited(widget.device.ownEdges(on: true));
  }

  @override
  void dispose() {
    unawaited(widget.device.ownEdges(on: false));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
