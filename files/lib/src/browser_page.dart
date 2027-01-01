import 'dart:async';
import 'dart:io';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:fuzzy_search/fuzzy_search.dart';
import 'package:kuhy_files/src/breadcrumbs.dart';
import 'package:kuhy_files/src/disk.dart';
import 'package:kuhy_files/src/entry.dart';
import 'package:kuhy_files/src/entry_tile.dart';
import 'package:kuhy_files/src/file_jobs.dart';
import 'package:kuhy_files/src/job_bar.dart';
import 'package:kuhy_files/src/view_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:suite_kit/suite_kit.dart';

part 'browser_source.dart';

/// A folder one can walk around in, or a flat list of files, with everything one can do to them.
class BrowserPage extends StatefulWidget {
  const new({
    required this.source,
    required this.jobs,
    required this.settings,
    this.system = const SuiteSystem(),
    super.key,
  });

  final BrowserSource source;
  final FileJobs jobs;
  final ViewSettings settings;
  final SuiteSystem system;

  @override
  State<BrowserPage> createState() => _BrowserPageState();
}

class _BrowserPageState extends State<BrowserPage> {
  late String? _folder = widget.source.root;
  late bool _searching = widget.source._isSearch;
  final _query = TextEditingController();
  final _selected = <String>{};
  List<FileEntry>? _entries;
  String? _error;
  Timer? _typing;
  int _loads = 0;

