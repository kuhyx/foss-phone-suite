import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:suite_camera/core/device.dart';
import 'package:suite_camera/core/preview_geometry.dart';
import 'package:suite_camera/core/settings.dart';
import 'package:suite_camera/core/types.dart';

/// Room that has to be left before a shot or a recording starts.
const int _minFreeBytes = 100 * 1024 * 1024;

const String _storageFull = 'Storage is full. Free some space and try again.';

typedef Notice = void Function(String text, {required bool error});

/// Everything the camera screen shows and does.
class CameraModel extends ChangeNotifier {
  new(this.device, {this._now = DateTime.now});

  final CameraDevice device;
  final DateTime Function() _now;
  Notice? onNotice;

  LaunchKind launch = LaunchKind.normal;
  Settings settings = const Settings();
  CaptureMode mode = CaptureMode.photo;
  Facing facing = Facing.back;
  PhotoEffect effect = PhotoEffect.none;

  /// The camera permission was refused.
  bool denied = false;

  /// Why there is no picture, or null.
  String? failure;
  CameraInfo? info;
  PreviewGeometry? geometry;
  double zoom = 1;
  int exposure = 0;
  Offset? focusPoint;
  bool torch = false;

  /// Seconds left on the timer, or null.
  int? countdown;
  bool busy = false;
  bool recording = false;
  bool pausedRecording = false;
  Duration elapsed = Duration.zero;
  String? qr;
  String? _dismissedQr;
  MediaItem? latest;

  /// A shot waiting to be accepted by the app that asked for it.
  MediaItem? review;

  /// Counts saved photos, so the screen can blink once for each.
  int shots = 0;

  final _session = <MediaItem>[];
  StreamSubscription<DeviceEvent>? _events;
  Timer? _timer;
  bool _disposed = false;

  bool get secure => launch == LaunchKind.secure;

  bool get forResult =>
      launch == LaunchKind.imageCapture || launch == LaunchKind.videoCapture;

  /// The zoom buttons this camera can offer.
  List<double> get zoomSteps {
    final info = this.info;
    if (info == null) return const [];
    return [if (info.minZoom < 1) info.minZoom, 1, if (info.maxZoom >= 2) 2];
  }

  Future<void> start() async {
    _events = device.events.listen(_onEvent);
    launch = await device.launchKind();
    mode = _modeFor(launch);
    settings = Settings.decode(await device.loadSettings());
    if (settings.location) {
      final allowed = await device.granted(AppPermission.location);
      settings = settings.copyWith(location: allowed);
      if (allowed) await device.setLocation(enabled: true);
    }
    denied = !await device.request(AppPermission.camera);
    if (!denied) await _bind();
    if (!secure && !forResult) await _refreshLatest();
    _notify();
  }

  static CaptureMode _modeFor(LaunchKind kind) =>
      kind == LaunchKind.video || kind == LaunchKind.videoCapture
      ? CaptureMode.video
      : CaptureMode.photo;

  Future<void> _refreshLatest() async {
    final items = await device.listMedia();
    latest = items.isEmpty ? null : items.first;
  }

  Future<void> _bind() async {
    try {
      info = await device.bind(
        BindConfig(
          mode: mode,
          facing: facing,
          aspect: settings.aspect,
          quality: settings.quality,
          fps: settings.fps,
          effect: effect,
          flash: settings.flash,
          scanQr:
              mode == CaptureMode.photo &&
              effect == PhotoEffect.none &&
              !forResult,
        ),
      );
      failure = null;
    } on NoCameraException {
      info = null;
      failure = 'No camera found on this device.';
    } on Object {
      info = null;
      failure =
          'The camera could not start. Close other camera apps and retry.';
    }
    zoom = 1;
    exposure = 0;
    focusPoint = null;
    torch = false;
    qr = null;
    _notify();
  }

  Future<void> retry() => _bind();

  Future<void> askAgain() async {
    if (await device.request(AppPermission.camera)) {
      denied = false;
      await _bind();
    } else {
      // Android stops showing the dialog after a refusal.
      await device.openAppSettings();
    }
  }

  /// The app is on screen again, possibly back from the system settings.
  Future<void> resumed() async {
    if (!denied || !await device.granted(AppPermission.camera)) return;
    denied = false;
    await _bind();
  }

