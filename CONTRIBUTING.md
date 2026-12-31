# Contributing

Bug reports and pull requests are welcome.

## Before you open a PR

```bash
flutter pub get
flutter analyze   # must report 0 errors
flutter test
flutter build apk --debug   # if you touched Kotlin or Gradle
```

The Isar `*.g.dart` files are committed, so a fresh clone needs no codegen.
If you change an `@collection` model, regenerate and commit them in the same PR:

```bash
dart run build_runner build --delete-conflicting-outputs
```

CI runs the same analyzer, test and debug-build gates (`.github/workflows/test.yml`).

## House rules

- **One concern per change.** Don't mix a refactor with a feature.
- **Surgical edits.** Don't reformat code you aren't changing.
- **Match the surrounding style.**
- **No generated files by hand.** `.g.dart` comes from `build_runner`. The
  Isar-generated files are **committed on purpose** so a fresh clone builds
  without codegen — if you change an `@collection` model, rerun `build_runner`
  and commit the regenerated files in the same PR.
- **Remove what your change orphans.** If your edit makes an import or a file unused, delete it.
- **Don't add dependencies** without saying why in the PR description.

## Further reading

- [Contributor guide](docs/CONTRIBUTOR_GUIDE.md) — finding an issue, how CI runs, where the code lives, and the pre-PR checklist.
- [First contribution walkthrough](docs/FIRST_CONTRIBUTION.md) — a complete first-change example from issue to PR.
- [Release builds](docs/RELEASE.md) — signing, app bundle, per-ABI APKs and Play declarations.

## Reporting a bug

Include: device and Android version, what you did, what happened, and what you expected. If it is an
alarm that did not ring, say whether the app was force-stopped, the device was in Doze, or it had
rebooted — those are different failures.
