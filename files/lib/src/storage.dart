import 'package:flutter/services.dart';

/// Built-in storage, an SD card or a USB drive.
class Volume {
  const new({required this.path, required this.label, required this.total, required this.free});

  final String path;
  final String label;
  final int total;
  final int free;

  int get used => total - free;
}

/// Asks Android which volumes are mounted.
class Storage {
  const new();

  static const channel = MethodChannel('kuhy_files/storage');

  Future<List<Volume>> volumes() async => [
    for (final raw
        in await channel.invokeListMethod<Map<Object?, Object?>>('volumes') ??
            const <Map<Object?, Object?>>[])
      Volume(
        path: raw['path']! as String,
        label: raw['label']! as String,
        total: raw['total']! as int,
        free: raw['free']! as int,
      ),
  ];
}
