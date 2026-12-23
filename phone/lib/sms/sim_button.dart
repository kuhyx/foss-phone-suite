import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/sms_android.dart';

/// Shows which SIM sends the message and lets the user change it.
class SimButton extends StatelessWidget {
  const new({
    required this.sims,
    required this.chosen,
    required this.onChosen,
    super.key,
  });

  final List<SmsSim> sims;
  final SmsSim chosen;
  final ValueChanged<int> onChosen;

  /// With its place, because both may be from the same carrier.
  String _name(SmsSim sim) => 'SIM ${sims.indexOf(sim) + 1}: ${sim.label}';

  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
    tooltip: 'Choose the SIM',
    requestFocus: false,
    initialValue: chosen.id,
    onSelected: onChosen,
    itemBuilder: (_) => [
      for (final sim in sims)
        CheckedPopupMenuItem(
          value: sim.id,
          checked: sim == chosen,
          child: Text(_name(sim)),
        ),
    ],
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48, maxWidth: 160),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.xs,
        children: [
          const Icon(Icons.sim_card_outlined, size: 20),
          Flexible(
            child: Text(
              _name(chosen),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    ),
  );
}
