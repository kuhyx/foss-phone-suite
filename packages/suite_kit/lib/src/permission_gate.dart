import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/src/suite_system.dart';

/// Shows [builder] once [permissions] are granted; until then says why they are needed.
class PermissionGate extends StatefulWidget {
  const new({
    required this.permissions,
    required this.reason,
    required this.builder,
    this.system = const SuiteSystem(),
    super.key,
  });

  final List<String> permissions;
  final String reason;
  final WidgetBuilder builder;
  final SuiteSystem system;

  @override
  State<PermissionGate> createState() => _PermissionGateState();
}

class _PermissionGateState extends State<PermissionGate> {
  late final AppLifecycleListener _lifecycle;
  bool? _granted;
  bool _refused = false;

  @override
  void initState() {
    super.initState();
    // The user may grant or revoke in Settings and come back.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_check()));
    unawaited(_check());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final granted = await widget.system.has(widget.permissions);
    if (mounted) setState(() => _granted = granted);
  }

  Future<void> _ask() async {
    final granted = await widget.system.request(widget.permissions);
    if (mounted) {
      setState(() {
        _granted = granted;
        _refused = !granted;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final granted = _granted;
    if (granted == null) return const Scaffold();
    if (granted) return widget.builder(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_open, size: 48),
              const SizedBox(height: AppSpacing.md),
              Text(widget.reason, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.md),
              FilledButton(onPressed: _ask, child: const Text('Allow access')),
              if (_refused)
                TextButton(onPressed: widget.system.openAppSettings, child: const Text('Open app settings')),
            ],
          ),
        ),
      ),
    );
  }
}
