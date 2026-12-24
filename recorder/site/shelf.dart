import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:kuhy_recorder/src/site/site_folder.dart';
import 'package:web/web.dart' as web;

/// The recordings on this browser's disk.
class Shelf {
  static const _sounds = 'sounds';

  late final Future<web.IDBDatabase> _database = _open();

  Future<web.IDBDatabase> _open() async {
    final request = web.window.indexedDB.open('recorder', 1);
    void create(web.Event _) => (request.result! as web.IDBDatabase).createObjectStore(_sounds);
    request.onupgradeneeded = create.toJS;
    return (await _answer(request))! as web.IDBDatabase;
  }

  Future<Map<String, SiteSound<web.Blob>>> read() async {
    final store = (await _database).transaction(_sounds.toJS).objectStore(_sounds);
    final [paths, values] = await Future.wait([_answer(store.getAllKeys()), _answer(store.getAll())]);
    final found = (values! as JSArray<JSObject>).toDart;
    return {
      for (final (index, path) in (paths! as JSArray<JSString>).toDart.indexed)
        path.toDart: _sound(found[index]),
    };
  }

  Future<void> keep(Map<String, SiteSound<web.Blob>?> changes) async {
    final transaction = (await _database).transaction(_sounds.toJS, 'readwrite');
    final store = transaction.objectStore(_sounds);
    for (final MapEntry(key: path, value: sound) in changes.entries) {
      if (sound == null) {
        store.delete(path.toJS);
      } else {
        final value = JSObject()
          ..['sound'] = sound.sound
          ..['durationMs'] = sound.duration.inMilliseconds.toJS
          ..['modifiedMs'] = sound.modified.millisecondsSinceEpoch.toJS;
        store.put(value, path.toJS);
      }
    }
    final done = Completer<void>();
    transaction
      ..oncomplete = ((web.Event _) => done.complete()).toJS
      ..onabort = ((web.Event _) => done.completeError(_problem(transaction.error))).toJS;
    await done.future;
  }

  SiteSound<web.Blob> _sound(JSObject value) {
    final sound = value['sound']! as web.Blob;
    int number(String key) => (value[key]! as JSNumber).toDartInt;
    return SiteSound(
      sound: sound,
      size: sound.size,
      duration: Duration(milliseconds: number('durationMs')),
      modified: DateTime.fromMillisecondsSinceEpoch(number('modifiedMs')),
    );
  }

  Future<JSAny?> _answer(web.IDBRequest request) {
    final answer = Completer<JSAny?>();
    request
      ..onsuccess = ((web.Event _) => answer.complete(request.result)).toJS
      ..onerror = ((web.Event _) => answer.completeError(_problem(request.error))).toJS;
    return answer.future;
  }

  Exception _problem(web.DOMException? error) => Exception(error?.message ?? 'The browser gave no reason');
}
