# Camera

Takes photos and videos and reads QR codes. Needs Android 11 or newer.

## What it does

- **Photos:** tap to focus, exposure slider, pinch or button zoom, flash, 3 or 10 second timer,
  grid, 4:3, 16:9 or square. The volume keys work as the shutter. Night, HDR and other effects show
  up only where the phone offers them to other apps.
- **Videos:** pause and resume, light, zoom while recording, choice of quality and frame rate.
- **QR codes:** shows what the code says and lets you copy or open it. It never opens one by itself.
- **Viewer:** the last-shot button opens your shots, to swipe, zoom, play, share or delete.
- **Lock screen:** opened from there, it shows only the shots taken since.

Photos and videos are saved to `DCIM/Camera`, where every gallery finds them. The place is saved in
them only if you switch that on. The app has no internet permission.

## What it cannot do

Since Android 11, an app that asks for "a photo" gets the camera the phone came with, whichever
camera you prefer. So this one opens from its icon or the lock screen, not from inside most apps.

## How it is built

A thin Kotlin channel over CameraX, not the `camera` plugin: the plugin has no effects, no choice of
frame rate, and no way to answer another app's request for a photo. The decisions are in Dart, in
`lib/core/camera_model.dart`. The coverage check counts only Dart, so the Kotlin in
`android/app/src/main/kotlin` is checked by hand on an emulator.

`../tool/check.sh camera` runs every check.
