package com.rise.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log

/**
 * AlarmReceiver - Triggered by AlarmManager when alarm time is reached
 * This is the entry point for alarm execution
 */
class AlarmReceiver : BroadcastReceiver() {
    
    companion object {
        private const val TAG = "AlarmReceiver"
        const val EXTRA_ALARM_ID = "alarm_id"
        const val EXTRA_ALARM_TIME = "alarm_time"
        const val EXTRA_MISSION_TYPE = "mission_type"
        const val EXTRA_DIFFICULTY = "difficulty"
        const val EXTRA_GENTLE_ENABLED = "gentle_enabled"
        const val EXTRA_GENTLE_DURATION_MS = "gentle_duration_ms"
        private const val FALLBACK_CHANNEL_ID = "alarm_fallback_channel"
        private const val FALLBACK_NOTIFICATION_ID_OFFSET = 20_000
    }
    
    override fun onReceive(context: Context, intent: Intent) {
        Log.d(TAG, "Alarm triggered!")
        
        val alarmId = intent.getIntExtra(EXTRA_ALARM_ID, -1)
        val alarmTime = intent.getLongExtra(EXTRA_ALARM_TIME, 0)
        val missionType = intent.getStringExtra(EXTRA_MISSION_TYPE) ?: "math"
        val difficulty = intent.getIntExtra(EXTRA_DIFFICULTY, 3)
        val gentleEnabled = intent.getBooleanExtra(EXTRA_GENTLE_ENABLED, false)
        val gentleDurationMs = intent.getIntExtra(EXTRA_GENTLE_DURATION_MS, 0)
        
        if (alarmId == -1) {
            Log.e(TAG, "Invalid alarm ID received")
            return
        }
        
        Log.d(TAG, "Processing alarm #$alarmId at $alarmTime")

        // The alarm is ringing, so the smart-alarm sensor service must stop or
        // it could fire the same alarm a second time. Any pending wake-up check
        // or stale snooze for this alarm is stale too.
        SleepTrackingService.stop(context)
        WakeUpCheck.cancel(context, alarmId)
        AlarmScheduler.cancelSnooze(context, alarmId)
        
        // Start the foreground service to handle alarm
        val serviceIntent = Intent(context, AlarmService::class.java).apply {
            putExtra(EXTRA_ALARM_ID, alarmId)
            putExtra(EXTRA_ALARM_TIME, alarmTime)
            putExtra(EXTRA_MISSION_TYPE, missionType)
            putExtra(EXTRA_DIFFICULTY, difficulty)
            putExtra(EXTRA_GENTLE_ENABLED, gentleEnabled)
            putExtra(EXTRA_GENTLE_DURATION_MS, gentleDurationMs)
        }
        
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(serviceIntent)
            } else {
                context.startService(serviceIntent)
            }
        } catch (e: IllegalStateException) {
            // Android 12+ throws ForegroundServiceStartNotAllowedException (an
            // IllegalStateException) when the app is restricted. Losing the
            // alarm is worse than a degraded notification, so fall back to a
            // full-screen notification that opens the ring screen (#97).
            Log.e(TAG, "Could not start alarm service; posting fallback notification", e)
            showFallbackNotification(context, alarmId, missionType, difficulty)
        }

        // The UI is opened by AlarmService's full-screen-intent notification.
        // Starting an Activity directly from a background broadcast is blocked
        // on Android 10+ and created a second, racy launch path (#34).
    }

    /** High-priority notification when the foreground service cannot start (#97). */
    private fun showFallbackNotification(
        context: Context,
        alarmId: Int,
        missionType: String,
        difficulty: Int,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
            manager.createNotificationChannel(
                android.app.NotificationChannel(
                    FALLBACK_CHANNEL_ID,
                    "Ringing alarm fallback",
                    android.app.NotificationManager.IMPORTANCE_HIGH,
                ).apply { description = "Shown if the alarm service cannot start" }
            )
        }
        val ringIntent = Intent(context, AlarmRingActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_NO_HISTORY
            putExtra(EXTRA_ALARM_ID, alarmId)
            putExtra(EXTRA_MISSION_TYPE, missionType)
            putExtra(EXTRA_DIFFICULTY, difficulty)
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            alarmId,
            ringIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = androidx.core.app.NotificationCompat.Builder(context, FALLBACK_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle("Alarm ringing")
            .setContentText("Tap to dismiss the alarm")
            .setPriority(androidx.core.app.NotificationCompat.PRIORITY_MAX)
            .setCategory(androidx.core.app.NotificationCompat.CATEGORY_ALARM)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .setFullScreenIntent(pendingIntent, true)
            .build()
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager)
            .notify(FALLBACK_NOTIFICATION_ID_OFFSET + alarmId, notification)
    }
}

