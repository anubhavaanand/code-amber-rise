package com.rise.app

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.TimeZone

/**
 * Persistent store of the scheduling data needed to re-arm alarms natively,
 * without opening Flutter or Isar. Boot rescheduling reads this (#11), so it
 * must contain every field AlarmManager needs to arm the alarm and its
 * smart-alarm tracking window.
 */
data class StoredAlarm(
    val alarmId: Int,
    val triggerTime: Long,
    val missionType: String,
    val difficulty: Int,
    val gentleEnabled: Boolean,
    val gentleDurationMs: Int,
    val smartAlarmEnabled: Boolean,
    val smartAlarmWindowMinutes: Int,
    val repeatDays: List<Int>, // 0=Mon..6=Sun, empty = one-time
)

object NativeAlarmStore {
    private const val PREFS = "native_alarm_store"

    /**
     * Use device-protected storage so BootReceiver can read the alarm list
     * after LOCKED_BOOT_COMPLETED, before the user unlocks the device (#201).
     */
    private fun prefs(context: Context): SharedPreferences =
        context.createDeviceProtectedStorageContext()
            .getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun save(context: Context, alarm: StoredAlarm) {
        val all = load(context).toMutableMap()
        all[alarm.alarmId] = alarm
        write(context, all)
    }

    fun remove(context: Context, alarmId: Int) {
        val all = load(context).toMutableMap()
        if (all.remove(alarmId) != null) write(context, all)
    }

    fun loadAll(context: Context): List<StoredAlarm> = load(context).values.toList()

    private fun load(context: Context): Map<Int, StoredAlarm> {
        val raw = prefs(context).getString("alarms", "[]") ?: "[]"
        val result = mutableMapOf<Int, StoredAlarm>()
        try {
            val array = JSONArray(raw)
            for (i in 0 until array.length()) {
                val o = array.getJSONObject(i)
                val daysArray = o.optJSONArray("repeatDays") ?: JSONArray()
                val days = (0 until daysArray.length()).map { daysArray.getInt(it) }
                val alarm = StoredAlarm(
                    alarmId = o.getInt("alarmId"),
                    triggerTime = o.getLong("triggerTime"),
                    missionType = o.optString("missionType", "math"),
                    difficulty = o.optInt("difficulty", 3),
                    gentleEnabled = o.optBoolean("gentleEnabled", false),
                    gentleDurationMs = o.optInt("gentleDurationMs", 0),
                    smartAlarmEnabled = o.optBoolean("smartAlarmEnabled", false),
                    smartAlarmWindowMinutes = o.optInt("smartAlarmWindowMinutes", 0),
                    repeatDays = days,
                )
                result[alarm.alarmId] = alarm
            }
        } catch (_: Exception) {
            // Corrupt store: start empty rather than crash boot rescheduling.
        }
        return result
    }

    private fun write(context: Context, alarms: Map<Int, StoredAlarm>) {
        val array = JSONArray()
        for (a in alarms.values) {
            val o = JSONObject()
            o.put("alarmId", a.alarmId)
            o.put("triggerTime", a.triggerTime)
            o.put("missionType", a.missionType)
            o.put("difficulty", a.difficulty)
            o.put("gentleEnabled", a.gentleEnabled)
            o.put("gentleDurationMs", a.gentleDurationMs)
            o.put("smartAlarmEnabled", a.smartAlarmEnabled)
            o.put("smartAlarmWindowMinutes", a.smartAlarmWindowMinutes)
            o.put("repeatDays", JSONArray(a.repeatDays))
            array.put(o)
        }
        prefs(context).edit().putString("alarms", array.toString()).apply()
    }
}

/**
 * Pure computation of the trigger instant boot rescheduling arms.
 * Kept free of Android types so it is testable in plain JUnit.
 */
object NativeReschedule {
    /**
     * The next trigger for a stored alarm after [now], or null when a
     * one-time alarm is already in the past and should be dropped.
     */
    fun nextTrigger(
        stored: StoredAlarm,
        now: Long,
        timeZone: TimeZone = TimeZone.getDefault(),
    ): Long? {
        if (stored.repeatDays.isEmpty()) {
            return if (stored.triggerTime > now) stored.triggerTime else null
        }
        val cal = Calendar.getInstance(timeZone)
        cal.timeInMillis = stored.triggerTime
        val hour = cal.get(Calendar.HOUR_OF_DAY)
        val minute = cal.get(Calendar.MINUTE)

        // Start from today at the stored wall-clock time.
        cal.timeInMillis = now
        cal.set(Calendar.HOUR_OF_DAY, hour)
        cal.set(Calendar.MINUTE, minute)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)

        // Strictly after now: a candidate at or before now moves to tomorrow.
        var candidate = cal.timeInMillis
        if (candidate <= now) {
            cal.add(Calendar.DAY_OF_MONTH, 1)
            candidate = cal.timeInMillis
        }

        // repeatDays uses 0=Mon..6=Sun; Calendar.DAY_OF_WEEK is 1=Sun..7=Sat.
        for (i in 0 until 7) {
            val weekday = (cal.get(Calendar.DAY_OF_WEEK) + 5) % 7 // Mon=0..Sun=6
            if (stored.repeatDays.contains(weekday)) {
                return candidate
            }
            cal.add(Calendar.DAY_OF_MONTH, 1)
            candidate = cal.timeInMillis
        }
        return candidate
    }
}
