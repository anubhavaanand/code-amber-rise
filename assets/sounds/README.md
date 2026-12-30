# Sound Assets

Rise does **not** bundle an alarm sound file. Alarms are played by the native
Android service in `android/app/src/main/kotlin/com/rise/app/AlarmService.kt`,
which loops the device's default alarm ringtone through `MediaPlayer`:

```kotlin
RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
```

The volume ramp is applied as `MediaPlayer` gain on that stream. Because the
sound comes from the system, `assets/sounds/` is not listed as a Flutter asset
in `pubspec.yaml`, and adding files here has no effect on the ringing alarm.

The directory is kept for future work. Supporting bundled or custom sounds
requires changes in `AlarmService.kt` (loading a bundled asset or a user-picked
URI) and, for bundled files, re-adding `assets/sounds/` to `pubspec.yaml`.
Notification sounds are a separate channel and are not configured by this
directory.