  FileJobs get _jobs => widget.jobs;
  bool get _atRoot => _folder == widget.source.root;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _typing?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final load = ++_loads;
    final folder = _folder;
    final query = _query.text.trim();
    List<FileEntry> entries;
    String? error;
    try {
      entries = query.isNotEmpty && (folder != null || widget.source._isSearch)
          ? await _search(_jobs.run, folder == null ? widget.source.roots : [folder], query)
          : folder != null
          ? await _list(_jobs.run, folder)
          : await _collect(_jobs.run, widget.source._find, widget.source.roots);
    } on FileSystemException catch (e) {
      entries = const [];
      error = describeError(e);
    }
    // A slower, older load must not replace a newer one.
    if (!mounted || load != _loads) return;
    setState(() {
      _entries = entries;
      _error = error;
      _selected.retainAll([for (final entry in entries) entry.path]);
    });
  }

  void _goTo(String folder) {
    setState(() {
      _folder = folder;
      _entries = null;
      _selected.clear();
      _closeSearch();
    });
    unawaited(_load());
  }

  void _closeSearch() {
    _searching = widget.source._isSearch;
    _query.clear();
  }

  void _back() {
    if (_selected.isNotEmpty) {
      setState(_selected.clear);
    } else if (_searching && !widget.source._isSearch) {
      setState(_closeSearch);
      unawaited(_load());
    } else {
      _goTo(p.dirname(_folder!));
    }
  }

  List<FileEntry> _visible() {
    final settings = widget.settings;
    final shown = fuzzyFilter(_query.text, [
      for (final entry in _entries!)
        if (settings.showHidden || !entry.isHidden) entry,
    ], (entry) => [entry.name]);
    final order = widget.source.order;
    return sortEntries(shown, order ?? settings.sortBy, ascending: order == null && settings.ascending);
  }

  void _toggle(FileEntry entry) => setState(
    () => _selected.contains(entry.path) ? _selected.remove(entry.path) : _selected.add(entry.path),
  );

  Future<void> _open(FileEntry entry) async {
    if (_selected.isNotEmpty) {
      _toggle(entry);
    } else if (entry.isFolder) {
      if (_folder != null) return _goTo(entry.path);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => BrowserPage(
            source: BrowserSource.folder(entry.path, entry.name),
            jobs: _jobs,
            settings: widget.settings,
            system: widget.system,
          ),
        ),
      );
      await _load();
    } else if (p.extension(entry.name).toLowerCase() == '.zip') {
      await _offerExtract(entry);
    } else {
      await _show(() => widget.system.openFile(entry.path, mimeOf(entry.path)));
    }
  }

  Future<void> _offerExtract(FileEntry entry) async {
    final extract = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(entry.name),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Open')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Extract')),
        ],
      ),
    );
    if (extract == null) return;
    if (extract) return await _run(_jobs.extract(entry.path));
    await _show(() => widget.system.openFile(entry.path, mimeOf(entry.path)));
  }

  /// Hands files to another app; says so when none can take them.
  Future<void> _show(Future<void> Function() action) async {
    try {
      await action();
    } on PlatformException catch (e) {
      if (mounted) showError(context, e.message ?? 'Unopenable');
    }
  }

  Future<void> _run(Future<String?> job) async {
    setState(_selected.clear);
    final error = await job;
    if (!mounted) return;
    if (error != null) showError(context, error);
    await _load();
  }

  Future<void> _delete() async {
    final paths = _selected.toList();
    final what = paths.length == 1 ? p.basename(paths.single) : '${paths.length} items';
    final sure = await confirmDestructive(context, title: 'Delete?', message: what);
    if (sure) await _run(_jobs.delete(paths));
  }

  Future<void> _rename() async {
    final path = _selected.single;
    final old = p.basename(path);
    final name = await promptText(
      context,
      title: 'Rename',
      initial: old,
      action: 'Rename',
      validate: (name) => name == old ? null : nameError(p.dirname(path), name),
    );
    if (name != null && name != old) await _change(() => renameEntry(path, name));
  }

  Future<void> _newFolder() async {
    final folder = _folder!;
    final name = await promptText(
      context,
      title: 'Folder',
      action: 'Create',
      validate: (name) => nameError(folder, name),
    );
    if (name != null) await _change(() => createFolder(folder, name));
  }

  Future<void> _change(void Function() change) async {
    try {
      change();
    } on FileSystemException catch (e) {
      showError(context, describeError(e));
    }
    _selected.clear();
    await _load();
  }

  Future<void> _share() async {
    final files = [
      for (final path in _selected)
        if (!FileSystemEntity.isDirectorySync(path)) path,
    ];
    if (files.isEmpty) {
      showError(context, 'Unshareable');
      return;
    }
    final mimes = files.map(mimeOf).toSet();
    await _show(() => widget.system.shareFiles(files, mime: mimes.length == 1 ? mimes.single : '*/*'));
  }

  Future<void> _details() async {
    final paths = _selected.toList();
    final total = _measure(_jobs.run, paths);
    final single = paths.length == 1 ? _entries!.firstWhere((entry) => entry.path == paths.single) : null;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(single?.name ?? '${paths.length} items'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FutureBuilder(
              future: total,
              builder: (context, snapshot) => Text(switch (snapshot.data) {
                null => 'Counting…',
                (:final files, :final bytes) =>
                  '${formatBytes(bytes)} ($bytes bytes)${single?.isFolder ?? true ? ' in $files files' : ''}',
              }),
            ),
            if (single != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text('Changed ${formatDayTime(single.modified, now: DateTime.now())}'),
              const SizedBox(height: AppSpacing.sm),
              // A long press selects it, so it is a target (WCAG 2.5.5).
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: SelectableText(p.dirname(single.path)),
              ),
            ],
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_jobs, widget.settings]),
    builder: (context, _) => PopScope(
      canPop: _selected.isEmpty && _atRoot && (!_searching || widget.source._isSearch),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AppPage(
        name: _atRoot ? widget.source.title : p.basename(_folder!),
        actions: _selected.isNotEmpty
            ? _selectionActions()
            : _searching
            ? const []
            : [
                IconButton(
                  tooltip: 'Search',
                  icon: const Icon(Icons.search),
                  onPressed: () => setState(() => _searching = true),
                ),
                _viewMenu(),
              ],
        body: Column(
          children: [
            if (_searching && _selected.isEmpty) _searchField(),
            if (_folder != null && !_searching)
              Breadcrumbs(
                root: widget.source.root!,
                title: widget.source.title,
                folder: _folder!,
                onOpen: _goTo,
              ),
            Expanded(child: _content(context)),
          ],
        ),
        floatingActionButton: _folder == null || _searching || _selected.isNotEmpty || _jobs.clip != null
            ? null
            : FloatingActionButton(
                tooltip: 'Folder',
                onPressed: _newFolder,
                child: const Icon(Icons.create_new_folder_outlined),
              ),
        bottomNavigationBar: JobBar(
          jobs: _jobs,
          onPaste: _folder == null ? null : () => _run(_jobs.paste(_folder!)),
        ),
      ),
    ),
  );

  /// A page with a text field has no corner buttons, so the view menu is in the field.
  Widget _searchField() => Padding(
    padding: const EdgeInsets.all(AppSpacing.sm),
    child: TextField(
      controller: _query,
      autofocus: true,
      decoration: InputDecoration(hintText: 'Name', prefixIcon: const BackButton(), suffixIcon: _viewMenu()),
      onChanged: (_) {
        // A flat list is already here in full; a folder's subfolders still have to be searched.
        if (_folder == null && !widget.source._isSearch) return setState(() {});
        _typing?.cancel();
        _typing = Timer(const Duration(milliseconds: 300), () => unawaited(_load()));
      },
    ),
  );

  Widget _viewMenu() {
    final settings = widget.settings;
    return PopupMenuButton<VoidCallback>(
      tooltip: 'View',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        if (widget.source.order == null)
          for (final by in SortBy.values)
            CheckedPopupMenuItem(
              value: () => settings.sort(by),
              checked: by == settings.sortBy,
              child: Text('↕ ${by.label}'),
            ),
        CheckedPopupMenuItem(value: settings.toggleGrid, checked: settings.grid, child: const Text('Grid')),
        CheckedPopupMenuItem(
          value: settings.toggleHidden,
          checked: settings.showHidden,
          child: const Text('Hidden'),
        ),
      ],
    );
  }

  List<Widget> _selectionActions() {
    final paths = _selected.toList();
    void pick({required bool move}) {
      _jobs.pick(paths, move: move);
      setState(_selected.clear);
    }

    return [
      IconButton(
        tooltip: 'Cancel',
        icon: const Icon(Icons.close),
        onPressed: () => setState(_selected.clear),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        child: Text('${paths.length}'),
      ),
      IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy), onPressed: () => pick(move: false)),
      IconButton(
        tooltip: 'Move',
        icon: const Icon(Icons.drive_file_move_outline),
        onPressed: () => pick(move: true),
      ),
      IconButton(tooltip: 'Share', icon: const Icon(Icons.share), onPressed: _share),
      IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _delete),
      PopupMenuButton<VoidCallback>(
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: () => setState(() => _selected.addAll(_visible().map((entry) => entry.path))),
            child: const Text('All'),
          ),
          if (paths.length == 1) PopupMenuItem(value: _rename, child: const Text('Rename')),
          PopupMenuItem(
            value: () => _run(_jobs.zip(paths, p.dirname(paths.first))),
            child: const Text('Zip'),
          ),
          PopupMenuItem(value: _details, child: const Text('Details')),
        ],
      ),
    ];
  }

  /// Frees the last entry from the buttons in the corner.
  EdgeInsets get _listPadding {
    if (_searching && _selected.isEmpty) return EdgeInsets.zero;
    return AppPage.room + const EdgeInsets.only(bottom: kMinInteractiveDimension + AppSpacing.sm);
  }

  Widget _content(BuildContext context) {
    if (_error case final error?) {
      return EmptyState(icon: Icons.lock_outline, title: 'Unreadable', message: error);
    }
    if (_entries == null) return const Center(child: AppProgress());
    final entries = _visible();
    if (entries.isEmpty) {
      final asks = widget.source._isSearch && _query.text.trim().isEmpty;
      return EmptyState(icon: Icons.folder_open, title: asks ? 'Search' : 'Empty', message: '');
    }
    Widget tile(BuildContext context, int i) => EntryTile(
      entry: entries[i],
      grid: widget.settings.grid,
      selected: _selected.contains(entries[i].path),
      // A flat list mixes folders, so say where each file is.
      location: _folder == null || _searching ? p.dirname(entries[i].path) : null,
      onTap: () => _open(entries[i]),
      onLongPress: () => _toggle(entries[i]),
    );
    return RefreshIndicator(
      onRefresh: _load,
      child: widget.settings.grid
          ? GridView.builder(
              key: PageStorageKey('grid $_folder'),
              padding: _listPadding,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 130),
              itemCount: entries.length,
              itemBuilder: tile,
            )
          : ListView.builder(
              key: PageStorageKey('list $_folder'),
              padding: _listPadding,
              itemCount: entries.length,
              itemBuilder: tile,
            ),
    );
  }
}