/**
 * AlarmScheduler - Utility class to schedule alarms using AlarmManager
 */
object AlarmScheduler {
    private const val TAG = "AlarmScheduler"

    // Snooze intents use their own request-code offset so a snooze never
    // overwrites the alarm's own PendingIntent (or its next repeat).
    const val SNOOZE_REQUEST_CODE_OFFSET = 4_000_000
    
    /**
     * Schedule an exact alarm that will wake the device from Doze mode
     * Uses setAlarmClock() for maximum reliability
     */
    fun scheduleAlarm(
        context: Context,
        alarmId: Int,
        triggerTime: Long,
        missionType: String,
        difficulty: Int,
        gentleEnabled: Boolean = false,
        gentleDurationMs: Int = 0,
        smartAlarmEnabled: Boolean = false,
        smartAlarmWindowMinutes: Int = 0,
        repeatDays: List<Int> = emptyList()
    ): Boolean {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        // Check if we have permission to schedule exact alarms (Android 12+).
        // Report the refusal to the caller instead of dropping it silently, so
        // Dart can roll the alarm back rather than listing it as armed (#5).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (!alarmManager.canScheduleExactAlarms()) {
                Log.w(TAG, "Cannot schedule exact alarms - permission denied")
                return false
            }
        }
        
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            putExtra(AlarmReceiver.EXTRA_ALARM_ID, alarmId)
            putExtra(AlarmReceiver.EXTRA_ALARM_TIME, triggerTime)
            putExtra(AlarmReceiver.EXTRA_MISSION_TYPE, missionType)
            putExtra(AlarmReceiver.EXTRA_DIFFICULTY, difficulty)
            putExtra(AlarmReceiver.EXTRA_GENTLE_ENABLED, gentleEnabled)
            putExtra(AlarmReceiver.EXTRA_GENTLE_DURATION_MS, gentleDurationMs)
        }
        
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            alarmId,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        
        // Create AlarmClockInfo for display in system UI
        val alarmClockInfo = AlarmManager.AlarmClockInfo(
            triggerTime,
            pendingIntent
        )
        
        // Use setAlarmClock() - this is THE ONLY method that guarantees
        // device wake from deep Doze mode
        alarmManager.setAlarmClock(alarmClockInfo, pendingIntent)

        // Persist natively so BootReceiver can re-arm after a reboot without
        // opening Flutter or Isar (#11).
        NativeAlarmStore.save(
            context,
            StoredAlarm(
                alarmId = alarmId,
                triggerTime = triggerTime,
                missionType = missionType,
                difficulty = difficulty,
                gentleEnabled = gentleEnabled,
                gentleDurationMs = gentleDurationMs,
                smartAlarmEnabled = smartAlarmEnabled,
                smartAlarmWindowMinutes = smartAlarmWindowMinutes,
                repeatDays = repeatDays,
            )
        )

        Log.d(TAG, "Alarm #$alarmId scheduled for ${java.util.Date(triggerTime)}")

        // A smart alarm needs the accelerometer running before the alarm is
        // due, so schedule a second alarm that opens the wake-up window.
        if (smartAlarmEnabled && smartAlarmWindowMinutes > 0) {
            scheduleTrackingStart(
                context = context,
                alarmId = alarmId,
                triggerTime = triggerTime,
                missionType = missionType,
                difficulty = difficulty,
                windowMinutes = smartAlarmWindowMinutes
            )
        } else {
            cancelTrackingStart(context, alarmId)
        }

        return true
    }

    /**
     * Start SleepTrackingService when [triggerTime]'s smart-alarm window opens.
     *
     * Uses an ordinary (non-clock) alarm: missing the exact second is fine here,
     * and it must not occupy a setAlarmClock slot.
     */
    fun scheduleTrackingStart(
        context: Context,
        alarmId: Int,
        triggerTime: Long,
        missionType: String,
        difficulty: Int,
        windowMinutes: Int
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val earliestFireTime = triggerTime - windowMinutes * 60_000L

        val intent = Intent(context, SleepTrackingReceiver::class.java).apply {
            putExtra(SleepTrackingReceiver.EXTRA_ALARM_ID, alarmId)
            putExtra(SleepTrackingReceiver.EXTRA_TRIGGER_TIME, triggerTime)
            putExtra(SleepTrackingReceiver.EXTRA_EARLIEST_FIRE_TIME, earliestFireTime)
            putExtra(SleepTrackingReceiver.EXTRA_MISSION_TYPE, missionType)
            putExtra(SleepTrackingReceiver.EXTRA_DIFFICULTY, difficulty)
        }

        val pendingIntent = PendingIntent.getBroadcast(
            context,
            alarmId + SleepTrackingReceiver.REQUEST_CODE_OFFSET,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, earliestFireTime, pendingIntent)

        Log.d(TAG, "Smart-alarm tracking for #$alarmId starts at ${java.util.Date(earliestFireTime)}")
    }

    /** Cancel the tracking-start alarm scheduled by [scheduleTrackingStart]. */
    fun cancelTrackingStart(context: Context, alarmId: Int) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        val intent = Intent(context, SleepTrackingReceiver::class.java)
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            alarmId + SleepTrackingReceiver.REQUEST_CODE_OFFSET,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        alarmManager.cancel(pendingIntent)
        pendingIntent.cancel()
    }
    
    /**
     * Cancel a scheduled alarm
     */
    fun cancelAlarm(context: Context, alarmId: Int) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        
        val intent = Intent(context, AlarmReceiver::class.java)
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            alarmId,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        
        alarmManager.cancel(pendingIntent)
        pendingIntent.cancel()

        // A cancelled alarm must not come back after the next reboot (#11).
        NativeAlarmStore.remove(context, alarmId)

        // The tracking-start alarm is a separate PendingIntent; leaving it
        // behind would start the sensor service for a cancelled alarm.
        cancelTrackingStart(context, alarmId)

        // A disabled or deleted alarm must not re-ring through a wake-up check
        // or a pending snooze.
        WakeUpCheck.cancel(context, alarmId)
        cancelSnooze(context, alarmId)

        Log.d(TAG, "Alarm #$alarmId cancelled")
    }

    /**
     * Schedule a snooze ring through AlarmManager.
     *
     * A local notification cannot wake a killed app reliably, and sharing the
     * alarm's PendingIntent would overwrite tomorrow's repeating occurrence.
     */
    fun scheduleSnooze(
        context: Context,
        alarmId: Int,
        triggerTime: Long,
        missionType: String,
        difficulty: Int,
        gentleEnabled: Boolean = false,
        gentleDurationMs: Int = 0,
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        val intent = Intent(context, AlarmReceiver::class.java).apply {
            putExtra(AlarmReceiver.EXTRA_ALARM_ID, alarmId)
            putExtra(AlarmReceiver.EXTRA_ALARM_TIME, triggerTime)
            putExtra(AlarmReceiver.EXTRA_MISSION_TYPE, missionType)
            putExtra(AlarmReceiver.EXTRA_DIFFICULTY, difficulty)
            putExtra(AlarmReceiver.EXTRA_GENTLE_ENABLED, gentleEnabled)
            putExtra(AlarmReceiver.EXTRA_GENTLE_DURATION_MS, gentleDurationMs)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            alarmId + SNOOZE_REQUEST_CODE_OFFSET,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val showIntent = PendingIntent.getActivity(
            context,
            alarmId + SNOOZE_REQUEST_CODE_OFFSET,
            Intent(context, AlarmRingActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        alarmManager.setAlarmClock(
            AlarmManager.AlarmClockInfo(triggerTime, showIntent),
            pendingIntent,
        )
        Log.d(TAG, "Alarm #$alarmId snoozed until ${java.util.Date(triggerTime)}")
    }

    /** Cancel a pending snooze for [alarmId]. */
    fun cancelSnooze(context: Context, alarmId: Int) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            alarmId + SNOOZE_REQUEST_CODE_OFFSET,
            Intent(context, AlarmReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        alarmManager.cancel(pendingIntent)
        pendingIntent.cancel()
    }

}
