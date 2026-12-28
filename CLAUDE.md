# CLAUDE.md

foss-phone-suite: seven Android apps that replace the ones a phone comes with.
Each is a Flutter project of its own in a folder at the root: `camera`,
`recorder`, `phone` (calls, SMS and contacts), `clock`, `calculator`, `files`,
`diagnostics` (tests the phone's hardware).
`packages/suite_kit` holds what `calculator`, `clock`, `diagnostics`, `files` and `recorder`
share: theme, About page, permissions, sharing and saving files, formatting.
`calculator`, `clock` and `recorder` also run in a browser (kuhy.duckdns.org/apps): `APP/site/main.dart`
answers the channels that Kotlin answers on a phone, then starts the unchanged app. `packages/suite_site`
is the part they share. Logic goes to `APP/lib/src/site/`, where tests reach it; `site/` only talks to the browser.
`packages/hidden_screen` runs an app a second time on a display nobody sees, for tests on mobile data without adb:
`~/.claude/scripts/phone_test.sh "hidden com.kuhy.phone start"` (`--help`; `--mobile` first uses the SIM card even on Wi-Fi). Focuser passes the orders on. It shows kuhy's
real data, so it is READ-ONLY. All seven have it. A new app that takes it needs: the dependency, a `HiddenApp` named in its
manifest that answers only what reads (model: `clock/android/.../HiddenClock.kt`) and a test that holds the list of answers
(`clock/test/hidden_clock_test.dart`). No plugin registers by itself there; a blank picture means Dart waits for one that is
missing (`adb logcat`). Dart code that changes things without Kotlin gets a guard: `main()` receives `hidden`, see
`files/lib/src/hidden_disk.dart`; new disk access in `files` must be allowed there. `camera` shows a drawn picture and
`diagnostics` neither sounds nor shakes: the speaker and the like need the emulator, a real photo one with a camera, which
`emulator_run.sh` does not give.

## Commands

`calculator` stands for any of the folders above.

- run: `cd calculator && flutter run`
- test: `cd calculator && flutter test --reporter=failures-only`
- nightly: `tool/check.sh`
- test-changed: `scripts/test_changed.sh`
- lint: `cd calculator && flutter analyze`
- coverage: `tool/check.sh calculator` (format, lint, tests, 100 % coverage)
- alarm maths (Kotlin, JUnit): `cd clock && flutter build apk --config-only && cd android && ./gradlew :app:logicTest`
- link to Google Messages (Go, AGPL): `cd phone/relay && go test ./...`; `tool/check.sh phone` runs it too, Gradle builds it
- coverage-gaps: `coverage-gaps calculator/coverage/lcov.info`
- browser-build: `SITE_NAME=calculator scripts/build_site_app.sh` (into `build/site/calculator`)
- browser-deploy: `python3 ~/src/utils/site_app/publish.py --repo .` (`--check` first: it only builds and tests)
- deploy: `git -C ~/src/foss-phone-suite pull --ff-only && bash ~/src/foss-phone-suite/scripts/deploy.sh` (puts every app on the app store; add names to do only those)
- hardware results of kuhy's phone: `diagnostics/pc/results.py` (fetches over adb, then tells what failed, why and
  what was measured; `history` for every run). Read this before asking him why a check failed. The runs lie in
  `~/.local/state/diagnostics/`; a timer fetches them. Set the timer up with
  `systemctl --user link ~/src/foss-phone-suite/diagnostics/pc/diagnostics-results.service && systemctl --user enable --now ~/src/foss-phone-suite/diagnostics/pc/diagnostics-results.timer`

## Rules

- Write the failing check first, then the code. Commit with a `Todo: 8ad809f7` trailer.
- Line coverage of `lib/` stays at 100 %. No ignore comments to get there.
- Logic lives in Dart. Kotlin only passes Android's APIs through a channel,
  because the coverage figure does not see it. Exception: the clock's alarms
  and timers must ring with the app closed, so their logic is Kotlin with JUnit tests.
- Tests never touch a real device: put plugins and channels behind an interface.
- Material widgets come from `package:material_ui`, not `flutter/material.dart`;
  colours, spacing and dialogs from `design_system`.
- No Google Play services, no analytics, no network permission without a need.
