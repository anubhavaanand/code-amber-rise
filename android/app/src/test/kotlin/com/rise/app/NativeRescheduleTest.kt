package com.rise.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class NativeRescheduleTest {
    private fun at(year: Int, month: Int, day: Int, hour: Int, minute: Int): Long {
        val c = Calendar.getInstance(TimeZone.getTimeZone("UTC"))
        c.clear()
        c.set(year, month - 1, day, hour, minute, 0)
        return c.timeInMillis
    }

    private fun stored(trigger: Long, days: List<Int> = emptyList()) = StoredAlarm(
        alarmId = 1,
        triggerTime = trigger,
        missionType = "math",
        difficulty = 3,
        gentleEnabled = false,
        gentleDurationMs = 0,
        smartAlarmEnabled = false,
        smartAlarmWindowMinutes = 0,
        repeatDays = days,
    )

    private val utc get() = TimeZone.getTimeZone("UTC")

    @Test
    fun `one-time alarm in the future is kept`() {
        val now = at(2026, 1, 5, 6, 0) // Monday
        val trigger = at(2026, 1, 5, 7, 0)
        assertEquals(trigger, NativeReschedule.nextTrigger(stored(trigger), now, utc))
    }

    @Test
    fun `stale one-time alarm is dropped`() {
        val now = at(2026, 1, 5, 8, 0)
        val trigger = at(2026, 1, 5, 7, 0)
        assertNull(NativeReschedule.nextTrigger(stored(trigger), now, utc))
    }

    @Test
    fun `repeating alarm rings later today when its time has not passed`() {
        // Monday 06:00, alarm 07:00 on Mondays.
        val now = at(2026, 1, 5, 6, 0)
        val trigger = at(2026, 1, 5, 7, 0)
        assertEquals(trigger, NativeReschedule.nextTrigger(stored(trigger, listOf(0)), now, utc))
    }

    @Test
    fun `repeating alarm moves to next matching day when today has passed`() {
        // Monday 08:00, alarm 07:00 on Wednesdays (repeatDays 2).
        val now = at(2026, 1, 5, 8, 0)
        val trigger = at(2026, 1, 5, 7, 0)
        assertEquals(
            at(2026, 1, 7, 7, 0),
            NativeReschedule.nextTrigger(stored(trigger, listOf(2)), now, utc),
        )
    }

    @Test
    fun `repeating alarm skips an exact-now occurrence`() {
        // Monday 07:00 exactly, Monday repeat: strictly after now is next Monday.
        val now = at(2026, 1, 5, 7, 0)
        val trigger = at(2026, 1, 5, 7, 0)
        assertEquals(
            at(2026, 1, 12, 7, 0),
            NativeReschedule.nextTrigger(stored(trigger, listOf(0)), now, utc),
        )
    }
}
