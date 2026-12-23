import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/core/camera_model.dart';
import 'package:suite_camera/core/types.dart';

/// The settings strip: along the top, or down the side in landscape.
class TopControls extends StatelessWidget {
  const new({required this.model, required this.vertical, super.key});

  final CameraModel model;
  final bool vertical;

  Widget _toggle(
    IconData icon,
    String tooltip,
    VoidCallback? onPressed, {
    bool on = false,
  }) => IconButton(
    icon: Icon(icon, color: on ? AppPalette.accent : Colors.white),
    tooltip: tooltip,
    onPressed: onPressed,
  );

  Widget _menu<T>({
    required String tooltip,
    required T value,
    required List<T> values,
    required String Function(T) label,
    required Future<void> Function(T) onSelected,
  }) => PopupMenuButton<T>(
    tooltip: tooltip,
    initialValue: value,
    enabled: !model.recording,
    onSelected: (picked) => unawaited(onSelected(picked)),
    itemBuilder: (_) => [
      for (final option in values)
        PopupMenuItem(value: option, child: Text(label(option))),
    ],
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            label(value),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ),
    ),
  );

  List<Widget> _items() {
    final info = model.info;
    if (info == null) return const [];
    final settings = model.settings;
    final photo = model.mode == CaptureMode.photo;
    return [
      if (photo && info.hasFlash)
        _toggle(
          switch (settings.flash) {
            FlashMode.auto => Icons.flash_auto,
            FlashMode.on => Icons.flash_on,
            FlashMode.off => Icons.flash_off,
          },
          'Flash: ${settings.flash.name}',
          model.cycleFlash,
        ),
      if (!photo && info.hasFlash)
        _toggle(
          model.torch ? Icons.flashlight_on : Icons.flashlight_off,
          'Torch: ${model.torch ? 'on' : 'off'}',
          model.toggleTorch,
          on: model.torch,
        ),
      _toggle(
        switch (settings.timer) {
          3 => Icons.timer_3,
          10 => Icons.timer_10,
          _ => Icons.timer_off_outlined,
        },
        'Timer: ${settings.timer == 0 ? 'off' : '${settings.timer} s'}',
        model.cycleTimer,
        on: settings.timer != 0,
      ),
      _toggle(
        Icons.grid_3x3,
        'Grid: ${settings.grid ? 'on' : 'off'}',
        model.toggleGrid,
        on: settings.grid,
      ),
      _toggle(
        settings.location ? Icons.location_on : Icons.location_off,
        'Save location: ${settings.location ? 'on' : 'off'}',
        () => unawaited(model.toggleLocation()),
        on: settings.location,
      ),
      if (photo)
        _menu(
          tooltip: 'Aspect ratio',
          value: settings.aspect,
          values: PhotoAspect.values,
          label: (aspect) => aspect.label,
          onSelected: model.setAspect,
        ),
      if (photo && info.effects.isNotEmpty)
        _menu(
          tooltip: 'Effect',
          value: model.effect,
          values: [PhotoEffect.none, ...info.effects],
          label: (effect) => effect.label,
          onSelected: model.setEffect,
        ),
      if (!photo && info.qualities.isNotEmpty)
        _menu(
          tooltip: 'Video quality',
          // The saved choice may be one this lens cannot do.
          value: info.qualities.contains(settings.quality)
              ? settings.quality
              : info.qualities.first,
          values: info.qualities,
          label: (quality) => quality.label,
          onSelected: model.setQuality,
        ),
      if (!photo && info.frameRates.length > 1)
        _menu(
          tooltip: 'Frame rate',
          value: info.frameRates.contains(settings.fps) ? settings.fps : 30,
          values: info.frameRates,
          label: (fps) => '$fps fps',
          onSelected: model.setFrameRate,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => vertical
      ? SingleChildScrollView(child: Column(children: _items()))
      : Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: _items(),
        );
}
