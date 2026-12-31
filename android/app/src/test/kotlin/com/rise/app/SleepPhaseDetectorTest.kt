package com.rise.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * JUnit tests for the Kotlin port of `SleepPhaseDetector`.
 *
 * Mirrors the behavior of the Dart tests in
 * `test/sleep_phase_detector_test.dart`.
 */
class SleepPhaseDetectorTest {
    private lateinit var detector: SleepPhaseDetector

    @Before
    fun setUp() {
        detector = SleepPhaseDetector()
    }

    @Test
    fun `reports unknown until 12 points have been collected`() {
        // 12 points at 10 s each = 2 minutes.
        for (i in 0 until 11) {
            assertEquals(SleepPhaseDetector.Phase.UNKNOWN, detector.addSample(9.8))
        }
        assertEquals(SleepPhaseDetector.Phase.DEEP_SLEEP, detector.addSample(9.8))
    }

    @Test
    fun `reports deep sleep while the phone is completely still`() {
        for (i in 0 until 120) {
            detector.addSample(9.8)
        }
        assertEquals(SleepPhaseDetector.Phase.DEEP_SLEEP, detector.currentPhase)
    }

    @Test
    fun `reports light sleep when movement occurs every 6th point`() {
        for (i in 0 until 120) {
            val magnitude = if (i % 6 == 5) 21.8 else 9.8
            detector.addSample(magnitude)
        }
        assertEquals(SleepPhaseDetector.Phase.LIGHT_SLEEP, detector.currentPhase)
    }

    @Test
    fun `a single missing sample does not change the phase`() {
        for (i in 0 until 60) {
            detector.addSample(9.8)
        }
        assertEquals(SleepPhaseDetector.Phase.DEEP_SLEEP, detector.currentPhase)

        // A negative magnitude marks a missing sample.
        assertEquals(SleepPhaseDetector.Phase.DEEP_SLEEP, detector.addSample(-1.0))
    }

    @Test
    fun `resets to unknown when more than 90% of the window is missing`() {
        for (i in 0 until 60) {
            detector.addSample(9.8)
        }
        assertEquals(SleepPhaseDetector.Phase.DEEP_SLEEP, detector.currentPhase)

        // 30 missing samples in a row - the 5 minute missing ratio reaches 1.0,
        // which is above the 0.9 threshold, so the detector resets.
        for (i in 0 until 30) {
            detector.addSample(-1.0)
        }

        assertEquals(SleepPhaseDetector.Phase.UNKNOWN, detector.currentPhase)
        assertEquals(0, detector.pointCount)
    }

    @Test
    fun `the movement intensity setting changes when deep sleep ends`() {
        // Moderate movement: a deviation of 8 m/s^2 normalizes to
        // v = sqrt(8) = 2.83, which is above the "some activity" threshold
        // (2.5) but below the "high activity" threshold (3.3).
        //
        // That isolates the long (5 minute) window: one "some activity" point
        // is enough to leave deep sleep with the strictest sensitivity
        // (sensitivityChecks = 1) but not with the default (3).
        fun lightSleepPoints(d: SleepPhaseDetector): Int {
            var count = 0
            for (i in 0 until 300) {
                val magnitude = if (i % 30 == 29) 17.8 else 9.8
                d.addSample(magnitude)
                if (d.currentPhase == SleepPhaseDetector.Phase.LIGHT_SLEEP) count++
            }
            return count
        }

        val responsive = SleepPhaseDetector(
            sensitivity = SleepPhaseDetector.MovementSensitivity.RESPONSIVE,
        )
        val strict = SleepPhaseDetector(
            sensitivity = SleepPhaseDetector.MovementSensitivity.STRICT,
        )

        assertTrue("responsive should have some light sleep points", lightSleepPoints(responsive) > 0)
        assertEquals("strict should have 0 light sleep points", 0, lightSleepPoints(strict))
    }
}
