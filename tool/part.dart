import 'dart:io';

/// The part of an app that is checked, one of those in its `parts.txt`; the whole app without a name.
class Part {
  Part(this._name) {
    if (_name.isEmpty) return;
    for (final line in File('parts.txt').readAsLinesSync()) {
      if (line.isEmpty || line.startsWith('#')) continue;
      final [name, ...beginnings] = line.split(' ');
      _parts[name] = beginnings;
    }
    if (!_parts.containsKey(_name)) throw ArgumentError('parts.txt has no part $_name');
  }

  final String _name;
  final _parts = <String, List<String>>{};

  bool has(String path) => _name.isEmpty || _of(path.substring(path.indexOf('/') + 1)) == _name;

  String _of(String path) =>
      _parts.keys.firstWhere((name) => _parts[name]!.any(path.startsWith), orElse: () => _parts.keys.last);
}
