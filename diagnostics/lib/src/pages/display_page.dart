import 'package:design_system/design_system.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/pages/check_page.dart';
import 'package:kuhy_diagnostics/src/pages/full_screen.dart';
import 'package:material_ui/material_ui.dart';

/// One plain colour after another, then the question whether they were clean.
class DisplayPage extends StatefulWidget {
  const new({required this.device, super.key});

  final Device device;

  @override
  State<DisplayPage> createState() => _DisplayPageState();
}

class _DisplayPageState extends State<DisplayPage> {
  /// Full red, green and blue show dead dots; grey shows stains and burn-in.
  static const _colors = [
    Color(0xFFFF0000),
    Color(0xFF00FF00),
    Color(0xFF0000FF),
    Color(0xFFFFFFFF),
    Color(0xFF808080),
    Color(0xFF000000),
  ];

  /// -1 before the first colour.
  int _shown = -1;

  void _next() => setState(() => _shown++);

  @override
  Widget build(BuildContext context) {
    if (_shown >= 0 && _shown < _colors.length) {
      return FullScreen(
        device: widget.device,
        child: AppTap(
          onTap: _next,
          child: ColoredBox(color: _colors[_shown], child: const SizedBox.expand()),
        ),
      );
    }
    return CheckPage(
      check: Check.display,
      body: const SizedBox.shrink(),
      actions: [
        if (_shown < 0)
          FilledButton(onPressed: _next, child: const Text('Start'))
        else ...[
          TextButton(onPressed: () => setState(() => _shown = 0), child: const Text('Show them again')),
          const Verdict(
            question: 'Was every colour even, without dots, lines or stains?',
            failed: 'Dots, lines or stains',
          ),
        ],
      ],
    );
  }
}
