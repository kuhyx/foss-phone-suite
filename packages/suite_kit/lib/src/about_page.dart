import 'package:design_system/design_system.dart';
import 'package:kuhy_credit/kuhy_credit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/src/suite_system.dart';

const suiteSourceUrl = 'https://github.com/kuhyx/foss-phone-suite';

/// App bar button that opens [AboutPage].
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('About $appName')),
    body: ListView(
      children: [
        const ListTile(
          leading: Icon(Icons.balance),
          title: Text('Free and open source'),
          subtitle: Text('MIT licence. No ads, no tracking, no internet permission.'),
        ),
        ListTile(
          leading: const Icon(Icons.code),
          title: const Text('Source code'),
          subtitle: const Text(suiteSourceUrl),
          onTap: () => system.openUri(suiteSourceUrl),
        ),
        ListTile(
          leading: const Icon(Icons.article_outlined),
          title: const Text('Open source licences'),
          onTap: () => showLicensePage(context: context, applicationName: appName),
        ),
        const Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Center(child: KuhyCredit()),
        ),
      ],
    ),
  );
}
