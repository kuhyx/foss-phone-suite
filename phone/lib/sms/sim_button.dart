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
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 160),
    child: AppMenuField<int>.small(
      tooltip: 'Choose the SIM',
      icon: const Icon(Icons.sim_card_outlined),
      initialValue: chosen.id,
      items: [
        for (final sim in sims)
          DropdownMenuItem(value: sim.id, child: Text(_name(sim))),
      ],
      onChanged: (id) => onChosen(id!),
    ),
  );
}
