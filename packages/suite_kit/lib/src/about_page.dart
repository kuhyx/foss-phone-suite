import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:kuhy_credit/kuhy_credit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/src/suite_system.dart';

const suiteSourceUrl = 'https://github.com/kuhyx/foss-phone-suite';

/// Button that opens [AboutPage].
class AboutButton extends StatelessWidget {
  const new({required this.appName, super.key});

  final String appName;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'About',
    icon: const Icon(Icons.info_outline),
    onPressed: () =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AboutPage(appName: appName))),
  );
}

/// Name, licence, source and credit.
class AboutPage extends StatelessWidget {
  const new({required this.appName, this.system = const SuiteSystem(), super.key});

  final String appName;
  final SuiteSystem system;

  @override
  Widget build(BuildContext context) => AppPage(
    name: 'About $appName',
    body: ListView(
      children: [
        const ListTile(leading: Icon(Icons.balance), title: Text('MIT')),
        ListTile(
          leading: const Icon(Icons.code),
          title: const Text('Source'),
          subtitle: const Text(suiteSourceUrl),
          onTap: () => system.openUri(suiteSourceUrl),
        ),
        ListTile(
          leading: const Icon(Icons.article_outlined),
          title: const Text('Licences'),
          onTap: () =>
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LicencesPage())),
        ),
        const Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Center(child: KuhyCredit()),
        ),
      ],
    ),
  );
}

/// The licences of every package in the app. Flutter's own page has a top bar.
class LicencesPage extends StatefulWidget {
  const new({super.key});

  @override
  State<LicencesPage> createState() => _LicencesPageState();
}

class _LicencesPageState extends State<LicencesPage> {
  final Future<Map<String, List<String>>> _texts = _load();

  static Future<Map<String, List<String>>> _load() async {
    final texts = <String, List<String>>{};
    await for (final licence in LicenseRegistry.licenses) {
      final text = licence.paragraphs.map((p) => p.text).join('\n\n');
      for (final package in licence.packages) {
        texts.putIfAbsent(package, () => []).add(text);
      }
    }
    return texts;
  }

  @override
  Widget build(BuildContext context) => AppPage(
    name: 'Licences',
    body: FutureBuilder(
      future: _texts,
      builder: (context, snapshot) {
        final texts = snapshot.data;
        if (texts == null) return const Center(child: CircularProgressIndicator());
        final packages = texts.keys.toList()..sort();
        return ListView.builder(
          itemCount: packages.length,
          itemBuilder: (context, i) => ExpansionTile(
            title: Text(packages[i]),
            childrenPadding: const EdgeInsets.all(AppSpacing.lg),
            children: [Text(texts[packages[i]]!.join('\n\n'))],
          ),
        );
      },
    ),
  );
}
