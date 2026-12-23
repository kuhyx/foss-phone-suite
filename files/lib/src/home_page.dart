import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:kuhy_files/src/browser_page.dart';
import 'package:kuhy_files/src/entry.dart';
import 'package:kuhy_files/src/file_jobs.dart';
import 'package:kuhy_files/src/storage.dart';
import 'package:kuhy_files/src/view_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:suite_kit/suite_kit.dart';

/// Storage volumes and what is on them, by kind.
class HomePage extends StatefulWidget {
  const new({required this.jobs, required this.settings, this.storage = const Storage(), super.key});

  final FileJobs jobs;
  final ViewSettings settings;
  final Storage storage;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final AppLifecycleListener _lifecycle;
  List<Volume> _volumes = const [];

  @override
  void initState() {
    super.initState();
    // A card or drive may have been plugged in meanwhile.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_load()));
    unawaited(_load());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final volumes = await widget.storage.volumes();
    if (mounted) setState(() => _volumes = volumes);
  }

  Future<void> _open(BrowserSource source) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BrowserPage(source: source, jobs: widget.jobs, settings: widget.settings),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final roots = [for (final volume in _volumes) volume.path];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Files'),
        actions: [
          IconButton(
            tooltip: 'Search',
            icon: const Icon(Icons.search),
            onPressed: () => _open(BrowserSource.search(roots)),
          ),
          const AboutButton(appName: 'Files'),
        ],
      ),
      body: ListView(
        children: [
          for (final volume in _volumes)
            ListTile(
              leading: Icon(volume == _volumes.first ? Icons.phone_android : Icons.sd_card_outlined),
              title: Text(volume.label),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${formatBytes(volume.used)} used of ${formatBytes(volume.total)}'),
                  const SizedBox(height: AppSpacing.xs),
                  LinearProgressIndicator(value: volume.total == 0 ? 0 : volume.used / volume.total),
                ],
              ),
              onTap: () => _open(BrowserSource.folder(volume.path, volume.label)),
            ),
          if (_volumes.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.download),
              title: const Text('Downloads'),
              onTap: () => _open(BrowserSource.folder(p.join(roots.first, 'Download'), 'Downloads')),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: const Text('Recent'),
            onTap: () => _open(BrowserSource.recent(roots)),
          ),
          ListTile(
            leading: const Icon(Icons.data_usage),
            title: const Text('Largest files'),
            onTap: () => _open(BrowserSource.largest(roots)),
          ),
          for (final kind in FileKind.values)
            if (kind != FileKind.other)
              ListTile(
                leading: Icon(kind.icon),
                title: Text(kind.label),
                onTap: () => _open(BrowserSource.kind(roots, kind)),
              ),
        ],
      ),
    );
  }
}
