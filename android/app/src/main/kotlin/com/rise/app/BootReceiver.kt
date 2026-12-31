package com.rise.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * BootReceiver - Reschedules all alarms after device boot.
 * Reschedules natively from [NativeAlarmStore] without launching an Activity
 * or Flutter: background Activity starts are blocked on Android 10+ and the
 * Flutter engine/Isar cannot open from a boot broadcast (#11).
 */
class BootReceiver : BroadcastReceiver() {

    companion object {
        private const val TAG = "BootReceiver"
        const val ACTION_RESCHEDULE = "com.rise.app.RESCHEDULE_ALARMS"
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_LOCKED_BOOT_COMPLETED,
            Intent.ACTION_BOOT_COMPLETED,
            "android.intent.action.QUICKBOOT_POWERON" -> {
                Log.d(TAG, "Device boot detected - rescheduling alarms natively")
                rescheduleAlarms(context.applicationContext)
            }

            ACTION_RESCHEDULE -> {
                Log.d(TAG, "Manual reschedule requested")
                rescheduleAlarms(context.applicationContext)
            }
        }
    }

    private fun rescheduleAlarms(context: Context) {
        val now = System.currentTimeMillis()
        for (stored in NativeAlarmStore.loadAll(context)) {
            val next = NativeReschedule.nextTrigger(stored, now)
            if (next == null) {
                // One-time alarm whose time already passed while the device
                // was off: drop it instead of firing it the moment it is armed.
                NativeAlarmStore.remove(context, stored.alarmId)
                Log.d(TAG, "Dropping stale alarm #${stored.alarmId}")
                continue
            }
            val armed = AlarmScheduler.scheduleAlarm(
                context = context,
                alarmId = stored.alarmId,
                triggerTime = next,
                missionType = stored.missionType,
                difficulty = stored.difficulty,
                gentleEnabled = stored.gentleEnabled,
                gentleDurationMs = stored.gentleDurationMs,
                smartAlarmEnabled = stored.smartAlarmEnabled,
                smartAlarmWindowMinutes = stored.smartAlarmWindowMinutes,
                repeatDays = stored.repeatDays,
            )
            if (!armed) {
                Log.w(TAG, "Could not re-arm alarm #${stored.alarmId}")
            }
        }
    }
}
