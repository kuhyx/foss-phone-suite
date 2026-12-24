/// The part of an app that is checked: `sms` is that folder of `lib` and `test`, `-sms` is all but it.
class Part {
  Part(String? name) : _without = name?.startsWith('-') ?? false, _folder = name?.replaceFirst('-', '') ?? '';

  final bool _without;
  final String _folder;

  bool has(String path) => _folder.isEmpty || (path.split('/')[1] == _folder) != _without;
}
