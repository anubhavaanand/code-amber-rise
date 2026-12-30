package com.rise.app

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.RingtoneManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat

/**
 * Wake-up check: a few minutes after an alarm is dismissed, confirm the user
 * is actually still awake.
 *
 * The check runs on AlarmManager rather than a Flutter scheduled notification
 * because the Flutter process may already be gone by then. If the user does
 * not tap "I'm awake", the alarm rings again through the normal AlarmReceiver
 * path.
 */
object WakeUpCheck {
    private const val TAG = "WakeUpCheck"

    const val EXTRA_ALARM_ID = "alarm_id"
    const val EXTRA_MISSION_TYPE = "mission_type"
    const val EXTRA_DIFFICULTY = "difficulty"

    // Request codes are offset from the alarm's own code so they never collide
    // with the nominal alarm or the smart-alarm tracking start.
    const val REQUEST_CODE_CHECK_OFFSET = 2_000_000
    const val REQUEST_CODE_RERING_OFFSET = 3_000_000

    const val NOTIFICATION_ID_OFFSET = 30_000
    const val CHANNEL_ID = "wake_up_check_channel"

    /** How long the user has to confirm before the alarm rings again. */
    const val CONFIRM_WINDOW_MS = 60_000L

    /** Schedule the "are you still awake?" check [delayMs] from now. */
    fun schedule(
        context: Context,
        alarmId: Int,
        missionType: String,
        difficulty: Int,
        delayMs: Long,
    ) {
        cancel(context, alarmId)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val at = System.currentTimeMillis() + delayMs.coerceAtLeast(1_000L)

        val intent = Intent(context, WakeUpCheckReceiver::class.java).apply {
            putExtra(EXTRA_ALARM_ID, alarmId)
            putExtra(EXTRA_MISSION_TYPE, missionType)
            putExtra(EXTRA_DIFFICULTY, difficulty)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            alarmId + REQUEST_CODE_CHECK_OFFSET,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        setExactOrInexact(alarmManager, at, pendingIntent)
        Log.d(TAG, "Wake-up check for #$alarmId scheduled in ${delayMs / 1000}s")
    }

    /**
     * The user failed to confirm. Arm the alarm to ring again shortly, using
     * setAlarmClock so the device is woken and the launch is not blocked by
     * background-activity limits.
     */
    fun scheduleRering(
        context: Context,
        alarmId: Int,
        missionType: String,
        difficulty: Int,
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val at = System.currentTimeMillis() + CONFIRM_WINDOW_MS

        val intent = Intent(context, AlarmReceiver::class.java).apply {
            putExtra(AlarmReceiver.EXTRA_ALARM_ID, alarmId)
            putExtra(AlarmReceiver.EXTRA_ALARM_TIME, at)
            putExtra(AlarmReceiver.EXTRA_MISSION_TYPE, missionType)
            putExtra(AlarmReceiver.EXTRA_DIFFICULTY, difficulty)
            putExtra(AlarmReceiver.EXTRA_GENTLE_ENABLED, false)
            putExtra(AlarmReceiver.EXTRA_GENTLE_DURATION_MS, 0)
        }
        val broadcast = PendingIntent.getBroadcast(
            context,
            alarmId + REQUEST_CODE_RERING_OFFSET,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val showIntent = PendingIntent.getActivity(
            context,
            alarmId + REQUEST_CODE_RERING_OFFSET,
            Intent(context, AlarmRingActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        alarmManager.setAlarmClock(
            AlarmManager.AlarmClockInfo(at, showIntent),
            broadcast,
        )
        Log.d(TAG, "Alarm #$alarmId will ring again in ${CONFIRM_WINDOW_MS / 1000}s")
    }

    /** Cancel everything pending for [alarmId] and remove its check notification. */
    fun cancel(context: Context, alarmId: Int) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        val checkIntent = Intent(context, WakeUpCheckReceiver::class.java)
        val check = PendingIntent.getBroadcast(
            context,
            alarmId + REQUEST_CODE_CHECK_OFFSET,
            checkIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        alarmManager.cancel(check)
        check.cancel()

        val reringIntent = Intent(context, AlarmReceiver::class.java)
        val rering = PendingIntent.getBroadcast(
            context,
            alarmId + REQUEST_CODE_RERING_OFFSET,
            reringIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        alarmManager.cancel(rering)
        rering.cancel()

        notificationManager(context).cancel(notificationId(alarmId))
    }

    fun notificationId(alarmId: Int): Int = NOTIFICATION_ID_OFFSET + alarmId

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Wake-up check",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Confirms you are awake after dismissing an alarm"
            enableVibration(true)
        }
        notificationManager(context).createNotificationChannel(channel)
    }

    fun showCheckNotification(
        context: Context,
        alarmId: Int,
        missionType: String,
        difficulty: Int,
    ) {
        ensureChannel(context)
        val notificationManager = notificationManager(context)

        val confirmIntent = Intent(context, WakeUpCheckConfirmReceiver::class.java).apply {
            putExtra(EXTRA_ALARM_ID, alarmId)
        }
        val confirmPendingIntent = PendingIntent.getBroadcast(
            context,
            alarmId + REQUEST_CODE_CHECK_OFFSET + 1,
            confirmIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle("Are you still awake?")
            .setContentText("Tap to confirm. The alarm rings again in 60 seconds.")
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION))
            .setVibrate(longArrayOf(0, 500, 250, 500))
            .setAutoCancel(true)
            .setContentIntent(confirmPendingIntent)
            .addAction(0, "I'm awake", confirmPendingIntent)
            .build()

        notificationManager.notify(notificationId(alarmId), notification)
    }

    private fun notificationManager(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun setExactOrInexact(
        alarmManager: AlarmManager,
        at: Long,
        pendingIntent: PendingIntent,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    at,
                    pendingIntent,
                )
                return
            } catch (e: SecurityException) {
                Log.w(TAG, "Exact alarm not permitted; falling back to inexact", e)
            }
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pendingIntent)
        } else {
            alarmManager.set(AlarmManager.RTC_WAKEUP, at, pendingIntent)
        }
    }
}

/** Fires when the "are you still awake?" check is due. */
class WakeUpCheckReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val alarmId = intent.getIntExtra(WakeUpCheck.EXTRA_ALARM_ID, -1)
        if (alarmId == -1) return

        val missionType = intent.getStringExtra(WakeUpCheck.EXTRA_MISSION_TYPE) ?: "math"
        val difficulty = intent.getIntExtra(WakeUpCheck.EXTRA_DIFFICULTY, 3)

        Log.d("WakeUpCheck", "Check due for #$alarmId; asking for confirmation")
        WakeUpCheck.showCheckNotification(context, alarmId, missionType, difficulty)
        WakeUpCheck.scheduleRering(context, alarmId, missionType, difficulty)
    }
}

/** Fires when the user taps the notification or its "I'm awake" action. */
class WakeUpCheckConfirmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val alarmId = intent.getIntExtra(WakeUpCheck.EXTRA_ALARM_ID, -1)
        if (alarmId == -1) return
        Log.d("WakeUpCheck", "User confirmed awake for #$alarmId")
        WakeUpCheck.cancel(context, alarmId)
    }
}
