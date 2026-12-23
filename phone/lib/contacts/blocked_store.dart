import 'package:suite_phone/app/android.dart';

const blockedAuthority = 'com.android.blockednumber';
const blockedUri = 'content://$blockedAuthority/blocked';

/// Android's own block list; only the default phone app may use it.
class BlockedStore {
  const new(this._android);

  final Android _android;

  Future<Map<int, String>> all() async => {
    for (final row in await _android.query(blockedUri))
      int.parse('${row['_id']}'): '${row['original_number']}',
  };

  Future<void> block(String number) => _android.batch(blockedAuthority, [
    Op.insert(blockedUri, {'original_number': number.trim()}),
  ]);

  Future<void> unblock(int id) =>
      _android.batch(blockedAuthority, [Op.delete('$blockedUri/$id')]);
}
