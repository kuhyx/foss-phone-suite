# CLAUDE.md

foss-phone-suite: six Android apps that replace the ones a phone comes with.
Each is a Flutter project of its own in a folder at the root: `camera`,
`recorder`, `phone` (calls, SMS and contacts), `clock`, `calculator`, `files`.

## Commands

`calculator` stands for any of the folders above.

- run: `cd calculator && flutter run`
- test: `cd calculator && flutter test --reporter=failures-only`
- test-changed: `scripts/test_changed.sh`
- lint: `cd calculator && flutter analyze`
- coverage: `tool/check.sh calculator` (what CI runs: format, lint, tests, 100 % coverage)
- coverage-gaps: `coverage-gaps calculator/coverage/lcov.info`
- deploy: `git -C ~/src/foss-phone-suite pull --ff-only && bash ~/src/foss-phone-suite/scripts/deploy.sh` (puts every app on the app store; add names to do only those)

## Rules

- Write the failing check first, then the code. Commit with a `Todo: 8ad809f7` trailer.
- Line coverage of `lib/` stays at 100 %. No ignore comments to get there.
- Logic lives in Dart. Kotlin only passes Android's APIs through a channel,
  because the coverage figure does not see it.
- Tests never touch a real device: put plugins and channels behind an interface.
- Material widgets come from `package:material_ui`, not `flutter/material.dart`;
  colours, spacing and dialogs from `design_system`.
- No Google Play services, no analytics, no network permission without a need.
