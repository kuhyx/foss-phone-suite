import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// What a file is, by its extension: enough for an icon, a category and an app to open it with.
enum FileKind {
  image('Images', Icons.image_outlined, 'image/*', [
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'heic',
    'heif',
    'avif',
    'bmp',
    'dng',
    'svg',
  ]),
  video('Videos', Icons.movie_outlined, 'video/*', ['mp4', 'mkv', 'webm', 'mov', 'avi', '3gp', 'm4v', 'ts']),
  audio('Audio', Icons.audiotrack, 'audio/*', [
    'mp3',
    'm4a',
    'ogg',
    'opus',
    'flac',
    'wav',
    'aac',
    'mid',
    'amr',
  ]),
  document('Documents', Icons.description_outlined, '*/*', [
    'pdf',
    'txt',
    'md',
    'doc',
    'docx',
    'odt',
    'rtf',
    'xls',
    'xlsx',
    'ods',
    'csv',
    'ppt',
    'pptx',
    'odp',
    'epub',
    'html',
  ]),
  archive('Archives', Icons.folder_zip_outlined, '*/*', [
    'zip',
    'tar',
    'gz',
    'tgz',
    'bz2',
    'xz',
    '7z',
    'rar',
  ]),
  app('App installers', Icons.android, 'application/vnd.android.package-archive', ['apk']),
  other('Other', Icons.insert_drive_file_outlined, '*/*', []);

  new(this.label, this.icon, this._mime, this._extensions);

  factory of(String path) {
    final extension = _extensionOf(path);
    return values.firstWhere((kind) => kind._extensions.contains(extension), orElse: () => other);
  }

  final String label;
  final IconData icon;
  final String _mime;
  final List<String> _extensions;
}

const _exactMimes = {
  'pdf': 'application/pdf',
  'txt': 'text/plain',
  'md': 'text/plain',
  'csv': 'text/csv',
  'html': 'text/html',
  'epub': 'application/epub+zip',
  'doc': 'application/msword',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'odt': 'application/vnd.oasis.opendocument.text',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ods': 'application/vnd.oasis.opendocument.spreadsheet',
  'zip': 'application/zip',
};

String _extensionOf(String path) => p.extension(path).replaceFirst('.', '').toLowerCase();

/// The MIME type other apps are asked to open [path] with.
String mimeOf(String path) => _exactMimes[_extensionOf(path)] ?? FileKind.of(path)._mime;

/// One file or folder as last read from the disk.
class FileEntry {
  const new({required this.path, required this.isFolder, required this.size, required this.modified});

  final String path;
  final bool isFolder;
  final int size;
  final DateTime modified;

  String get name => p.basename(path);
  bool get isHidden => name.startsWith('.');
  FileKind get kind => FileKind.of(path);
}

enum SortBy {
  name('Name'),
  date('Date'),
  size('Size');

  new(this.label);

  final String label;
}

/// Folders first, then by [by]; equal entries fall back to their names.
List<FileEntry> sortEntries(List<FileEntry> entries, SortBy by, {required bool ascending}) {
  int compare(FileEntry a, FileEntry b) {
    if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
    final order = switch (by) {
      SortBy.name => 0,
      SortBy.date => a.modified.compareTo(b.modified),
      SortBy.size => a.size.compareTo(b.size),
    };
    final decided = order != 0 ? order : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return ascending ? decided : -decided;
  }

  return [...entries]..sort(compare);
}
