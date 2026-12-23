import 'dart:async';

import 'package:kuhy_clock/src/access.dart';
import 'package:kuhy_clock/src/alarms_page.dart';
import 'package:kuhy_clock/src/clock_channel.dart';
import 'package:kuhy_clock/src/ring_page.dart';
import 'package:kuhy_clock/src/stopwatch.dart';
import 'package:kuhy_clock/src/stopwatch_page.dart';
import 'package:kuhy_clock/src/timers_page.dart';
import 'package:kuhy_clock/src/world_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';

enum ClockTab {
  alarms('Alarms', Icons.alarm),
  world('World', Icons.public),
  timers('Timers', Icons.hourglass_empty),
  stopwatch('Stopwatch', Icons.timer_outlined);

  new(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// The four clocks; whatever rings takes their place until it is stopped.
class HomePage extends StatefulWidget {
  const new({
    required this.prefs,
    this.first,
    this.channel = const ClockChannel(),
    this.system = const SuiteSystem(),
    super.key,
  });

  final SharedPreferences prefs;

  /// Name of the [ClockTab] to open on.
  final String? first;
  final ClockChannel channel;
  final SuiteSystem system;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<ClockState> _states;
  late final _access = Access(channel: widget.channel, system: widget.system);
  late final _stopwatch = StopwatchModel(widget.prefs);
  late ClockTab _tab = ClockTab.values.byName(widget.first ?? ClockTab.alarms.name);
  ClockState? _state;

  @override
  void initState() {
    super.initState();
    // The settings that let alarms show themselves are changed outside the app.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_access.check()));
    _states = widget.channel.states.listen((state) => setState(() => _state = state));
    widget.channel.onShow((page) => setState(() => _tab = ClockTab.values.byName(page)));
    unawaited(_access.check());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_states.cancel());
    _access.dispose();
    _stopwatch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state == null) return const Scaffold();
    if (state.ringing.firstOrNull case final ring?) return RingPage(ring: ring, channel: widget.channel);
    return Scaffold(
      body: switch (_tab) {
        ClockTab.alarms => AlarmsPage(alarms: state.alarms, channel: widget.channel, access: _access),
        ClockTab.world => WorldPage(prefs: widget.prefs),
        ClockTab.timers => TimersPage(timers: state.timers, channel: widget.channel, access: _access),
        ClockTab.stopwatch => StopwatchPage(model: _stopwatch),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab.index,
        onDestinationSelected: (index) => setState(() => _tab = ClockTab.values[index]),
        destinations: [
          for (final tab in ClockTab.values) NavigationDestination(icon: Icon(tab.icon), label: tab.label),
        ],
      ),
    );
  }
}
