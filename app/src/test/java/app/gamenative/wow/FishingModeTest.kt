package app.gamenative.wow

import android.content.Context
import android.content.pm.ActivityInfo
import app.gamenative.MainActivity
import app.gamenative.PrefManager
import app.gamenative.ui.screen.wow.largestScreenSize
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class FishingModeTest {
    private val context: Context = RuntimeEnvironment.getApplication()

    @Before
    fun setUp() = PrefManager.init(context)

    @After
    fun tearDown() {
        FishingMode.setWanted(context, false)
        ready(false)
    }

    private fun ready(value: Boolean) = FishingMode::class.java.getDeclaredField("ready").apply { isAccessible = true }.setBoolean(null, value)

    @Test
    fun offByDefaultAndTheGameStartsAsBefore() {
        assertFalse(FishingMode.wanted(context))
        FishingMode.gameStarts(context)
        assertFalse(FishingMode.ready)
        assertEquals("1466x628", GameScreen.startSize(context, "1466x628"))
    }

    @Test
    fun theGameStartsWithRoomForBothWays() {
        ready(true)
        val (width, height) = GameScreen.startSize(context, "1466x628").split("x").map { it.toInt() }
        assertEquals(width, height)
        assertEquals(largestScreenSize("1466x628").substringBefore('x').toInt(), width)
    }

    /** MainActivity's own rule, without the rest of its start. */
    @Test
    fun onlyTheModeTurnsTheScreenUpright() {
        val activity = Robolectric.buildActivity(MainActivity::class.java).get()
        val apply = MainActivity::class.java.getDeclaredMethod("setOrientationTo", java.util.EnumSet::class.java).apply { isAccessible = true }
        fun turn() = activity.also { apply.invoke(it, PrefManager.allowedOrientation) }.requestedOrientation
        val before = turn()
        ready(true)
        assertEquals("the setting alone turns nothing", before, turn())
        FishingMode.set(true)
        assertEquals(ActivityInfo.SCREEN_ORIENTATION_PORTRAIT, turn())
        FishingMode.set(false)
        assertEquals(before, turn())
    }
}
