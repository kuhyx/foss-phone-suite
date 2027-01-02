import 'dart:async';
import 'dart:math' as math;

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/app/format.dart';
import 'package:suite_camera/core/camera_model.dart';
import 'package:suite_camera/core/preview_geometry.dart';
import 'package:suite_camera/core/types.dart';

/// The viewfinder and everything drawn over it.
class PreviewView extends StatefulWidget {
  const new({required this.model, super.key});

  final CameraModel model;

  @override
  State<PreviewView> createState() => _PreviewViewState();
}

class _PreviewViewState extends State<PreviewView> {
  double _zoomAtPinch = 1;

  CameraModel get model => widget.model;

  @override
  Widget build(BuildContext context) {
    if (model.denied) {
      return _Problem(
        icon: Icons.no_photography,
        title: 'Camera',
        message: '',
        action: 'Allow',
        onAction: model.askAgain,
      );
    }
    final failure = model.failure;
    if (failure != null) {
      return _Problem(
        icon: Icons.videocam_off,
        title: 'Failed',
        message: failure,
        action: 'Retry',
        onAction: model.retry,
      );
    }
    final info = model.info;
    final geometry = model.geometry;
    if (info == null || geometry == null) {
      return const Center(child: AppProgress());
    }
    return Center(
      child: AspectRatio(
        aspectRatio: geometry.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _viewfinder(info.textureId, geometry),
            if (model.settings.grid) const IgnorePointer(child: _Grid()),
            if (model.shots > 0) _Blink(key: ValueKey(model.shots)),
            if (model.countdown != null)
              IgnorePointer(
                child: Center(
                  child: Text(
                    '${model.countdown}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 96,
                      shadows: [Shadow(blurRadius: AppSpacing.sm)],
                    ),
                  ),
                ),
              ),
            if (model.recording) _elapsed(),
            Align(alignment: Alignment.bottomCenter, child: _overlay(info)),
          ],
        ),
      ),
    );
  }

  Widget _viewfinder(int textureId, PreviewGeometry geometry) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      // A screen reader's tap and a key have no position.
      void middle() => model.tapFocus(const Offset(0.5, 0.5));
      // AppTap gives the keyboard its way in, and the ring.
      return AppTap(
        label: 'Focus in the middle',
        onTap: middle,
        child: GestureDetector(
          key: const Key('viewfinder'),
          excludeFromSemantics: true,
          onTapUp: (details) => model.tapFocus(
            Offset(
              details.localPosition.dx / size.width,
              details.localPosition.dy / size.height,
            ),
          ),
          onScaleStart: (_) => _zoomAtPinch = model.zoom,
          onScaleUpdate: (details) {
            if (details.pointerCount > 1) {
              model.zoomTo(_zoomAtPinch * details.scale);
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRect(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox.fromSize(
                    size: geometry.shownBuffer,
                    child: Transform.flip(
                      flipX: geometry.mirror,
                      child: RotatedBox(
                        quarterTurns: geometry.quarterTurns,
                        child: SizedBox.fromSize(
                          size: geometry.textureSize,
                          child: Texture(textureId: textureId),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (model.focusPoint case final point?)
                Positioned(
                  left: point.dx * size.width - AppSpacing.lg,
                  top: point.dy * size.height - AppSpacing.lg,
                  child: Icon(
                    Icons.center_focus_weak,
                    color: Theme.of(context).colorScheme.primary,
                    size: AppSpacing.lg * 2,
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _elapsed() => Align(
    alignment: Alignment.topCenter,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.sm,
          children: [
            Builder(
              builder: (context) => Icon(
                model.pausedRecording ? Icons.pause : Icons.fiber_manual_record,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
            Text(clock(model.elapsed)),
          ],
        ),
      ),
    ),
  );

  Widget _overlay(CameraInfo info) {
    final exposing =
        model.focusPoint != null && info.maxExposure > info.minExposure;
    return SingleChildScrollView(
      reverse: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (model.qr != null) _qrCard(),
          if (exposing) _exposure(info),
          if (model.zoomSteps.length > 1) _zoomButtons(),
        ],
      ),
    );
  }

  Widget _exposure(CameraInfo info) {
    final stops = model.exposure * info.exposureStep;
    final label = '${stops > 0 ? '+' : ''}${stops.toStringAsFixed(1)} EV';
    return Row(
      children: [
        const Padding(
          padding: EdgeInsets.only(left: AppSpacing.md),
          child: Icon(Icons.exposure, color: Colors.white),
        ),
        Expanded(
          child: Slider(
            label: label,
            semanticFormatterCallback: (_) => 'Exposure $label',
            min: info.minExposure.toDouble(),
            max: info.maxExposure.toDouble(),
            divisions: math.max(1, info.maxExposure - info.minExposure),
            value: model.exposure.toDouble(),
            onChanged: (value) => model.setExposure(value.round()),
          ),
        ),
      ],
    );
  }

  Widget _zoomButtons() {
    final steps = model.zoomSteps;
    // The button at or below the current zoom shows the live figure. The first
    // one is the smallest zoom there is, so one always matches.
    final active = steps.lastWhere((step) => model.zoom >= step - 0.001);
    String text(double ratio) =>
        '${ratio.toStringAsFixed(1).replaceAll('.0', '')}×';
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.sm,
        alignment: WrapAlignment.center,
        children: [
          for (final step in steps)
            // The one in use is gold; the rest bring their own fill.
            if (step == active)
              FilledButton(
                onPressed: () => model.zoomTo(step),
                child: Text(text(model.zoom)),
              )
            else
              OutlinedButton(
                onPressed: () => model.zoomTo(step),
                child: Text(text(step)),
              ),
        ],
      ),
    );
  }

  Widget _qrCard() => AppCard(
    margin: const EdgeInsets.all(AppSpacing.sm),
    padding: const EdgeInsets.all(AppSpacing.sm),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(model.qr!, maxLines: 4, overflow: TextOverflow.ellipsis),
        Wrap(
          alignment: WrapAlignment.end,
          children: [
            if (model.qrOpens)
              TextButton(
                onPressed: () => unawaited(model.openQr()),
                child: const Text('Open'),
              ),
            TextButton(
              onPressed: () {
                unawaited(Clipboard.setData(ClipboardData(text: model.qr!)));
                showToast(context, 'Copied');
              },
              child: const Text('Copy'),
            ),
            TextButton(
              onPressed: model.dismissQr,
              child: const Text('Dismiss'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Problem extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String action;
  final Future<void> Function() onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        children: [
          EmptyState(icon: icon, title: title, message: message),
          FilledButton(
            onPressed: () => unawaited(onAction()),
            child: Text(action),
          ),
        ],
      ),
    ),
  );
}

/// A short dip to black that says the photo was taken.
class _Blink extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: 0),
      duration: const Duration(milliseconds: 250),
      builder: (context, opacity, _) =>
          ColoredBox(color: Colors.black.withValues(alpha: opacity)),
    ),
  );
}

/// Lines that split the picture in thirds.
class _Grid extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      for (final at in const [-1 / 3, 1 / 3]) ...[
        Align(
          alignment: Alignment(at, 0),
          child: const VerticalDivider(
            width: 1,
            thickness: 1,
            color: Colors.white54,
          ),
        ),
        Align(
          alignment: Alignment(0, at),
          child: const Divider(height: 1, thickness: 1, color: Colors.white54),
        ),
      ],
    ],
  );
}
