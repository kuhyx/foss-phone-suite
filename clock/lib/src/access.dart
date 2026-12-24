import 'package:design_system/design_system.dart';
import 'package:kuhy_clock/src/clock_channel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

/// Whether Android lets a ringing alarm show itself.
class Access extends ChangeNotifier {
  new({required this.channel, required this.system});

  final ClockChannel channel;
  final SuiteSystem system;

  static const List<String> _wanted = [SuitePermission.notifications];

  bool _notifies = true;
  bool _coversLockScreen = true;

  Future<void> check() async {
    _notifies = await system.has(_wanted);
    _coversLockScreen = await channel.canCoverLockScreen();
    notifyListeners();
  }

  /// Asks for notifications unless they are allowed: the first alarm or timer is when they start to matter.
  Future<void> ask() async {
    if (!await system.has(_wanted)) await system.request(_wanted);
    await check();
  }

  /// What is missing and how to mend it; null when all is well.
  ({String text, VoidCallback mend})? get problem => switch ((_notifies, _coversLockScreen)) {
    (false, _) => (
      text: 'Notifications are off, so a ringing alarm cannot show its Stop button.',
      mend: system.openAppSettings,
    ),
    (_, false) => (
      text: 'Alarms ring, but may not open over the lock screen.',
      mend: channel.coverLockScreenSettings,
    ),
    _ => null,
  };
}

/// Says what [access] lacks, or takes no room.
class AccessCard extends StatelessWidget {
  const new({required this.access, super.key});

  final Access access;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: access,
    builder: (_, _) => switch (access.problem) {
      null => const SizedBox.shrink(),
      final problem => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: AppBanner(
          problem.text,
          tone: AppPillTone.warning,
          icon: Icons.warning_amber,
          action: TextButton(onPressed: problem.mend, child: const Text('Allow')),
        ),
      ),
    },
  );
}
