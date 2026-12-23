# CLAUDE.md

foss-phone-suite: six Android apps that replace the ones a phone comes with.
Each is a Flutter project of its own in a folder at the root: `camera`,
`recorder`, `phone` (calls, SMS and contacts), `clock`, `calculator`, `files`.

## Commands

`<app>` is one of the folders above.

- run: `cd <app> && flutter run`
- test: `cd <app> && flutter test --reporter=failures-only`
- test-changed: `scripts/test_changed.sh`
- lint: `cd <app> && flutter analyze`
- coverage: `tool/check.sh <app>` (what CI runs: format, lint, tests, 100 % coverage)
- coverage-gaps: `coverage-gaps <app>/coverage/lcov.info`
- deploy: `git -C ~/src/foss-phone-suite pull --ff-only && bash ~/src/foss-phone-suite/scripts/deploy.sh` (puts every app on the app store; add names to do only those)

## Rules

- Write the failing check first, then the code. Commit with a `Todo: 8ad809f7` trailer.
- Line coverage of `lib/` stays at 100 %. No ignore comments to get there.
- Logic lives in Dart. Kotlin only passes Android's APIs through a channel,
  because the coverage figure does not see it.
- Tests never touch a real device: put plugins and channels behind an interface.
- Material widgets come from `package:material_ui`, not `flutter/material.dart`;
  colours, spacing and dialogs from `design_system`.
- Icons: edit `icons/<app>.svg`, then `tool/icons.sh <app>`.
- No Google Play services, no analytics, no network permission without a need.
