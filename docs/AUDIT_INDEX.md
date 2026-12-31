# Audit index

Index of the 215 findings from the full-codebase security and bug review (audit date 2026-11-12). Each link points at the issue that holds the evidence, impact, suggested fix and done-when checklist.

> **Status snapshot (2026-12-31):** **207 of 215 closed**, **8 open**. For the live picture use the [open findings filter](https://github.com/anubhavaanand/code-amber-rise/issues?q=is%3Aissue+is%3Aopen) and the issue labels.

## Summary

| Severity | Total | Open | Closed |
|---|---:|---:|---:|
| `critical` | 14 | 2 | 12 |
| `high` | 88 | 5 | 83 |
| `medium` | 62 | 1 | 61 |
| `low` | 51 | 0 | 51 |

**Security/privacy findings:** 15 (label `security`)

## By area

| Area | Total | Open | Closed |
|---|---:|---:|---:|
| `reliability` | 46 | 1 | 45 |
| `ui` | 41 | 0 | 41 |
| `android` | 33 | 4 | 29 |
| `data` | 30 | 0 | 30 |
| `sleep` | 20 | 1 | 19 |
| `missions` | 19 | 1 | 18 |
| `ci` | 14 | 0 | 14 |
| `deps` | 11 | 1 | 10 |
| `performance` | 1 | 0 | 1 |

## Open findings

| # | Severity | Area | Title |
|---:|---|---|---|
| #84 | critical | android | [Release builds are signed with the debug keystore](https://github.com/anubhavaanand/code-amber-rise/issues/84) |
| #11 | critical | reliability | [Boot rescheduling launches an Activity instead of rescheduling, so alarms are lost after reboot](https://github.com/anubhavaanand/code-amber-rise/issues/11) |
| #143 | high | android | [Android targetSdk 36 with a debug-signed release and no Play data-safety review](https://github.com/anubhavaanand/code-amber-rise/issues/143) |
| #201 | high | android | [The boot receiver is not direct-boot aware, so it cannot read the alarm store after an unlocked reboot](https://github.com/anubhavaanand/code-amber-rise/issues/201) |
| #209 | high | deps | [Isar 3.1.0 is unmaintained and is a long-term platform risk](https://github.com/anubhavaanand/code-amber-rise/issues/209) |
| #83 | high | missions | [The only way out of the mission intro is Snooze; there is no deliberate dismiss](https://github.com/anubhavaanand/code-amber-rise/issues/83) |
| #219 | high | sleep | [A tracking session is held only in memory and is lost if the process is killed](https://github.com/anubhavaanand/code-amber-rise/issues/219) |
| #141 | medium | android | [The Isar database is stored unencrypted](https://github.com/anubhavaanand/code-amber-rise/issues/141) |

## Every finding

Severity is shown using the highest severity label on the issue, so each finding is counted once. Status is the issue state at this snapshot; `closed` findings have a merged fix or an explicit resolution on the issue.

### Critical (14)

| # | Status | Area | Title |
|---:|---|---|---|
| [#5](https://github.com/anubhavaanand/code-amber-rise/issues/5) | closed | reliability | Exact-alarm scheduling fails silently, leaving the alarm armed in the DB but never delivered |
| [#6](https://github.com/anubhavaanand/code-amber-rise/issues/6) | closed | reliability | Alarm is persisted as enabled before the native alarm is scheduled |
| [#7](https://github.com/anubhavaanand/code-amber-rise/issues/7) | closed | reliability | One-time alarm is always built with today's date, so a past time fires immediately |
| [#8](https://github.com/anubhavaanand/code-amber-rise/issues/8) | closed | reliability | Snooze never reschedules the alarm; it only posts a notification whose tap is ignored |
| [#11](https://github.com/anubhavaanand/code-amber-rise/issues/11) | **open** | reliability | Boot rescheduling launches an Activity instead of rescheduling, so alarms are lost after reboot |
| [#12](https://github.com/anubhavaanand/code-amber-rise/issues/12) | closed | reliability | Cold-start alarm intent is dropped because launchAlarm is invoked before the Dart handler exists |
| [#18](https://github.com/anubhavaanand/code-amber-rise/issues/18) | closed | missions | Back button escapes the mission while the alarm keeps ringing |
| [#25](https://github.com/anubhavaanand/code-amber-rise/issues/25) | closed | reliability | Timezone local location is never set, so all zoned notifications are scheduled in UTC |
| [#27](https://github.com/anubhavaanand/code-amber-rise/issues/27) | closed | reliability | Smart alarm never starts because startSleepTracking has no caller |
| [#28](https://github.com/anubhavaanand/code-amber-rise/issues/28) | closed | sleep | Native sleep detector is fed 5 Hz samples as if each were a 10-second point |
| [#67](https://github.com/anubhavaanand/code-amber-rise/issues/67) | closed | missions | Math mission recurses forever for a difficulty outside 1..5 |
| [#84](https://github.com/anubhavaanand/code-amber-rise/issues/84) | **open** | android | Release builds are signed with the debug keystore |
| [#85](https://github.com/anubhavaanand/code-amber-rise/issues/85) | closed | android | AlarmRingActivity crashes because AlarmTheme is not an AppCompat theme |
| [#145](https://github.com/anubhavaanand/code-amber-rise/issues/145) | closed | reliability | Repeating alarms never reschedule after they fire, so they only ring once |

### High (88)

| # | Status | Area | Title |
|---:|---|---|---|
| [#9](https://github.com/anubhavaanand/code-amber-rise/issues/9) | closed | reliability | Snooze duration and count ignore the alarm's configured values |
| [#10](https://github.com/anubhavaanand/code-amber-rise/issues/10) | closed | reliability | cancelAlarm swallows failures, so delete/disable can leave the native alarm armed |
| [#13](https://github.com/anubhavaanand/code-amber-rise/issues/13) | closed | reliability | Startup permission prompts and Isar open run before runApp, delaying the alarm UI |
| [#14](https://github.com/anubhavaanand/code-amber-rise/issues/14) | closed | reliability | START_STICKY restart with a null intent rings an unknown alarm indefinitely |
| [#16](https://github.com/anubhavaanand/code-amber-rise/issues/16) | closed | reliability | originalVolume defaults to 0, so stopAlarm can permanently mute the alarm stream |
| [#17](https://github.com/anubhavaanand/code-amber-rise/issues/17) | closed | reliability | The device alarm-stream volume is raised to max and not restored if the process dies |
| [#19](https://github.com/anubhavaanand/code-amber-rise/issues/19) | closed | missions | Mission duration is always recorded as 0 because _missionShownAt is never assigned |
| [#21](https://github.com/anubhavaanand/code-amber-rise/issues/21) | closed | reliability | scheduledTime is reconstructed as now minus mission duration, producing negative wake delays |
| [#22](https://github.com/anubhavaanand/code-amber-rise/issues/22) | closed | reliability | Wake-up check notification is scheduled regardless of alarm.wakeUpCheckEnabled |
| [#24](https://github.com/anubhavaanand/code-amber-rise/issues/24) | closed | reliability | Notification IDs collide between alarms, snoozes, wake checks, cascades and the bedtime reminder |
| [#26](https://github.com/anubhavaanand/code-amber-rise/issues/26) | closed | reliability | Snooze notification payload is ignored when tapped |
| [#29](https://github.com/anubhavaanand/code-amber-rise/issues/29) | closed | sleep | The sustained-light-sleep guard in the native service can never trigger |
| [#30](https://github.com/anubhavaanand/code-amber-rise/issues/30) | closed | android | Invalid start arguments stop the service without calling startForeground, crashing the app |
| [#31](https://github.com/anubhavaanand/code-amber-rise/issues/31) | closed | android | isRunning is not reset when the service stops itself, so isSleepTracking reports true forever |
| [#32](https://github.com/anubhavaanand/code-amber-rise/issues/32) | closed | android | Smart-alarm fire starts an Activity from a background service |
| [#34](https://github.com/anubhavaanand/code-amber-rise/issues/34) | closed | android | AlarmReceiver starts an Activity directly from a broadcast, which is blocked in the background |
| [#36](https://github.com/anubhavaanand/code-amber-rise/issues/36) | closed | sleep | Sleep efficiency is multiplied by 100 twice on the Sleep tab |
| [#38](https://github.com/anubhavaanand/code-amber-rise/issues/38) | closed | sleep | The tracking service assumes 10 Hz but sensors_plus delivers 5 Hz by default |
| [#39](https://github.com/anubhavaanand/code-amber-rise/issues/39) | closed | sleep | The first movement sample produces a full-gravity spike because _lastMagnitude starts at 0 |
| [#40](https://github.com/anubhavaanand/code-amber-rise/issues/40) | closed | sleep | Phase minutes are accumulated per bucket and can exceed time in bed |
| [#43](https://github.com/anubhavaanand/code-amber-rise/issues/43) | closed | sleep | The Dart sleep phase detector is production-dead; only tests use it |
| [#48](https://github.com/anubhavaanand/code-amber-rise/issues/48) | closed | data | AggregatedStats is never written or read |
| [#50](https://github.com/anubhavaanand/code-amber-rise/issues/50) | closed | data | skipCount is never incremented |
| [#51](https://github.com/anubhavaanand/code-amber-rise/issues/51) | closed | data | missionData is stored but never read |
| [#52](https://github.com/anubhavaanand/code-amber-rise/issues/52) | closed | reliability | isNapAlarm is never read, so nap alarms behave like real alarms |
| [#64](https://github.com/anubhavaanand/code-amber-rise/issues/64) | closed | sleep | The detector never reports activity until its scaling maximum exceeds 1.0 |
| [#65](https://github.com/anubhavaanand/code-amber-rise/issues/65) | closed | sleep | Moving.sum is dead code and quantile sorts the whole window on every sample |
| [#68](https://github.com/anubhavaanand/code-amber-rise/issues/68) | closed | missions | Typing mission allows clipboard paste, so the sentence can be completed without reading it |
| [#69](https://github.com/anubhavaanand/code-amber-rise/issues/69) | closed | missions | Registering a barcode completes the mission on the first scan |
| [#70](https://github.com/anubhavaanand/code-amber-rise/issues/70) | closed | missions | Barcode targets are global instead of per-alarm |
| [#71](https://github.com/anubhavaanand/code-amber-rise/issues/71) | closed | missions | Photo mission offers a Skip Mission button on any camera error |
| [#73](https://github.com/anubhavaanand/code-amber-rise/issues/73) | closed | missions | Photo mission discards the captured image and never verifies the subject |
| [#75](https://github.com/anubhavaanand/code-amber-rise/issues/75) | closed | missions | Squat mission uses raw y acceleration against a gravity baseline, which is orientation-dependent |
| [#77](https://github.com/anubhavaanand/code-amber-rise/issues/77) | closed | missions | Mission completion is not guarded, so it can fire more than once |
| [#83](https://github.com/anubhavaanand/code-amber-rise/issues/83) | **open** | missions | The only way out of the mission intro is Snooze; there is no deliberate dismiss |
| [#87](https://github.com/anubhavaanand/code-amber-rise/issues/87) | closed | android | allowBackup is not disabled, so sleep and alarm data can be extracted |
| [#90](https://github.com/anubhavaanand/code-amber-rise/issues/90) | closed | android | FOREGROUND_SERVICE_HEALTH is declared for a service that is really an accelerometer sampler |
| [#93](https://github.com/anubhavaanand/code-amber-rise/issues/93) | closed | android | Exported MainActivity accepts attacker-controlled alarm id and difficulty extras |
| [#98](https://github.com/anubhavaanand/code-amber-rise/issues/98) | closed | reliability | The selected alarm sound is ignored; the system default ringtone always plays |
| [#99](https://github.com/anubhavaanand/code-amber-rise/issues/99) | closed | android | assets/sounds/default_alarm.mp3 is a 0-byte file |
| [#100](https://github.com/anubhavaanand/code-amber-rise/issues/100) | closed | android | res/raw/alarm_sound.mp3 is 0 bytes and the notification code references alarm_sound.wav |
| [#101](https://github.com/anubhavaanand/code-amber-rise/issues/101) | closed | deps | Inter.ttf is bundled without its OFL license text |
| [#102](https://github.com/anubhavaanand/code-amber-rise/issues/102) | closed | android | iOS notification code paths exist in an Android-only project |
| [#105](https://github.com/anubhavaanand/code-amber-rise/issues/105) | closed | deps | The SDK constraint allows Flutter versions that cannot compile the code |
| [#106](https://github.com/anubhavaanand/code-amber-rise/issues/106) | closed | ci | CI never runs flutter analyze even though CONTRIBUTING requires 0 errors |
| [#108](https://github.com/anubhavaanand/code-amber-rise/issues/108) | closed | ci | CI does not build or test the Android native layer |
| [#109](https://github.com/anubhavaanand/code-amber-rise/issues/109) | closed | ci | The widget test is a placeholder that asserts 1+1=2 |
| [#111](https://github.com/anubhavaanand/code-amber-rise/issues/111) | closed | ci | The Android native layer has no unit tests (Kotlin is only compile-checked) |
| [#113](https://github.com/anubhavaanand/code-amber-rise/issues/113) | closed | deps | The sounds README promises custom sounds the app does not support |
| [#114](https://github.com/anubhavaanand/code-amber-rise/issues/114) | closed | ui | The tonight card pushes the root route instead of navigating to sleep tracking |
| [#118](https://github.com/anubhavaanand/code-amber-rise/issues/118) | closed | ui | Choosing a persona silently overwrites the user's settings with no confirmation |
| [#121](https://github.com/anubhavaanand/code-amber-rise/issues/121) | closed | ui | Onboarding does not apply preset defaults to the running services |
| [#122](https://github.com/anubhavaanand/code-amber-rise/issues/122) | closed | ui | The friction dial is stored and displayed but never affects behaviour |
| [#125](https://github.com/anubhavaanand/code-amber-rise/issues/125) | closed | ui | Night clock has no wakelock, so the screen sleeps despite being a nightstand clock |
| [#135](https://github.com/anubhavaanand/code-amber-rise/issues/135) | closed | ui | The settings screen comment promises hundreds of options but ships five rows |
| [#137](https://github.com/anubhavaanand/code-amber-rise/issues/137) | closed | ui | Sleep tracking UI is implemented twice (NightClockScreen and SleepTrackingScreen) |
| [#139](https://github.com/anubhavaanand/code-amber-rise/issues/139) | closed | reliability | Isar.open has no error handling or retry |
| [#140](https://github.com/anubhavaanand/code-amber-rise/issues/140) | closed | android | Camera permission is requested at startup for every user |
| [#143](https://github.com/anubhavaanand/code-amber-rise/issues/143) | **open** | android | Android targetSdk 36 with a debug-signed release and no Play data-safety review |
| [#146](https://github.com/anubhavaanand/code-amber-rise/issues/146) | closed | sleep | Auto-detected bed time is always now because the counter is reset before it is used |
| [#147](https://github.com/anubhavaanand/code-amber-rise/issues/147) | closed | sleep | Auto-detection counts 5 minutes per timer tick instead of elapsed time |
| [#148](https://github.com/anubhavaanand/code-amber-rise/issues/148) | closed | sleep | SleepTrackingService.dispose is never called, so its stream and subscriptions leak |
| [#151](https://github.com/anubhavaanand/code-amber-rise/issues/151) | closed | ui | The auto-tracking toggle is a no-op when the service has not been initialised |
| [#152](https://github.com/anubhavaanand/code-amber-rise/issues/152) | closed | data | A corrupt bedtime preference crashes the app at startup |
| [#153](https://github.com/anubhavaanand/code-amber-rise/issues/153) | closed | data | REM sleep is fabricated from movement thresholds |
| [#154](https://github.com/anubhavaanand/code-amber-rise/issues/154) | closed | data | The hypnogram assumes fixed 10-minute buckets but records only averages with no timestamps |
| [#160](https://github.com/anubhavaanand/code-amber-rise/issues/160) | closed | reliability | rescheduleAllAlarms reschedules one-time alarms whose time is in the past |
| [#161](https://github.com/anubhavaanand/code-amber-rise/issues/161) | closed | data | No Isar indexes exist on the fields that are queried and sorted |
| [#163](https://github.com/anubhavaanand/code-amber-rise/issues/163) | closed | reliability | Disabling an alarm writes enabled=false even when the native cancel failed |
| [#166](https://github.com/anubhavaanand/code-amber-rise/issues/166) | closed | reliability | scheduleAlarm does not validate that the trigger is in the future |
| [#169](https://github.com/anubhavaanand/code-amber-rise/issues/169) | closed | android | Battery optimisation exemption is never requested, so Doze can still delay alarms |
| [#170](https://github.com/anubhavaanand/code-amber-rise/issues/170) | closed | reliability | The native intent handler casts call.arguments without validation |
| [#173](https://github.com/anubhavaanand/code-amber-rise/issues/173) | closed | reliability | Tapping the bedtime notification when the app is terminated does not start tracking |
| [#174](https://github.com/anubhavaanand/code-amber-rise/issues/174) | closed | reliability | There is no background notification tap handler, so taps while the app is killed do nothing |
| [#178](https://github.com/anubhavaanand/code-amber-rise/issues/178) | closed | reliability | Alarm save has no error handling, so a scheduling failure leaves the editor stuck |
| [#180](https://github.com/anubhavaanand/code-amber-rise/issues/180) | closed | reliability | Editing a disabled alarm silently re-enables it |
| [#196](https://github.com/anubhavaanand/code-amber-rise/issues/196) | closed | sleep | The Kotlin resetPhase does not reset callCount |
| [#197](https://github.com/anubhavaanand/code-amber-rise/issues/197) | closed | sleep | The Dart resetPhase does not reset callCount |
| [#198](https://github.com/anubhavaanand/code-amber-rise/issues/198) | closed | sleep | The missing-ratio denominator assumes a full window even at startup |
| [#199](https://github.com/anubhavaanand/code-amber-rise/issues/199) | closed | sleep | The detector's isSmartWatch parameter is dead |
| [#200](https://github.com/anubhavaanand/code-amber-rise/issues/200) | closed | data | Twelve alarm fields are written but never read; the premium features are unimplemented |
| [#201](https://github.com/anubhavaanand/code-amber-rise/issues/201) | **open** | android | The boot receiver is not direct-boot aware, so it cannot read the alarm store after an unlocked reboot |
| [#202](https://github.com/anubhavaanand/code-amber-rise/issues/202) | closed | android | Release builds are not minified or shrunk |
| [#203](https://github.com/anubhavaanand/code-amber-rise/issues/203) | closed | android | No ABI splits or app bundle configuration |
| [#209](https://github.com/anubhavaanand/code-amber-rise/issues/209) | **open** | deps | Isar 3.1.0 is unmaintained and is a long-term platform risk |
| [#210](https://github.com/anubhavaanand/code-amber-rise/issues/210) | closed | deps | flutter_lints 3.x is several majors behind |
| [#219](https://github.com/anubhavaanand/code-amber-rise/issues/219) | **open** | sleep | A tracking session is held only in memory and is lost if the process is killed |
| [#220](https://github.com/anubhavaanand/code-amber-rise/issues/220) | closed | sleep | Auto-detection only starts when the app is backgrounded, so a foreground user is never detected |

### Medium (62)

| # | Status | Area | Title |
|---:|---|---|---|
| [#15](https://github.com/anubhavaanand/code-amber-rise/issues/15) | closed | reliability | Alarm wake lock expires after 10 minutes while the alarm can ring indefinitely |
| [#20](https://github.com/anubhavaanand/code-amber-rise/issues/20) | closed | missions | Mission attempt count is always 1 |
| [#23](https://github.com/anubhavaanand/code-amber-rise/issues/23) | closed | reliability | cancelAlarmNotifications is never called, so stale snooze/wake-check notifications accumulate |
| [#33](https://github.com/anubhavaanand/code-amber-rise/issues/33) | closed | android | Smart-alarm broadcast is implicit, leaking the alarm id to every app on the device |
| [#37](https://github.com/anubhavaanand/code-amber-rise/issues/37) | closed | data | totalSleepMinutes can be negative and sleep efficiency is unclamped |
| [#41](https://github.com/anubhavaanand/code-amber-rise/issues/41) | closed | data | Sleep record quality and efficiency are not clamped before persistence |
| [#42](https://github.com/anubhavaanand/code-amber-rise/issues/42) | closed | data | Two different SleepPhase enums exist with different values |
| [#44](https://github.com/anubhavaanand/code-amber-rise/issues/44) | closed | data | repeatDaysString throws RangeError for out-of-range weekday values |
| [#45](https://github.com/anubhavaanand/code-amber-rise/issues/45) | closed | reliability | Repeating alarms are advanced with Duration(days:1), which breaks across DST changes |
| [#46](https://github.com/anubhavaanand/code-amber-rise/issues/46) | closed | reliability | earliestSmartFireTime defaults to 60 minutes instead of the user's sleep goal |
| [#47](https://github.com/anubhavaanand/code-amber-rise/issues/47) | closed | data | wakeDelay is negative for early smart wake-ups |
| [#54](https://github.com/anubhavaanand/code-amber-rise/issues/54) | closed | data | Sleep history calls setState after an await without checking mounted |
| [#55](https://github.com/anubhavaanand/code-amber-rise/issues/55) | closed | data | Mission usage is keyed by enum name but achievements look up display names |
| [#56](https://github.com/anubhavaanand/code-amber-rise/issues/56) | closed | data | Stats are capped at 100 records, so totals and achievements are wrong after 100 alarms |
| [#57](https://github.com/anubhavaanand/code-amber-rise/issues/57) | closed | data | The stats 'streak' counts alarms and is labelled in days |
| [#60](https://github.com/anubhavaanand/code-amber-rise/issues/60) | closed | data | The You tab treats the most recent record as 'last night' even when it is a nap |
| [#63](https://github.com/anubhavaanand/code-amber-rise/issues/63) | closed | data | Missing accelerometer samples are fed into the baseline and normalization windows |
| [#72](https://github.com/anubhavaanand/code-amber-rise/issues/72) | closed | missions | Photo mission assumes camera index 1 is the front camera |
| [#74](https://github.com/anubhavaanand/code-amber-rise/issues/74) | closed | missions | Shake mission progress can exceed 1 and assert in the progress indicators |
| [#76](https://github.com/anubhavaanand/code-amber-rise/issues/76) | closed | missions | Walking mission progress can exceed 1 and asserts |
| [#78](https://github.com/anubhavaanand/code-amber-rise/issues/78) | closed | missions | Mission success callbacks run after the widget may have been disposed |
| [#79](https://github.com/anubhavaanand/code-amber-rise/issues/79) | closed | missions | Shake mission completes from inside the sensor stream without a mounted check |
| [#88](https://github.com/anubhavaanand/code-amber-rise/issues/88) | closed | android | SYSTEM_ALERT_WINDOW is requested but never used or requested at runtime |
| [#89](https://github.com/anubhavaanand/code-amber-rise/issues/89) | closed | android | USE_EXACT_ALARM and SCHEDULE_EXACT_ALARM are both declared |
| [#92](https://github.com/anubhavaanand/code-amber-rise/issues/92) | closed | android | BootReceiver handles LOCKED_BOOT_COMPLETED, which is not in its intent filter |
| [#94](https://github.com/anubhavaanand/code-amber-rise/issues/94) | closed | android | The native rescheduleAllAlarms method is an empty stub |
| [#96](https://github.com/anubhavaanand/code-amber-rise/issues/96) | closed | android | AlarmRingActivity silently does nothing when the launcher intent is null |
| [#97](https://github.com/anubhavaanand/code-amber-rise/issues/97) | closed | android | AlarmReceiver starts a foreground service without checking that it is allowed |
| [#103](https://github.com/anubhavaanand/code-amber-rise/issues/103) | closed | deps | google_mlkit_pose_detection is a dependency but no pose detection is implemented |
| [#104](https://github.com/anubhavaanand/code-amber-rise/issues/104) | closed | deps | Unused runtime dependencies: google_fonts, audioplayers, flutter_ringtone_player, intl |
| [#107](https://github.com/anubhavaanand/code-amber-rise/issues/107) | closed | ci | CI uses a floating Flutter version, making builds non-reproducible |
| [#110](https://github.com/anubhavaanand/code-amber-rise/issues/110) | closed | ci | The bedtime-window test re-implements the logic instead of calling it |
| [#115](https://github.com/anubhavaanand/code-amber-rise/issues/115) | closed | ui | Suggested bedtime is read from the last recorded night, not the configured bedtime |
| [#116](https://github.com/anubhavaanand/code-amber-rise/issues/116) | closed | ui | Settings search results always show an empty query in the empty state |
| [#117](https://github.com/anubhavaanand/code-amber-rise/issues/117) | closed | ui | SettingsScreen takes an Isar instance as dynamic and never uses it |
| [#120](https://github.com/anubhavaanand/code-amber-rise/issues/120) | closed | ui | Onboarding assigns _selected to itself, which does nothing |
| [#126](https://github.com/anubhavaanand/code-amber-rise/issues/126) | closed | ui | NightClockScreen does not restore the system UI mode on dispose |
| [#127](https://github.com/anubhavaanand/code-amber-rise/issues/127) | closed | ui | Sleep tracking screen does not restore the system UI mode on dispose |
| [#132](https://github.com/anubhavaanand/code-amber-rise/issues/132) | closed | ui | print is used for logging, including alarm scheduling failures |
| [#138](https://github.com/anubhavaanand/code-amber-rise/issues/138) | closed | ci | No uncaught-error handling for Flutter or platform errors |
| [#141](https://github.com/anubhavaanand/code-amber-rise/issues/141) | **open** | android | The Isar database is stored unencrypted |
| [#142](https://github.com/anubhavaanand/code-amber-rise/issues/142) | closed | ui | Alarm ring screen can leave the device in immersive mode |
| [#149](https://github.com/anubhavaanand/code-amber-rise/issues/149) | closed | sleep | initialize replaces the singleton without disposing the previous instance |
| [#155](https://github.com/anubhavaanand/code-amber-rise/issues/155) | closed | data | Stopping tracking saves a record even when the session lasted seconds |
| [#156](https://github.com/anubhavaanand/code-amber-rise/issues/156) | closed | reliability | recordOutcome swallows every error, so stats disappear silently |
| [#157](https://github.com/anubhavaanand/code-amber-rise/issues/157) | closed | data | missionSuccessTime stores a duration in a field named for a timestamp |
| [#158](https://github.com/anubhavaanand/code-amber-rise/issues/158) | closed | reliability | currentSnoozeCount is never updated, so snooze state is lost on restart |
| [#159](https://github.com/anubhavaanand/code-amber-rise/issues/159) | closed | reliability | The alarmTriggered native handler is unguarded and dead |
| [#164](https://github.com/anubhavaanand/code-amber-rise/issues/164) | closed | reliability | stopAlarm swallows failures, so dismissal can fail silently |
| [#167](https://github.com/anubhavaanand/code-amber-rise/issues/167) | closed | android | MediaPlayer.prepare runs synchronously on the main thread |
| [#177](https://github.com/anubhavaanand/code-amber-rise/issues/177) | closed | ui | Onboarding apply has no try/finally, so a failure leaves the button spinning |
| [#179](https://github.com/anubhavaanand/code-amber-rise/issues/179) | closed | reliability | Alarm delete has no error handling |
| [#181](https://github.com/anubhavaanand/code-amber-rise/issues/181) | closed | reliability | Saving an alarm does not reset its snooze count |
| [#184](https://github.com/anubhavaanand/code-amber-rise/issues/184) | closed | reliability | _isNew is derived by comparing against Isar.autoIncrement |
| [#185](https://github.com/anubhavaanand/code-amber-rise/issues/185) | closed | reliability | The alarms list load has no error handling |
| [#186](https://github.com/anubhavaanand/code-amber-rise/issues/186) | closed | reliability | Toggling an alarm has no error handling |
| [#188](https://github.com/anubhavaanand/code-amber-rise/issues/188) | closed | ui | The Sleep tab does not refresh after tracking stops elsewhere |
| [#189](https://github.com/anubhavaanand/code-amber-rise/issues/189) | closed | data | Stats load calls setState after an await without checking mounted |
| [#191](https://github.com/anubhavaanand/code-amber-rise/issues/191) | closed | data | The weekly chart picks an arbitrary record when a day has several |
| [#193](https://github.com/anubhavaanand/code-amber-rise/issues/193) | closed | reliability | Starting a nap has no error handling |
| [#208](https://github.com/anubhavaanand/code-amber-rise/issues/208) | closed | deps | The intl constraint can conflict with the Flutter SDK's pinned version |
| [#213](https://github.com/anubhavaanand/code-amber-rise/issues/213) | closed | ci | The README contains no setup or build instructions |

### Low (51)

| # | Status | Area | Title |
|---:|---|---|---|
| [#35](https://github.com/anubhavaanand/code-amber-rise/issues/35) | closed | reliability | rescheduleAllAlarms performs one DB write per alarm and is only a fallback |
| [#49](https://github.com/anubhavaanand/code-amber-rise/issues/49) | closed | data | Motivational quotes are never shown and getRandomQuote is not random |
| [#53](https://github.com/anubhavaanand/code-amber-rise/issues/53) | closed | ui | Nap timer has no countdown; _isNapActive and _napEndTime are dead |
| [#58](https://github.com/anubhavaanand/code-amber-rise/issues/58) | closed | data | Average wake delay includes negative delays |
| [#59](https://github.com/anubhavaanand/code-amber-rise/issues/59) | closed | data | The weekly chart is built from the 100-row window rather than the week |
| [#61](https://github.com/anubhavaanand/code-amber-rise/issues/61) | closed | data | The You tab streak counts records, not nights |
| [#62](https://github.com/anubhavaanand/code-amber-rise/issues/62) | closed | data | Hypnogram thresholds are duplicated from the tracking service |
| [#66](https://github.com/anubhavaanand/code-amber-rise/issues/66) | closed | ui | Zero-length phase segments still render as a visible sliver |
| [#80](https://github.com/anubhavaanand/code-amber-rise/issues/80) | closed | missions | Squat mission's _lastY field is written but never read |
| [#81](https://github.com/anubhavaanand/code-amber-rise/issues/81) | closed | missions | Walking mission's _lastMagnitude field is written but never read |
| [#82](https://github.com/anubhavaanand/code-amber-rise/issues/82) | closed | ui | Missions hardcode their own colors instead of using AppTheme |
| [#86](https://github.com/anubhavaanand/code-amber-rise/issues/86) | closed | android | The light launch theme causes a white flash before the dark UI |
| [#91](https://github.com/anubhavaanand/code-amber-rise/issues/91) | closed | android | HIGH_SAMPLING_RATE_SENSORS is declared as a normal permission |
| [#95](https://github.com/anubhavaanand/code-amber-rise/issues/95) | closed | android | AlarmService calls stopForeground/stopSelf from onDestroy |
| [#112](https://github.com/anubhavaanand/code-amber-rise/issues/112) | closed | ci | .env.example documents an environment that does not exist |
| [#119](https://github.com/anubhavaanand/code-amber-rise/issues/119) | closed | ui | visibleGroups filters by runtime type and then re-filters in the build |
| [#123](https://github.com/anubhavaanand/code-amber-rise/issues/123) | closed | ui | RiseButton has a redundant ternary that makes disabled and enabled borders identical |
| [#124](https://github.com/anubhavaanand/code-amber-rise/issues/124) | closed | ui | RiseButton.secondary is never used |
| [#128](https://github.com/anubhavaanand/code-amber-rise/issues/128) | closed | ui | The night clock labels time since bed time as 'asleep' |
| [#129](https://github.com/anubhavaanand/code-amber-rise/issues/129) | closed | ui | Nap timer hardcodes colors and ignores the app theme |
| [#130](https://github.com/anubhavaanand/code-amber-rise/issues/130) | closed | ui | Stats sharing is a 'coming soon' placeholder |
| [#131](https://github.com/anubhavaanand/code-amber-rise/issues/131) | closed | ui | withOpacity is deprecated and used across the app |
| [#133](https://github.com/anubhavaanand/code-amber-rise/issues/133) | closed | ui | The alarm ring screen hardcodes its colors and typography |
| [#134](https://github.com/anubhavaanand/code-amber-rise/issues/134) | closed | ui | Three separate _EmptyCard implementations duplicate the same UI |
| [#136](https://github.com/anubhavaanand/code-amber-rise/issues/136) | closed | performance | IndexedStack builds all three tabs at startup |
| [#150](https://github.com/anubhavaanand/code-amber-rise/issues/150) | closed | sleep | The state stream has no initial value, so new subscribers see nothing until the next change |
| [#162](https://github.com/anubhavaanand/code-amber-rise/issues/162) | closed | data | Deleting an alarm leaves its AlarmStats rows behind |
| [#165](https://github.com/anubhavaanand/code-amber-rise/issues/165) | closed | reliability | isSleepTracking collapses native errors into false |
| [#168](https://github.com/anubhavaanand/code-amber-rise/issues/168) | closed | ui | The snooze label is below the WCAG contrast minimum |
| [#171](https://github.com/anubhavaanand/code-amber-rise/issues/171) | closed | ui | The debug banner is not disabled |
| [#172](https://github.com/anubhavaanand/code-amber-rise/issues/172) | closed | ui | The app locks to portrait globally, breaking tablets and landscape |
| [#175](https://github.com/anubhavaanand/code-amber-rise/issues/175) | closed | ui | Settings search filters on every keystroke with no debounce |
| [#176](https://github.com/anubhavaanand/code-amber-rise/issues/176) | closed | ui | The search field controller ignores later value changes |
| [#182](https://github.com/anubhavaanand/code-amber-rise/issues/182) | closed | ui | Alarm labels have no length or content validation |
| [#183](https://github.com/anubhavaanand/code-amber-rise/issues/183) | closed | ui | The weekday chips are below the 48dp touch-target minimum |
| [#187](https://github.com/anubhavaanand/code-amber-rise/issues/187) | closed | ui | The row Switch and the row InkWell compete for the same tap |
| [#190](https://github.com/anubhavaanand/code-amber-rise/issues/190) | closed | ui | The You tab load has no error handling |
| [#192](https://github.com/anubhavaanand/code-amber-rise/issues/192) | closed | ui | Sleep history has no way to delete a record |
| [#194](https://github.com/anubhavaanand/code-amber-rise/issues/194) | closed | ui | A nap cannot be cancelled from the nap screen |
| [#195](https://github.com/anubhavaanand/code-amber-rise/issues/195) | closed | android | The Kotlin detector carries dead constants and an unused window sum |
| [#204](https://github.com/anubhavaanand/code-amber-rise/issues/204) | closed | android | multiDexEnabled is unnecessary at minSdk 24 |
| [#205](https://github.com/anubhavaanand/code-amber-rise/issues/205) | closed | ci | CI has no concurrency group, timeout or least-privilege permissions |
| [#206](https://github.com/anubhavaanand/code-amber-rise/issues/206) | closed | ci | The .gitignore negation for VS Code settings is ineffective |
| [#207](https://github.com/anubhavaanand/code-amber-rise/issues/207) | closed | ci | The .gitignore repeats the same database patterns |
| [#211](https://github.com/anubhavaanand/code-amber-rise/issues/211) | closed | deps | cupertino_icons is declared but unused |
| [#212](https://github.com/anubhavaanand/code-amber-rise/issues/212) | closed | deps | The images asset directory is empty |
| [#214](https://github.com/anubhavaanand/code-amber-rise/issues/214) | closed | ci | The README badge says Android 8.0+ but minSdk is 24 (Android 7.0) |
| [#215](https://github.com/anubhavaanand/code-amber-rise/issues/215) | closed | ci | The brand palette table claims to match the theme but one token does not |
| [#216](https://github.com/anubhavaanand/code-amber-rise/issues/216) | closed | deps | font.py contains a dead per-glyph loop |
| [#217](https://github.com/anubhavaanand/code-amber-rise/issues/217) | closed | android | The adaptive icon background and foreground exist only at xxxhdpi |
| [#218](https://github.com/anubhavaanand/code-amber-rise/issues/218) | closed | data | Nap preset 'Custom' has no description and the preset list does not include it |

## How to use this index

- Work top-down by severity; `critical` findings are release blockers.
- Labels carry one severity (`critical`/`high`/`medium`/`low`), one area, and `security`/`bug` where relevant.
- When you fix a finding, link the PR with `Closes #N` and add a regression test where practical.
- The issue [#144](https://github.com/anubhavaanand/code-amber-rise/issues/144) is this index, not one of the 215 findings.
