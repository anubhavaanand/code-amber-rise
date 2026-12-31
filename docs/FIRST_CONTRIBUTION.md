# Your first Rise contribution, end to end

A complete walkthrough from picking an issue to opening a pull request. Keep
the [contributor guide](CONTRIBUTOR_GUIDE.md) open beside it.

## What Rise is

Rise is an offline-first Flutter alarm clock. An alarm rings and you can only
dismiss it by clearing a **mission** — math, typing, barcode, photo, shake,
squat, walking, or memory — so you cannot silence it half-asleep.

- Stack: Dart + Flutter, Isar for local storage, Kotlin alarm/sleep services
- No backend, no account, no telemetry
- `minSdk 24`, `targetSdk 36`, `compileSdk 36` in `android/app/build.gradle.kts`
- License: PolyForm Noncommercial 1.0.0 — commercial use needs a separate license

Read these first:

| File | What it answers |
|---|---|
| `README.md` | What Rise is, the feature set, the stack, quick start |
| `CONTRIBUTING.md` | Commands, house rules, bug-report shape |
| `docs/CONTRIBUTOR_GUIDE.md` | Issue filters, code map, CI gates, PR checklist |
| `docs/RELEASE.md` | Release signing, app bundle, Play declarations |
| `LICENSE` | What you may and may not do with the code |

## Step 1 — Pick an issue

Browse <https://github.com/anubhavaanand/code-amber-rise/issues> and start with
one of these filters:

- **`good first issue`** — small, self-contained, safe to start on:
  <https://github.com/anubhavaanand/code-amber-rise/issues?q=is%3Aissue+is%3Aopen+label%3A%22good+first+issue%22>
- **`help wanted`** — the maintainer wants a hand here:
  <https://github.com/anubhavaanand/code-amber-rise/issues?q=is%3Aissue+is%3Aopen+label%3A%22help+wanted%22>

Read the whole thread. Comment that you are starting — nothing is auto-assigned,
and the comment is how two people avoid doing the same work.

## Step 2 — Reproduce it before writing code

Run the app and follow the issue's steps. If it is a bug in alarm scheduling,
note whether the device was force-stopped, in Doze, or rebooted — they use
different code paths. If you cannot reproduce it, say so on the issue instead
of guessing.

For a documentation-only issue, reproduce by checking the stated file or claim
against the current repository.

## Step 3 — Set up and branch

```bash
flutter pub get
flutter analyze
flutter test
```

Then branch off an up-to-date `main`:

```bash
git checkout main
git pull
git checkout -b fix/<short-topic>
```

The Isar `*.g.dart` files are committed on purpose. If you change an
`@collection` model, regenerate and commit them in the same PR:

```bash
dart run build_runner build --delete-conflicting-outputs
```

## Step 4 — Make the smallest change that fixes the issue

- **One concern per change.** Do not mix a refactor with a feature.
- **Surgical edits.** Match the surrounding style; don't reformat untouched code.
- **Remove what your change orphans** — unused imports, helpers, files.
- **Never hand-edit generated files** (`*.g.dart`, `docs/brand/*.gif`).
- **No backend, account, or telemetry.** Do not add a network call or crash
  reporting that sends user data off the device.
- **New dependency?** Explain why in the PR description.

Where the code lives:

```
lib/main.dart, lib/app.dart, lib/bootstrap.dart, lib/startup_gate.dart
lib/missions/     one file per mission (math, typing, barcode, photo, shake, squat,
                  walking, memory) plus mission_utils
lib/models/       Isar models + generated *.g.dart, persona presets
lib/screens/      alarms, sleep, onboarding, settings, stats, nap timer, night clock
lib/services/     alarm, notifications, preset, sleep analytics/tracking, logging
lib/theme/        app_theme.dart
lib/widgets/      shared components (rise_ui, empty_state, hypnogram, ...)
android/app/src/main/kotlin/com/rise/app/
                  AlarmService, AlarmReceiver, AlarmRingActivity, MainActivity,
                  BootReceiver, SleepTrackingService, WakeUpCheck, ...
```

## Step 5 — Test your change

```bash
flutter analyze --no-fatal-infos --no-fatal-warnings   # 0 errors
flutter test                                           # all pass
flutter build apk --debug                              # if Kotlin/Gradle changed
```

Add a regression test that fails without your fix and passes with it. Follow
the style in `test/` — widget tests for screens, Isar-backed tests for storage,
and source-guard tests for Kotlin launch paths where a device is not required.

## Step 6 — Commit and open the pull request

Keep the commit message focused on the issue, then push and open the PR:

```bash
git add <your files>
git commit -m "Describe the fix (#N)"
git push -u origin fix/<short-topic>
```

In the PR body:

- explain what changed and why;
- list how you tested it;
- put `Closes #N` on its own line so GitHub links and closes the issue;
- justify any new dependency.

Target `main`. CI runs the analyzer, tests, and a debug APK build.

## Pre-PR checklist

- [ ] `flutter analyze` → 0 errors
- [ ] `flutter test` → passes
- [ ] `flutter build apk --debug` → compiles if you touched Kotlin or Gradle
- [ ] no hand edits to `*.g.dart` or `docs/brand/*.gif`
- [ ] one concern, no unrelated reformatting
- [ ] dependencies justified in the PR body
- [ ] `Closes #N` in the body
- [ ] alarm still rings after a force-stop / Doze / reboot (if you touched alarm code)

## Reporting a bug or a security issue

For a normal bug, include: device, Android version, what you did, what happened,
what you expected. Say whether the app was force-stopped, in Doze, or rebooted
if an alarm failed to ring.

For a security issue, don't post exploit details in a public issue — open an
issue asking the maintainer for a private channel first.

---

**Next step:** comment on the issue you picked, then open a PR that references
it. Wrong or missing something in this guide? Comment on
[#4](https://github.com/anubhavaanand/code-amber-rise/issues/4) so it gets
corrected.
