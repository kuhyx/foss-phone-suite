# Phone

Calls, contacts and text messages in one app. Needs Android 12 or newer.

## What it does

- **Calls:** log grouped by number and day, dial pad that also searches your contacts, voicemail on
  a long press of 1, a choice of SIM where there are two.
- **Call screen:** answer, decline, mute, speaker or Bluetooth, keypad, hold, a second call, swap
  and merge.
- **Messages:** SMS and MMS, groups, pictures and files, drafts, search, answers from the
  notification, one-time codes to copy, decline a call with a message.
- **Contacts:** every account on the phone, favourites, photos, search that finds "Łódź" when you
  type "lodz". Import, export and share as vCard. Blocked numbers.

An edit changes only the fields you changed; what the app does not show stays as it was.

## Make it your phone app

Android gives calls to one app at a time. Until you pick this one, its call screen stays unused and
the log and contacts work as usual. Tap "Set as default" in the app, or use the phone's
Settings > Apps > Default apps > Phone app. You can switch back there at any time.

Messages work the same way: the "Messages" tab asks to become the SMS app before it can send.

Emergency numbers are never blocked, changed or held back.

## What it cannot do

RCS chats, the ones in Google Messages with typing indicators and read receipts, do not reach this
app: Android gives other apps only SMS and MMS. Turn RCS off in Google Messages before you make this
your SMS app, so that people's messages come as SMS.

## How it is built

Kotlin passes Android's calls, contacts and call log through one channel (`suite_phone/android`) and
messages through another (`suite_phone/sms`); the decisions are in Dart, in `lib/`. The coverage check
counts only Dart, so the Kotlin in `android/app/src/main/kotlin` is checked by hand on an emulator.

`../tool/check.sh phone` runs every check.
