import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:suite_camera/core/types.dart';

/// What is remembered between starts.
@immutable
class Settings {
  const new({
    this.flash = FlashMode.auto,
    this.timer = 0,
    this.grid = false,
    this.aspect = PhotoAspect.fourThree,
    this.quality = VideoQuality.fhd,
    this.fps = 30,
    this.location = false,
  });

  /// Falls back to the defaults for anything missing or unreadable.
  factory decode(String? json) {
    const defaults = Settings();
    if (json == null) return defaults;
    Object? raw;
    try {
      raw = jsonDecode(json);
    } on FormatException {
      return defaults;
    }
    if (raw is! Map) return defaults;
    T named<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.asNameMap()[name] ?? fallback;
    T typed<T>(Object? value, T fallback) => value is T ? value : fallback;
    return Settings(
      flash: named(FlashMode.values, raw['flash'], defaults.flash),
      timer: typed(raw['timer'], defaults.timer),
      grid: typed(raw['grid'], defaults.grid),
      aspect: named(PhotoAspect.values, raw['aspect'], defaults.aspect),
      quality: named(VideoQuality.values, raw['quality'], defaults.quality),
      fps: typed(raw['fps'], defaults.fps),
      location: typed(raw['location'], defaults.location),
    );
  }

  final FlashMode flash;

  /// Seconds before the shutter fires: 0, 3 or 10.
  final int timer;
  final bool grid;
  final PhotoAspect aspect;
  final VideoQuality quality;
  final int fps;
  final bool location;

  String encode() => jsonEncode({
    'flash': flash.name,
    'timer': timer,
    'grid': grid,
    'aspect': aspect.name,
    'quality': quality.name,
    'fps': fps,
    'location': location,
  });

  Settings copyWith({
    FlashMode? flash,
    int? timer,
    bool? grid,
    PhotoAspect? aspect,
    VideoQuality? quality,
    int? fps,
    bool? location,
  }) => Settings(
    flash: flash ?? this.flash,
    timer: timer ?? this.timer,
    grid: grid ?? this.grid,
    aspect: aspect ?? this.aspect,
    quality: quality ?? this.quality,
    fps: fps ?? this.fps,
    location: location ?? this.location,
  );
}
