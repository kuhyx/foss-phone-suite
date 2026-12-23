import 'package:kuhy_files/src/file_jobs.dart';
import 'package:kuhy_files/src/home_page.dart';
import 'package:kuhy_files/src/view_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final jobs = FileJobs();
  final settings = ViewSettings(await SharedPreferences.getInstance());
  runApp(
    SuiteApp(
      title: 'Files',
      home: PermissionGate(
        permissions: const [SuitePermission.allFiles],
        reason: 'To show and manage your files, this app needs access to all of them.',
        builder: (_) => HomePage(jobs: jobs, settings: settings),
      ),
    ),
  );
}
