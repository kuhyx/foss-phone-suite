import 'dart:io';
import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:kuhy_recorder/main.dart' as app;
import 'package:kuhy_recorder/src/recorder_channel.dart';
import 'package:kuhy_recorder/src/site/site_folder.dart';
import 'package:path/path.dart' as p;
import 'package:suite_site/suite_site.dart';
import 'package:web/web.dart' as web;

import 'loudspeaker.dart';
import 'microphone.dart';
import 'shelf.dart';

/// The recorder for https://kuhy.duckdns.org/apps: the recordings stay in the visitor's browser.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final shelf = Shelf();
  final folder = SiteFolder<web.Blob>(shelf.keep);
  IOOverrides.global = folder;
  late final Microphone microphone;
  late final Loudspeaker loudspeaker;
  microphone = Microphone(folder, sendEvents(RecorderChannel.recordEvents, () => microphone.state()));
  loudspeaker = Loudspeaker(sendEvents(RecorderChannel.playEvents, () => loudspeaker.state));
  answerSystemCalls(share: (paths) => _hand([for (final path in paths) (path, folder.sounds[path]!.sound)]));
  answerCalls(RecorderChannel.methods, (method, arguments) async {
    switch (method) {
      case 'start':
        loudspeaker.pause();
        await microphone.start(arguments['bitRate']! as int);
      case 'pause':
        microphone.pause();
      case 'resume':
        microphone.resume();
      case 'stop':
        microphone.stop(keep: true);
      case 'discard':
        microphone.stop(keep: false);
      case 'list':
        // Another tab may have changed something.
        folder.sounds = await shelf.read();
        return folder.list();
      case 'open':
        final path = arguments['path']! as String;
        await loudspeaker.open(path, folder.sounds[path]);
      case 'play':
        await loudspeaker.play();
      case 'pausePlayer':
        loudspeaker.pause();
      case 'seek':
        loudspeaker.seek(arguments['positionMs']! as int);
      case 'speed':
        loudspeaker.setSpeed(arguments['speed']! as double);
      case 'close':
        loudspeaker.close();
    }
    return null;
  });
  await app.main();
}

/// Hands the sounds to another app where the browser can, else saves them to the visitor's downloads.
Future<void> _hand(List<(String, web.Blob)> sounds) async {
  final files = [
    for (final (path, sound) in sounds)
      web.File(
        [sound].toJS,
        '${p.basenameWithoutExtension(path)}.${_ending(sound.type)}',
        web.FilePropertyBag(type: sound.type),
      ),
  ];
  final data = web.ShareData(files: files.toJS);
  final navigator = web.window.navigator;
  // A computer has little to share with; there a download is what the visitor wants.
  final touch = web.window.matchMedia('(pointer: coarse)').matches;
  if (touch && navigator.canShare(data)) {
    try {
      await navigator.share(data).toDart;
    } on Object {
      // The visitor changed their mind.
    }
    return;
  }
  for (final file in files) {
    final link = web.HTMLAnchorElement()
      ..href = web.URL.createObjectURL(file)
      ..download = file.name
      ..click();
    // The download has the sound by then.
    Future<void>.delayed(const Duration(minutes: 1), () => web.URL.revokeObjectURL(link.href)).ignore();
  }
}

String _ending(String type) => switch (type) {
  'audio/mp4' => 'm4a',
  'audio/ogg' => 'ogg',
  _ => 'webm',
};
