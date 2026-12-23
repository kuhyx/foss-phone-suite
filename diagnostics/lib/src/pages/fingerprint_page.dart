import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/pages/check_page.dart';
import 'package:material_ui/material_ui.dart';

/// Android's own fingerprint question; the app never sees the finger.
class FingerprintPage extends StatefulWidget {
  const new({required this.device, super.key});

  final Device device;

  @override
  State<FingerprintPage> createState() => _FingerprintPageState();
}

class _FingerprintPageState extends State<FingerprintPage> {
  @override
  void initState() {
    super.initState();
    unawaited(_ask());
  }

  Future<void> _ask() async {
    try {
      final known = await widget.device.fingerprint();
      if (known && mounted) context.leave(const Result.passed('Knows the finger'));
    } on PlatformException catch (e) {
      if (mounted) context.leave(e.code == 'empty' ? Result.untested(e.message!) : Result.refused(e));
    }
  }

  @override
  Widget build(BuildContext context) => CheckPage(
    check: Check.fingerprint,
    body: Center(child: Icon(Check.fingerprint.icon, size: AppSpacing.xxl * 2)),
    actions: [
      FilledButton.tonal(
        onPressed: () => context.leave(const Result.failed('Does not know the finger')),
        child: const Text('It does not work'),
      ),
      FilledButton(onPressed: _ask, child: const Text('Try again')),
    ],
  );
}
