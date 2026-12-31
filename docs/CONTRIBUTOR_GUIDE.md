# Contributor guide

A practical map for your first contribution to Rise. Read it once, then jump
to [Finding something to work on](#finding-something-to-work-on).

## What you are looking at

Rise is an offline-first Flutter alarm clock. An alarm rings, and to turn it
off you have to clear a **mission** — math, typing, barcode, photo, shake,
squat, walking, or memory — so you cannot dismiss it half-asleep.

- `minSdk 24`, `targetSdk 36`, `compileSdk 36` — `android/app/build.gradle.kts`
- Dart + Flutter, Isar for local storage, no backend, no account required
- `lib/` contains the Dart app; `lib/models/*.g.dart` is generated on purpose
- `test/` contains the regression suite
- `android/app/src/main/kotlin/com/rise/app/` contains the native alarm and
  sleep services

## Finding something to work on

All issues: <https://github.com/anubhavaanand/code-amber-rise/issues>

Two label filters do most of the work:

- **`good first issue`** — small and self-contained, safe to start on:
  <https://github.com/anubhavaanand/code-amber-rise/issues?q=is%3Aissue+is%3Aopen+label%3A%22good+first+issue%22>
- **`help wanted`** — the maintainer wants a hand here:
  <https://github.com/anubhavaanand/code-amber-rise/issues?q=is%3Aissue+is%3Aopen+label%3A%22help+wanted%22>

Labels in use: `bug`, `documentation`, `duplicate`, `enhancement`,
`good first issue`, `help wanted`, `invalid`, `question`, `wontfix`.

Then:

1. **Read the whole thread first.** The fix, the constraint, or the reason it
   was rejected is often already in a comment.
2. **Comment that you are starting.** Nothing is auto-assigned; the comment is
   how two people avoid doing the same work.
3. **Reproduce it before you write code.** If you cannot reproduce it, say so
   on the issue instead of guessing.

There are no issue templates in `.github/` — no format to fill in, and none
enforced.

### Reporting a bug

Include: device, Android version, what you did, what happened, what you
expected. If the alarm did not ring, say whether the app was **force-stopped**,
in **Doze**, or the device **rebooted** — those are three different failures in
three different parts of the code.

## Getting it running

```bash
flutter pub get
flutter analyze                                                  # must be 0 errors
flutter test
```

- The Isar-generated `*.g.dart` files are **committed on purpose**, so a fresh
  clone builds and tests without codegen. If you change an `@collection` model,
  rerun codegen and commit the regenerated files in the same PR:

  ```bash
  dart run build_runner build --delete-conflicting-outputs
  ```

- **CI runs all the gates** (`.github/workflows/test.yml`):
  `flutter analyze --no-fatal-infos --no-fatal-warnings` (an analyzer *error*
  fails the build; deliberate info-level lints are allowed), `flutter test`,
  and `flutter build apk --debug` (which compiles the Kotlin layer). Run them
  locally before pushing.

## Branch, commit, pull request

1. Fork, branch off `main`.
2. **One concern per change.** Do not mix a refactor with a feature.
3. **Surgical edits.** Match the surrounding style; no drive-by reformatting.
4. **Never hand-edit generated files.** `*.g.dart` comes from `build_runner`.
   The pixel art under `docs/brand/` is generated from the maintainer's art
   sources (not part of the public repository) — only the rendered `.gif`
   files are tracked; don't hand-edit those either.
5. **Remove what your change orphans** — imports, files, helpers that are now
   unused.
6. **New dependency?** Say why in the PR description.
7. **Target `main`.** CI runs on pull requests into `main` (and on pushes to
   `main`).
8. Put `Closes #N` in the PR body so the issue links and closes itself.

## Docs to check, in this order

| File | What it answers |
|---|---|
| `README.md` | What Rise is, the feature set, the stack, quick start and release info |
| `CONTRIBUTING.md` | The commands, the house rules, the bug-report shape — read before your first PR |
| `docs/FIRST_CONTRIBUTION.md` | A complete first-change walkthrough, from picking an issue to merging |
| `docs/RELEASE.md` | Release signing, app bundle and per-ABI builds, Play declarations |
| `docs/AUDIT_INDEX.md` | Index and live status of the 215 findings from the security and bug audit |
| `docs/DESIGN-BRIEF.md`, `docs/design/00-foundations.md`, `docs/product-design.md` | The visual language and product decisions |
| `LICENSE` | PolyForm Noncommercial 1.0.0 — noncommercial use only, commercial use needs a separate license |
| `android/app/build.gradle.kts` | The real SDK levels |
| `lib/` | The code |
| `test/` | The test style to copy |

## Where the code lives

```
lib/main.dart, lib/app.dart, lib/bootstrap.dart, lib/startup_gate.dart
lib/missions/     one file per mission (math, typing, barcode, photo, shake, squat, walking,
                  memory) plus mission_utils
lib/models/       Isar models + generated *.g.dart, persona presets
lib/screens/      alarm_edit, alarm_ring, alarms_tab, home_shell, nap_timer, night_clock,
                  onboarding, settings, sleep_history, sleep_tab, stats, you_tab
lib/services/     alarm_service, error_reporting, log, notification_service, preset_service,
                  sleep_analytics, sleep_phase_detector, sleep_tracking_service
lib/theme/        app_theme.dart
lib/widgets/      empty_state, hypnogram, next_alarm_card, phase_legend, rise_button, rise_ui,
                  sleep_history_card, wheel_time_picker
android/app/src/main/kotlin/com/rise/app/
                  AlarmService, AlarmReceiver, AlarmRingActivity, MainActivity, BootReceiver,
                  SleepPhaseDetector, SleepTrackingService, SleepTrackingReceiver,
                  WakeUpCheck (the native alarm/sleep layer)
```

## Before you click "Create pull request"

- [ ] `flutter analyze` → 0 errors
- [ ] `flutter test` → passes
- [ ] `flutter build apk --debug` → compiles if you touched Kotlin or Gradle
- [ ] no hand edits to `*.g.dart` or `docs/brand/*.gif`
- [ ] one concern, no unrelated reformatting
- [ ] dependencies justified in the PR body
- [ ] `Closes #N` in the body

---

Wrong or missing something here? Open or comment on issue
[#3](https://github.com/anubhavaanand/code-amber-rise/issues/3) — the guide
gets corrected, not worked around.