  void paused() => _cancelCountdown();

  void _onEvent(DeviceEvent event) {
    switch (event) {
      case PreviewChanged():
        geometry = event.geometry;
      case QrSeen():
        if (event.text == _dismissedQr || mode != CaptureMode.photo) return;
        _dismissedQr = null;
        qr = event.text;
      case ShutterKey():
        unawaited(shutter());
      case RecordingProgress():
        elapsed = event.elapsed;
        pausedRecording = event.paused;
      case RecordingFinished():
        _finished(event);
      case CameraStateChanged():
        failure = switch (event.problem) {
          null => null,
          CameraProblem.inUse => 'The camera is in use by another app.',
          CameraProblem.disabled => 'The camera is turned off on this phone.',
          CameraProblem.failed => 'The camera stopped. Retry to open it.',
        };
      case Relaunched():
        unawaited(_relaunched(event.kind));
    }
    _notify();
  }

  Future<void> _relaunched(LaunchKind kind) async {
    final served = forResult;
    launch = kind;
    // The app that asked for this shot no longer waits for it.
    await retake();
    await setMode(_modeFor(kind));
    if (!served || forResult || recording || denied) return;
    await _refreshLatest();
    // Codes are only looked for when no other app is served.
    await _bind();
  }

  void _finished(RecordingFinished event) {
    recording = false;
    pausedRecording = false;
    elapsed = Duration.zero;
    final item = event.item;
    switch (event.problem) {
      case null:
        break;
      case RecordingProblem.storageFull:
        _tell('Storage is full. The recording was stopped.', error: true);
      case RecordingProblem.interrupted when item != null:
        _tell('Recording stopped. What was filmed was saved.');
      case RecordingProblem.interrupted || RecordingProblem.failed:
        _tell('Recording failed. Try again.', error: true);
    }
    if (item != null) _keep(item);
  }

  void _keep(MediaItem item) {
    if (forResult) {
      review = item;
      unawaited(device.setShutterKeys(enabled: false));
    } else {
      latest = item;
      _session.insert(0, item);
    }
  }

