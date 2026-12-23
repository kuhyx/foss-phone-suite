# Phone

Calls and contacts in one app. Needs Android 12 or newer.

## What it does

- **Calls:** log grouped by number and day, dial pad that also searches your contacts, voicemail on
  a long press of 1, a choice of SIM where there are two.
- **Call screen:** answer, decline, mute, speaker or Bluetooth, keypad, hold, a second call, swap
  and merge.
- **Contacts:** every account on the phone, favourites, photos, search that finds "Łódź" when you
  type "lodz". Import, export and share as vCard. Blocked numbers.

An edit changes only the fields you changed; what the app does not show stays as it was.

## Make it your phone app

Android gives calls to one app at a time. Until you pick this one, its call screen stays unused and
the log and contacts work as usual. Tap "Set as default" in the app, or use the phone's
Settings > Apps > Default apps > Phone app. You can switch back there at any time.

Emergency numbers are never blocked, changed or held back.

## How it is built

Kotlin passes Android's calls, contacts and call log through a channel (`suite_phone/android`); the
decisions are in Dart, in `lib/`. The coverage check counts only Dart, so the Kotlin in
`android/app/src/main/kotlin` is checked by hand on an emulator.

`../tool/check.sh phone` runs every check.
