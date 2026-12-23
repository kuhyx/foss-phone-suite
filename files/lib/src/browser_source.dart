part of 'browser_page.dart';

const _shortList = 100;

List<FileEntry> _topFiles(List<String> roots, SortBy by) =>
    sortEntries(filesOfKind(roots, null), by, ascending: false).take(_shortList).toList();

/// Where a [BrowserPage] gets its entries.
class BrowserSource {
  /// One folder and everything below it.
  new folder(String this.root, this.title) : roots = [root], order = null, _find = _none;

  /// Nothing until something is typed.
  const new search(this.roots) : title = 'Search', root = null, order = null, _find = _none;

  new kind(this.roots, FileKind kind)
    : title = kind.label,
      root = null,
      order = null,
      _find = ((roots) => filesOfKind(roots, kind));

  new recent(this.roots)
    : title = 'Recent',
      root = null,
      order = SortBy.date,
      _find = ((roots) => _topFiles(roots, SortBy.date));

  new largest(this.roots)
    : title = 'Largest files',
      root = null,
      order = SortBy.size,
      _find = ((roots) => _topFiles(roots, SortBy.size));

  final String title;

  /// The folder one can walk around in, or null for a flat list.
  final String? root;
  final List<String> roots;

  /// A fixed order, newest or largest first; null follows the settings.
  final SortBy? order;
  final List<FileEntry> Function(List<String> roots) _find;

  bool get _isSearch => root == null && identical(_find, _none);

  static List<FileEntry> _none(List<String> roots) => const [];
}

// Top level, so the closures sent to the isolate capture nothing but their arguments.
Future<List<FileEntry>> _list(Runner run, String folder) => run(() => listFolder(folder));
Future<List<FileEntry>> _search(Runner run, List<String> roots, String query) =>
    run(() => searchByName(roots, query));
Future<List<FileEntry>> _collect(
  Runner run,
  List<FileEntry> Function(List<String> roots) find,
  List<String> roots,
) => run(() => find(roots));
Future<({int files, int bytes})> _measure(Runner run, List<String> paths) => run(() => measure(paths));