  /// Takes a photo, or starts and stops a recording.
  Future<void> shutter() async {
    if (denied || info == null || review != null) return;
    if (countdown != null) return _cancelCountdown();
    if (recording) return await device.stopRecording();
    if (busy) return;
    if (settings.timer == 0) return await _capture();
    countdown = settings.timer;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      countdown = countdown! - 1;
      if (countdown == 0) {
        _cancelCountdown();
        unawaited(_capture());
      }
      _notify();
    });
    _notify();
  }

  void _cancelCountdown() {
    _timer?.cancel();
    _timer = null;
    countdown = null;
    _notify();
  }

  String _name(String prefix, String extension) {
    final t = _now();
    String pad(int value, [int width = 2]) =>
        value.toString().padLeft(width, '0');
    return '${prefix}_${t.year}${pad(t.month)}${pad(t.day)}_'
        '${pad(t.hour)}${pad(t.minute)}${pad(t.second)}_'
        '${pad(t.millisecond, 3)}.$extension';
  }

  Future<void> _capture() async {
    busy = true;
    _notify();
    try {
      if (await device.freeBytes() < _minFreeBytes) {
        _tell(_storageFull, error: true);
      } else if (mode == CaptureMode.photo) {
        await _takePhoto();
      } else {
        await _record();
      }
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> _takePhoto() async {
    try {
      final saved = device.takePhoto(_name('IMG', 'jpg'), review: forResult);
      // The blink marks the shot; saving can take a second longer.
      shots++;
      _notify();
      _keep(await saved);
    } on Object {
      _tell('The photo was not saved. Try again.', error: true);
    }
  }

  Future<void> _record() async {
    final audio = await device.request(AppPermission.microphone);
    if (!audio) {
      _tell('No microphone access: recording without sound.');
    }
    try {
      recording = true;
      elapsed = Duration.zero;
      await device.startRecording(
        _name('VID', 'mp4'),
        review: forResult,
        audio: audio,
      );
    } on Object {
      recording = false;
      _tell('Recording could not start. Try again.', error: true);
    }
  }

  void togglePause() => unawaited(
    pausedRecording ? device.resumeRecording() : device.pauseRecording(),
  );

  Future<void> setMode(CaptureMode value) async {
    if (value == mode || recording || denied) return;
    _cancelCountdown();
    mode = value;
    effect = PhotoEffect.none;
    await _bind();
  }

  Future<void> switchFacing() async {
    if (recording) return;
    _cancelCountdown();
    facing = facing == Facing.back ? Facing.front : Facing.back;
    effect = PhotoEffect.none;
    await _bind();
  }

  Future<void> setEffect(PhotoEffect value) async {
    effect = value;
    await _bind();
  }

  void _save(Settings value) {
    settings = value;
    unawaited(device.saveSettings(value.encode()));
    _notify();
  }

  void cycleFlash() {
    final next =
        FlashMode.values[(settings.flash.index + 1) % FlashMode.values.length];
    _save(settings.copyWith(flash: next));
    unawaited(device.setFlash(next));
  }

  void cycleTimer() => _save(
    settings.copyWith(
      timer: switch (settings.timer) {
        0 => 3,
        3 => 10,
        _ => 0,
      },
    ),
  );

  void toggleGrid() => _save(settings.copyWith(grid: !settings.grid));

  Future<void> setAspect(PhotoAspect value) async {
    _save(settings.copyWith(aspect: value));
    await _bind();
  }

  Future<void> setQuality(VideoQuality value) async {
    _save(settings.copyWith(quality: value));
    await _bind();
  }

  Future<void> setFrameRate(int value) async {
    _save(settings.copyWith(fps: value));
    await _bind();
  }

  Future<void> toggleLocation() async {
    final on = !settings.location;
    if (on && !await device.request(AppPermission.location)) {
      _tell('Location access was refused. Allow it in Android settings.');
      return;
    }
    await device.setLocation(enabled: on);
    _save(settings.copyWith(location: on));
  }

  void toggleTorch() {
    torch = !torch;
    unawaited(device.setTorch(on: torch));
    _notify();
  }

  void zoomTo(double ratio) {
    final info = this.info;
    if (info == null) return;
    zoom = ratio.clamp(info.minZoom, info.maxZoom);
    unawaited(device.setZoom(zoom));
    _notify();
  }

  /// [tap] is relative to the shown picture, 0..1 on each side.
  void tapFocus(Offset tap) {
    final geometry = this.geometry;
    if (geometry == null) return;
    focusPoint = tap;
    unawaited(device.focus(geometry.toBuffer(tap)));
    _notify();
  }

  void setExposure(int index) {
    final info = this.info;
    if (info == null) return;
    final next = index.clamp(info.minExposure, info.maxExposure);
    if (next == exposure) return;
    exposure = next;
    unawaited(device.setExposure(next));
    _notify();
  }

  void dismissQr() {
    _dismissedQr = qr;
    qr = null;
    _notify();
  }

  /// Whether the code is something another app could open.
  bool get qrOpens =>
      !secure &&
      const {
        'http',
        'https',
        'mailto',
        'tel',
        'sms',
        'smsto',
        'geo',
      }.contains(Uri.tryParse(qr ?? '')?.scheme.toLowerCase());

  Future<void> openQr() async {
    final text = qr;
    if (text == null) return;
    if (!await device.openLink(text)) _tell('No app can open this.');
  }

  /// What the viewer may show: from the lock screen, this session only.
  Future<List<MediaItem>> gallery() async =>
      secure ? List.of(_session) : await device.listMedia();

  Future<bool> delete(MediaItem item) async {
    if (!await device.delete(item.uri)) return false;
    _session.removeWhere((shot) => shot.uri == item.uri);
    if (latest?.uri == item.uri) {
      final rest = await gallery();
      latest = rest.where((shot) => shot.uri != item.uri).firstOrNull;
    }
    _notify();
    return true;
  }

  Future<void> accept() => device.finishCapture(review);

  Future<void> retake() async {
    final shot = review;
    if (shot == null) return;
    await device.discard(shot.uri);
    review = null;
    unawaited(device.setShutterKeys(enabled: true));
    _notify();
  }

  Future<void> cancelCapture() async {
    final shot = review;
    if (shot != null) await device.discard(shot.uri);
    await device.finishCapture(null);
  }

  void _tell(String text, {bool error = false}) =>
      onNotice?.call(text, error: error);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_events?.cancel());
    super.dispose();
  }
}
