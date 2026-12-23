import 'package:flutter/foundation.dart';

enum CaptureMode { photo, video }

enum Facing { back, front }

enum FlashMode { auto, on, off }

enum PhotoAspect {
  fourThree('4:3'),
  sixteenNine('16:9'),
  square('1:1');

  new(this.label);
  final String label;
}

enum VideoQuality {
  uhd('4K'),
  fhd('1080p'),
  hd('720p'),
  sd('480p');

  new(this.label);
  final String label;
}

/// A CameraX extension, offered only where the phone has it.
enum PhotoEffect {
  none('Normal'),
  night('Night'),
  hdr('HDR');

  new(this.label);
  final String label;
}

enum AppPermission { camera, microphone, location }

/// Why the app was opened.
enum LaunchKind { normal, video, secure, imageCapture, videoCapture }

@immutable
class BindConfig {
  const new({
    required this.mode,
    required this.facing,
    required this.aspect,
    required this.quality,
    required this.fps,
    required this.effect,
    required this.flash,
    required this.scanQr,
  });

  final CaptureMode mode;
  final Facing facing;
  final PhotoAspect aspect;
  final VideoQuality quality;
  final int fps;
  final PhotoEffect effect;
  final FlashMode flash;
  final bool scanQr;
}

/// What the bound camera can do.
@immutable
class CameraInfo {
  const new({
    required this.textureId,
    this.minZoom = 1,
    this.maxZoom = 1,
    this.hasFlash = false,
    this.minExposure = 0,
    this.maxExposure = 0,
    this.exposureStep = 0,
    this.canSwitch = false,
    this.qualities = const [],
    this.frameRates = const [30],
    this.effects = const [],
  });

  final int textureId;
  final double minZoom;
  final double maxZoom;
  final bool hasFlash;
  final int minExposure;
  final int maxExposure;
  final double exposureStep;
  final bool canSwitch;
  final List<VideoQuality> qualities;
  final List<int> frameRates;
  final List<PhotoEffect> effects;
}

/// A photo or video: in MediaStore (content:) or waiting for review (file:).
@immutable
class MediaItem {
  const new({required this.uri, required this.name, required this.isVideo});

  final String uri;
  final String name;
  final bool isVideo;
}

@immutable
class MediaDetails {
  const new({
    required this.width,
    required this.height,
    required this.bytes,
    required this.takenAt,
    this.duration,
    this.hasLocation = false,
  });

  final int width;
  final int height;
  final int bytes;
  final DateTime takenAt;
  final Duration? duration;
  final bool hasLocation;
}
