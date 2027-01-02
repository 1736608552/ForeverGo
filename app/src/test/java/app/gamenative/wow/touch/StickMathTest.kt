package app.gamenative.wow.touch

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StickMathTest {
    private val dz = 0.25f

    @Test fun forwardPastDeadzone() = assertEquals(setOf(Dir.FWD), StickMath.keys(StickMath.vector(0f, -50f, 100f), dz))

    @Test fun moveSteerRmbOnlyWhileMovingInTouchMode() {
        assertTrue(StickMath.steerRmbHeld(true, true, true, false))
        assertTrue(StickMath.steerRmbHeld(true, true, false, true))
        assertTrue(StickMath.steerRmbHeld(true, true, true, true))
        assertFalse("stopped and not auto-running", StickMath.steerRmbHeld(true, true, false, false))
        assertFalse("disabled in settings", StickMath.steerRmbHeld(false, true, true, true))
        assertFalse("controller / desktop session mode", StickMath.steerRmbHeld(true, false, true, true))
    }

    @Test fun upRightDiagonalGivesTwoKeys() = assertEquals(setOf(Dir.FWD, Dir.RIGHT), StickMath.keys(StickMath.vector(50f, -50f, 100f), dz))

    @Test fun backLeftDiagonal() = assertEquals(setOf(Dir.BACK, Dir.LEFT), StickMath.keys(StickMath.vector(-50f, 50f, 100f), dz))

    @Test fun insideDeadzoneIsEmpty() = assertEquals(emptySet<Dir>(), StickMath.keys(StickMath.vector(0f, -10f, 100f), dz))

    @Test fun pureRightHasNoForward() = assertEquals(setOf(Dir.RIGHT), StickMath.keys(StickMath.vector(60f, -10f, 100f), dz))

    @Test fun vectorClampsButKeepsRaw() {
        val s = StickMath.vector(0f, -170f, 100f)
        assertEquals(1f, s.y, 1e-4f)
        assertEquals(1.7f, s.rawMag, 1e-4f)
    }

    @Test fun autorun() {
        val min = TouchSpec.AUTORUN_RAW_MAG
        val cone = TouchSpec.AUTORUN_CONE_DEG
        assertTrue(StickMath.isAutorunRelease(StickMath.vector(0f, -240f, 100f), min, cone))
        assertFalse(StickMath.isAutorunRelease(StickMath.vector(0f, -170f, 100f), min, cone))
        assertFalse(StickMath.isAutorunRelease(StickMath.vector(120f, -120f, 100f), min, cone))
        assertFalse(StickMath.isAutorunRelease(StickMath.vector(0f, -100f, 100f), min, cone))
        assertFalse(StickMath.isAutorunRelease(StickMath.vector(0f, 170f, 100f), min, cone))
    }

    @Test fun badgeSitsAboveCentre() = assertEquals(-190f, StickMath.badgeOffsetY(100f, 1.9f), 1e-3f)

    @Test fun inBadgeHitTest() {
        assertTrue(StickMath.inBadge(0f, -190f, 100f, 1.9f, 40f))
        assertTrue(StickMath.inBadge(30f, -170f, 100f, 1.9f, 40f))
        assertFalse(StickMath.inBadge(0f, -100f, 100f, 1.9f, 40f))
        assertFalse(StickMath.inBadge(100f, -190f, 100f, 1.9f, 40f))
    }

    @Test fun showsLockOnceForwardPastRing() {
        val cone = TouchSpec.AUTORUN_CONE_DEG
        assertTrue(StickMath.showsLock(StickMath.vector(0f, -110f, 100f), 1f, cone))
        assertFalse(StickMath.showsLock(StickMath.vector(0f, -90f, 100f), 1f, cone))
        assertFalse(StickMath.showsLock(StickMath.vector(110f, 0f, 100f), 1f, cone))
    }

    @Test fun armedByBadgeBeforeRawMag() {
        val cone = TouchSpec.AUTORUN_CONE_DEG
        val s = StickMath.vector(0f, -150f, 100f)
        assertFalse(StickMath.isArmed(s, 0f, -150f, 100f, 1.9f, 10f, 1.6f, cone))
        assertTrue(StickMath.isArmed(s, 0f, -150f, 100f, 1.9f, 45f, 1.6f, cone))
        assertTrue(StickMath.isArmed(StickMath.vector(0f, -170f, 100f), 0f, -170f, 100f, 1.9f, 10f, 1.6f, cone))
    }

    @Test fun zeroDeadzoneAtRestIsCentredNotNaN() = assertEquals(0f to 0f, StickMath.rescale(0f, 0f, 0f))

    @Test fun zeroDeadzonePassesThrough() = assertEquals(0.3f to 0.4f, StickMath.rescale(0.3f, 0.4f, 0f))

    @Test fun deadzoneRescalesFromZero() {
        assertEquals(0f to 0f, StickMath.rescale(0f, 0.2f, 0.2f))
        val (x, y) = StickMath.rescale(0f, 0.6f, 0.2f)
        assertEquals(0f, x, 1e-6f)
        assertEquals(0.5f, y, 1e-6f)
        assertEquals(1f, StickMath.rescale(0f, 1f, 0.2f).second, 1e-6f)
    }

    @Test fun defaultDeadzoneIsZeroWithinTheSettingRange() {
        assertEquals(0f, TouchSpec.STICK_DEADZONE)
        assertTrue(TouchSpec.STICK_DEADZONE_MAX == 0.2f)
    }

    @Test fun wasdHysteresisStopsChatteringAtOneThreshold() {
        val enter = TouchSpec.STICK_WASD_ENTER
        val exit = TouchSpec.STICK_WASD_EXIT
        assertTrue(enter > exit)
        // Press needs ENTER; a value between exit and enter does nothing when no key is down.
        assertEquals(emptySet<Dir>(), StickMath.wasdKeys(0f, 0.25f, emptySet(), enter, exit))
        val held = StickMath.wasdKeys(0f, 0.35f, emptySet(), enter, exit)
        assertEquals(setOf(Dir.FWD), held)
        // A held key survives while the axis stays above EXIT, even below ENTER.
        assertEquals(setOf(Dir.FWD), StickMath.wasdKeys(0f, 0.25f, held, enter, exit))
        assertEquals(setOf(Dir.FWD), StickMath.wasdKeys(0f, 0.20f, held, enter, exit))
        // Below EXIT it releases.
        assertEquals(emptySet<Dir>(), StickMath.wasdKeys(0f, 0.17f, held, enter, exit))
        // Flipping direction needs ENTER, so a thumb crossing zero cannot ping-pong W/S or A/D.
        assertEquals(emptySet<Dir>(), StickMath.wasdKeys(0f, -0.25f, held, enter, exit))
        assertEquals(setOf(Dir.BACK), StickMath.wasdKeys(0f, -0.35f, held, enter, exit))
    }

    @Test fun wasdBothAxesWithHysteresis() {
        val enter = TouchSpec.STICK_WASD_ENTER
        val exit = TouchSpec.STICK_WASD_EXIT
        val held = StickMath.wasdKeys(0.6f, 0.6f, emptySet(), enter, exit)
        assertEquals(setOf(Dir.FWD, Dir.RIGHT), held)
        assertEquals(setOf(Dir.RIGHT), StickMath.wasdKeys(0.6f, 0.1f, held, enter, exit))
        assertEquals(emptySet<Dir>(), StickMath.wasdKeys(0.1f, 0.1f, held, enter, exit))
    }

    // One tick per push to the edge: a thumb wobbling on the ring stays tilted until it drops below 0.9.
    @Test fun fullTiltTicksOncePerPush() {
        val path = listOf(0.5f, 0.99f, 1f, 1.2f, 0.95f, 1.05f, 0.85f, 1f)
        assertTrue(StickMath.fullTilt(0.95f, true))
        assertFalse(StickMath.fullTilt(0.95f, false))
        var tilted = false
        val rising = path.count { mag -> val now = StickMath.fullTilt(mag, tilted); (now && !tilted).also { tilted = now } }
        assertEquals(2, rising)
    }
}
