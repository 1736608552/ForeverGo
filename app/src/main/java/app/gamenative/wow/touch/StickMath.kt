package app.gamenative.wow.touch

import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.sin

/** [x] and [y] are normalised to unit length (y up-positive); [rawMag] is the finger distance in stick radii, unclamped. */
data class Stick(val x: Float, val y: Float, val rawMag: Float)

enum class Dir { FWD, BACK, LEFT, RIGHT }

object StickMath {
    private val AXIS_SIN = sin(Math.toRadians(22.5)).toFloat()

    /** Move-steer: while moving with the stick or auto-running in touch mode, hold RMB so the run follows the camera and A/D strafe. */
    fun steerRmbHeld(moveEnabled: Boolean, inTouchMode: Boolean, wasdActive: Boolean, autoRun: Boolean) =
        moveEnabled && inTouchMode && (wasdActive || autoRun)

    /**
     * WASD with Schmitt hysteresis: a key already down survives until its axis falls below [exit], a new key needs [enter],
     * and flipping direction needs [enter]. Stops A/D/W/S from chattering at one threshold when a thumb rests near it,
     * which otherwise flickers the shared right button and shakes the camera / drops strafe.
     * [x]/[y] are unit-normalised, +y forward, +x right.
     */
    fun wasdKeys(x: Float, y: Float, held: Set<Dir>, enter: Float, exit: Float): Set<Dir> {
        val want = mutableSetOf<Dir>()
        axisKey(y, Dir.FWD, Dir.BACK, held, enter, exit)?.let(want::add)
        axisKey(x, Dir.RIGHT, Dir.LEFT, held, enter, exit)?.let(want::add)
        return want
    }

    private fun axisKey(v: Float, pos: Dir, neg: Dir, held: Set<Dir>, enter: Float, exit: Float): Dir? {
        val cur = if (pos in held) pos else if (neg in held) neg else null
        val same = cur != null && ((cur == pos && v > 0) || (cur == neg && v < 0))
        val threshold = if (same) exit else enter
        if (abs(v) <= threshold) return null
        return if (v > 0) pos else neg
    }

    /** The finger is at the ring edge; once there it stays tilted down to 0.9, so a thumb resting on the edge ticks once. */
    fun fullTilt(rawMag: Float, was: Boolean) = rawMag >= if (was) 0.9f else 1f

    /** Where the stick centres for a finger landing at ([downX], [downY]): there when floating, the fixed rest spot when [locked]. */
    fun origin(locked: Boolean, downX: Float, downY: Float, restX: Float, restY: Float) = if (locked) restX to restY else downX to downY

    /** [dyPx] is screen-down-positive, as delivered by MotionEvent. */
    fun vector(dxPx: Float, dyPx: Float, radiusPx: Float): Stick {
        val raw = hypot(dxPx, dyPx) / radiusPx
        if (raw == 0f) return Stick(0f, 0f, 0f)
        val scale = min(1f, 1f / raw) / radiusPx
        return Stick(dxPx * scale, -dyPx * scale, raw)
    }

    /** Analog output rescaled past [deadzone] so speed starts from zero; inside it (or at rest) the stick is centred. */
    fun rescale(x: Float, y: Float, deadzone: Float): Pair<Float, Float> {
        val mag = hypot(x, y)
        if (mag <= deadzone) return 0f to 0f
        val scale = (mag - deadzone) / (1f - deadzone) / mag
        return x * scale to y * scale
    }

    fun keys(stick: Stick, deadzone: Float): Set<Dir> {
        val (x, y) = stick
        val mag = hypot(x, y)
        if (mag < deadzone) return emptySet()
        val dirs = mutableSetOf<Dir>()
        if (abs(y) >= mag * AXIS_SIN) dirs += if (y > 0) Dir.FWD else Dir.BACK
        if (abs(x) >= mag * AXIS_SIN) dirs += if (x > 0) Dir.RIGHT else Dir.LEFT
        return dirs
    }

    fun isAutorunRelease(stick: Stick, rawMagMin: Float, coneDeg: Float): Boolean {
        val (x, y, raw) = stick
        if (raw < rawMagMin || y <= 0f) return false
        val offForwardDeg = Math.toDegrees(acos((y / hypot(x, y)).toDouble().coerceIn(-1.0, 1.0)))
        return offForwardDeg <= coneDeg
    }

    /** Badge centre offset from the stick centre, screen px (up is negative y). */
    fun badgeOffsetY(radiusPx: Float, dist: Float) = -radiusPx * dist

    /** [dxPx]/[dyPx]: finger offset from the stick centre, screen-down-positive. */
    fun inBadge(dxPx: Float, dyPx: Float, radiusPx: Float, dist: Float, badgeRadiusPx: Float) = hypot(dxPx, dyPx - badgeOffsetY(radiusPx, dist)) <= badgeRadiusPx

    fun showsLock(stick: Stick, showRawMin: Float, coneDeg: Float) = isAutorunRelease(stick, showRawMin, coneDeg)

    fun isArmed(stick: Stick, dxPx: Float, dyPx: Float, radiusPx: Float, dist: Float, badgeRadiusPx: Float, rawMagMin: Float, coneDeg: Float) =
        isAutorunRelease(stick, rawMagMin, coneDeg) || inBadge(dxPx, dyPx, radiusPx, dist, badgeRadiusPx)
}
