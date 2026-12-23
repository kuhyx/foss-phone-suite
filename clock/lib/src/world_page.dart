import 'package:clock/clock.dart';
import 'package:design_system/design_system.dart';
import 'package:kuhy_clock/src/city.dart';
import 'package:kuhy_clock/src/ticking.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';

/// The time here and in the chosen cities, from west to east.
class WorldPage extends StatefulWidget {
  const new({required this.prefs, super.key});

  final SharedPreferences prefs;

  @override
  State<WorldPage> createState() => _WorldPageState();
}

class _WorldPageState extends State<WorldPage> {
  static const _key = 'cities';

  late final List<City> _cities = [
    for (final stored in widget.prefs.getStringList(_key) ?? const <String>[]) City.parse(stored),
  ];

  void _change(void Function() change) {
    setState(change);
    widget.prefs.setStringList(_key, [for (final city in _cities) city.stored]).ignore();
  }

  Future<void> _add() async {
    final city = await showSearch(context: context, delegate: _CitySearch());
    if (city == null || !mounted || _cities.any((one) => one.stored == city.stored)) return;
    _change(() => _cities.add(city));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = clock.now();
    _cities.sort((a, b) {
      final byTime = a.offsetAt(now).compareTo(b.offsetAt(now));
      return byTime == 0 ? a.name.compareTo(b.name) : byTime;
    });
    return Scaffold(
      appBar: AppBar(
        title: const Text('World clock'),
        actions: const [AboutButton(appName: 'Clock')],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add a city',
        onPressed: _add,
        child: const Icon(Icons.add),
      ),
      body: Ticking(
        builder: (context, now) => ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            Center(child: Text(formatTime(now), style: text.displayLarge)),
            Center(child: Text('Here, ${now.timeZoneName}')),
            const SizedBox(height: AppSpacing.md),
            for (final city in _cities)
              ListTile(
                key: ValueKey(city.stored),
                title: Text(city.name),
                subtitle: Text(differenceText(there: city.offsetAt(now), here: now.timeZoneOffset, now: now)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(formatTime(city.timeAt(now)), style: text.headlineMedium),
                    IconButton(
                      tooltip: 'Remove ${city.name}',
                      icon: const Icon(Icons.close),
                      onPressed: () => _change(() => _cities.remove(city)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CitySearch extends SearchDelegate<City?> {
  new() : super(searchFieldLabel: 'City');

  final List<City> _all = allCities();

  @override
  List<Widget> buildActions(BuildContext context) => [
    IconButton(tooltip: 'Clear', icon: const Icon(Icons.clear), onPressed: () => query = ''),
  ];

  @override
  Widget buildLeading(BuildContext context) => BackButton(onPressed: () => close(context, null));

  @override
  Widget buildResults(BuildContext context) => buildSuggestions(context);

  @override
  Widget buildSuggestions(BuildContext context) {
    final wanted = query.trim().toLowerCase();
    final found = [
      for (final city in _all)
        if (city.name.toLowerCase().contains(wanted) || city.region.toLowerCase() == wanted) city,
    ];
    if (found.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off,
        title: 'No such city',
        message: 'Try a large city in the same time zone.',
      );
    }
    return ListView.builder(
      itemCount: found.length,
      itemBuilder: (context, index) => ListTile(
        title: Text(found[index].name),
        subtitle: Text(found[index].region),
        onTap: () => close(context, found[index]),
      ),
    );
  }
}
