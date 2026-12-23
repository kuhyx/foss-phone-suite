import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/app/media_view.dart';
import 'package:suite_camera/core/camera_model.dart';

/// Another app asked for this shot: keep it or take it again.
class ReviewView extends StatelessWidget {
  const new({required this.model, super.key});

  final CameraModel model;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: MediaView(device: model.device, item: model.review!),
      ),
      Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Wrap(
          spacing: AppSpacing.md,
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              onPressed: () => unawaited(model.cancelCapture()),
              child: const Text('Cancel'),
            ),
            OutlinedButton(
              onPressed: () => unawaited(model.retake()),
              child: const Text('Retake'),
            ),
            FilledButton(
              onPressed: () => unawaited(model.accept()),
              child: const Text('Use'),
            ),
          ],
        ),
      ),
    ],
  );
}
