# foss-phone-suite

Free replacements for the apps a phone comes with, written in Flutter and
licensed under the MIT licence, except for `phone/relay`, which is AGPL-3.0.

| App | What it is for |
| --- | --- |
| [camera](camera) | Photos and videos |
| [recorder](recorder) | Voice recordings |
| [phone](phone) | Calls, SMS and contacts in one app |
| [clock](clock) | Alarms, timer, stopwatch, world clock |
| [calculator](calculator) | Calculator with history |
| [files](files) | Folders and files on the phone |
| [diagnostics](diagnostics) | Tests every part of the phone: screen, sensors, sound, cameras, battery |

No ads, no accounts, no analytics.

Diagnostics keeps the results of each run in its own folder on the phone. A
computer you allowed to use `adb` can fetch them and tell what failed and why:
`diagnostics/pc/results.py`.

Try the [calculator](https://kuhy.duckdns.org/apps/calculator/), the
[clock](https://kuhy.duckdns.org/apps/clock/) and the
[recorder](https://kuhy.duckdns.org/apps/recorder/) in your browser. What you
enter or record stays there.

## Build one

```sh
cd calculator
flutter build apk --release
```

`tool/check.sh calculator` runs the format check, the analyzer and the tests,
and fails below 100 % line coverage of the Dart code.
