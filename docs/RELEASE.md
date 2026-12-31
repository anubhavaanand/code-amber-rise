# Release builds

## Signing

Release builds look for `android/key.properties`. The file and the keystore it
points at are gitignored and must never be committed.

Create `android/key.properties` (see the commented example in
`android/key.properties.example`):

```properties
storePassword=<keystore password>
keyPassword=<key password>
keyAlias=upload
storeFile=/absolute/path/to/upload-keystore.jks
```

`android/app/build.gradle.kts` reads that file and uses the `release` signing
config when it exists. Without the file the release build falls back to the
debug signing config so `flutter run --release` still works locally; **debug
signed artifacts must not be uploaded to Google Play**. Generate the keystore
with `keytool` and keep it plus the passwords in a secure vault.

## Building

Google Play requires an Android App Bundle:

```bash
flutter build appbundle --release
# build/app/outputs/bundle/release/app-release.aab
```

For local installs, Flutter can split the release APK per ABI, which keeps each
APK small by including only one set of native libraries (arm64-v8a,
armeabi-v7a, x86_64):

```bash
flutter build apk --release --split-per-abi
```

A universal APK is still available with `flutter build apk --release` when
needed. `android/app/build.gradle.kts` restricts `abiFilters` to
`armeabi-v7a`, `arm64-v8a` and `x86_64` (the ABIs Flutter supports) so a
universal APK does not pull in unsupported x86 libraries from plugins.

Release builds enable R8 code shrinking and resource shrinking. Keep rules for
classes that rely on reflection or Android resources live in
`android/app/proguard-rules.pro`. Flutter, Isar's native library and ML Kit ship
their own consumer rules; if a release build passes local testing but fails at
runtime, check Logcat for `ClassNotFoundException` or missing resources and add
a targeted `-keep` rule.

## Google Play declarations

Rise uses sensitive Android capabilities for alarms and sleep tracking. Before
submitting, complete the Play Console forms and keep the answers consistent
with the manifest:

- **Data safety**: Rise is offline-first and stores alarms, sleep records and
  settings only on the device. Camera frames and pose landmarks used by barcode,
  photo and squat missions stay on-device and are not uploaded. Declare no data
  collection or sharing unless a future feature adds it.
- **Exact alarms** (`SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM`): required because
  an alarm clock must fire at the chosen minute. Document the core alarm-clock
  function in the declaration.
- **Full-screen intent** (`USE_FULL_SCREEN_INTENT`): required to show the ringing
  alarm screen over the lock screen.
- **Foreground services**: `mediaPlayback` for the ringing alarm service and
  `dataSync` for the smart-alarm accelerometer sampler, each with the matching
  `FOREGROUND_SERVICE_*` permission. The sampler reads the raw accelerometer to
  time an alarm and never sends or stores health data, so no health foreground
  service type or Play health declaration is requested. Camera, notification and
  sensor permissions are requested at runtime when a feature needs them.
- A privacy policy URL is required for any app that requests camera or
  notification permissions. See `docs/` for the product's offline data handling.

The manifest is not changed by release configuration; review permission changes
against this list before each submission.
