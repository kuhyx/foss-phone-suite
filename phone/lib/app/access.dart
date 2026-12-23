import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/android.dart';

/// Shows [child] once [permissions] are granted, and before that why they are
/// needed and a button that asks.
class PermissionGate extends StatefulWidget {
  const new({
    required this.android,
    required this.permissions,
    required this.icon,
    required this.title,
    required this.reason,
    required this.child,
    this.onGranted,
    super.key,
  });

  final Android android;
  final List<String> permissions;
  final IconData icon;
  final String title;
  final String reason;
  final Widget child;
  final VoidCallback? onGranted;

  @override
  State<PermissionGate> createState() => _PermissionGateState();
}

class _PermissionGateState extends State<PermissionGate> {
  bool? _granted;
  var _refused = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Coming back from the system settings may have changed the answer.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_check()));
    unawaited(_check());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _set({required bool granted}) {
    if (!mounted) return;
    final news = granted && _granted != true;
    setState(() => _granted = granted);
    if (news) widget.onGranted?.call();
  }

  Future<void> _check() async =>
      _set(granted: await widget.android.hasPermissions(widget.permissions));

  Future<void> _ask() async {
    final granted = await widget.android.requestPermissions(widget.permissions);
    if (mounted) setState(() => _refused = !granted);
    _set(granted: granted);
  }

  @override
  Widget build(BuildContext context) {
    if (_granted == null) return const SizedBox.shrink();
    if (_granted!) return widget.child;
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EmptyState(
              icon: widget.icon,
              title: widget.title,
              message: _refused
                  ? '${widget.reason} If Android no longer asks, allow it in '
                        'the app settings.'
                  : widget.reason,
            ),
            FilledButton(onPressed: _ask, child: const Text('Allow')),
            if (_refused)
              TextButton(
                onPressed: widget.android.openAppSettings,
                child: const Text('Open settings'),
              ),
            const SizedBox(height: AppSpacing.xxl * 2),
          ],
        ),
      ),
    );
  }
}

/// Explains, then asks. For permissions a single action needs.
Future<bool> ensurePermissions(
  BuildContext context,
  Android android,
  List<String> permissions,
  String reason,
) async {
  if (await android.hasPermissions(permissions)) return true;
  if (!context.mounted) return false;
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      content: Text(reason),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
  return go == true && await android.requestPermissions(permissions);
}
