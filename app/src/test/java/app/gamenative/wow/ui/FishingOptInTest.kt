package app.gamenative.wow.ui

import android.content.Context
import androidx.activity.ComponentDialog
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ApplicationProvider
import app.gamenative.PrefManager
import app.gamenative.wow.FishingMode
import app.gamenative.wow.ui.theme.ForeverGoTheme
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowDialog

private const val BOX = "I understand the risk and take responsibility"

/** The fishing mode's switch: on only with the box ticked, off at once. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "w891dp-h411dp-land-xhdpi")
class FishingOptInTest {
    @get:Rule
    val rule = createComposeRule()
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val row get() = rule.onNode(hasText("Fishing mode") and hasClickAction())
    private val warning get() = rule.onNodeWithText("This may break Blizzard's terms. We are not sure. You use it at your own risk.")
    private fun button(label: String) = rule.onNode(hasText(label) and hasClickAction())

    @Before
    fun setUp() {
        PrefManager.init(context)
        FishingMode.setWanted(context, false)
    }

    private fun show() = rule.setContent { ForeverGoTheme { Column(Modifier.verticalScroll(rememberScrollState())) { ControlsPane {} } } }

    @Test
    fun staysOffUnlessTheBoxIsTicked() {
        show()
        row.performScrollTo().performClick()
        warning.assertExists()
        button("Cancel").performClick()
        warning.assertDoesNotExist()
        assertFalse(FishingMode.wanted(context))

        row.performClick()
        button("Turn on").assertIsNotEnabled().performClick()
        assertFalse("not without the tick", FishingMode.wanted(context))
        button(BOX).performClick()
        button("Cancel").performClick()
        row.assertIsOff()
        assertFalse(FishingMode.wanted(context))

        // Back leaves it off too, and each time the box starts unticked.
        row.performClick()
        button(BOX).assertIsOff().performClick()
        rule.runOnUiThread { (ShadowDialog.getLatestDialog() as ComponentDialog).onBackPressedDispatcher.onBackPressed() }
        warning.assertDoesNotExist()
        assertFalse(FishingMode.wanted(context))

        row.performClick()
        warning.assertExists()
        button(BOX).assertIsOff().performClick()
        button("Turn on").performClick()
        row.assertIsOn()
        assertTrue(FishingMode.wanted(context))
    }

    @Test
    fun theStartSwitchShowsWithTheModeOnlyAndIsSaved() {
        val start = rule.onNode(hasText("Start game in fishing mode") and hasClickAction())
        show()
        start.assertDoesNotExist()
        row.performScrollTo().performClick()
        button(BOX).performClick()
        button("Turn on").performClick()
        start.performScrollTo().assertIsOff().performClick().assertIsOn()
        warning.assertDoesNotExist()
        assertTrue(FishingMode.startsGame(context))

        row.performScrollTo().performClick()
        start.assertDoesNotExist()
        assertFalse(FishingMode.startsGame(context))
    }

    @Test
    fun offAsksNothingAndAnOldChoiceStays() {
        FishingMode.setWanted(context, true)
        show()
        row.performScrollTo().assertIsOn().performClick()
        warning.assertDoesNotExist()
        row.assertIsOff()
        assertFalse(FishingMode.wanted(context))
    }
}
