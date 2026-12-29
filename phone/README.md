# Phone

Calls, contacts and text messages in one app. Needs Android 12 or newer.

## What it does

- **Calls:** log grouped by number and day, dial pad that also searches your contacts, voicemail on
  a long press of 1, a choice of SIM where there are two.
- **Search:** the bar above the log finds calls and contacts by name or number, and calls a number
  you type.
- **Spam:** a list of its own for numbers you report or block, their neighbours (all but the last two
  digits the same), callers your network warns of, and strangers who call on several days without a
  talk. Each says why it is there, and "Not spam" takes it out.
- **Unknown spam callers:** off until you turn it on. While a stranger rings, Phone then looks the
  number up on [odebractelefon.pl](https://www.odebractelefon.pl), where people rate callers. If the
  number or most of those next to it are rated badly, it shows a warning; it still rings. The site
  sees the number and your IP address. Contacts and people you talked to are never looked up, nor
  are numbers from outside Poland.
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

## RCS chats

RCS chats are the ones in Google Messages with typing indicators and read receipts. Android gives
other apps only SMS and MMS, so there are two ways:

- **Without Google Messages:** make this your SMS app. Turn RCS off in Google Messages before, so that
  people's messages come as SMS.
- **With it:** leave Google Messages as the SMS app and link this app to it in Settings > RCS chats:
  sign in with the Google account that Google Messages uses, then tap the emoji you are shown there
  in Google Messages. From then on you read and write here, and Google Messages sends: as a chat
  where the other side has RCS, otherwise as SMS or MMS.

Know this before you link:

- **The app then keeps a login to your whole Google account**, not only to your messages, as Google
  has no smaller one for this. It goes only to Google, and lies in a folder that other apps cannot
  read and that Android leaves out of backups.
- "Unlink" deletes it from the phone. To end it at Google too, sign this device out at
  [Your devices](https://myaccount.google.com/device-activity).
- Google does not offer this to other apps. It can stop working at any time.

Linked, the app talks to Google Messages over a Google server, encrypted, the way Messages for web
does. That needs the internet; without it a text to one person can go as a plain SMS. Google Messages
still announces new messages. Reactions, typing indicators and read receipts are not shown here, and
a chat says "Sent" even when it was delivered. If Google Messages was not used for a while, it has to
wake up first: sending or deleting then takes 10 to 15 seconds.

## How it is built

Kotlin passes Android's calls, contacts and call log through one channel (`suite_phone/android`) and
messages through another (`suite_phone/sms`); the decisions are in Dart, in `lib/`. A third one
(`suite_phone/relay`) leads to the Go library in `relay/`, which Gradle builds with `relay/build.sh`: that
needs Go and the Android NDK. The coverage check counts only Dart, so the Kotlin in `android/app/src/main/kotlin` is checked by hand on an emulator.

`../tool/check.sh phone` runs every check.

## Licence

The code here is MIT, except for `relay/`, the link to Google Messages. That is AGPL-3.0-or-later, as
is the [libgm](https://github.com/mautrix/gmessages) it is built on. The built app contains both, so
the APK as a whole is under the AGPL.
