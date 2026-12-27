package app.gamenative.wow

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import app.gamenative.PluviaApp
import app.gamenative.PrefManager
import app.gamenative.events.AndroidEvent

/**
 * The game upright, with Fishing on the wheel's main button. The setting makes room for that screen when the game starts
 * ([GameScreen]); the Quick Menu's tile and the gear menu's entry then turn the mode on and off while it runs. It is never saved: each game starts without it.
 * Main thread, but for [ready].
 */
object FishingMode {
    private const val PREFS = "wow_settings"
    private const val KEY = "fishingMode"
    private const val BITE_KEY = "fishingBite"

    /** The running game was started with room for the upright screen. */
    @Volatile var ready = false
        private set
    var on by mutableStateOf(false)
        private set

    fun wanted(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY, false)

    fun setWanted(context: Context, wanted: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY, wanted).apply()
        if (!wanted) set(false)
    }

    /** On a bite the addon noticed. The addon hears of a change at the next start of the game, the vibration itself stops at once. */
    fun vibrates(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(BITE_KEY, true)

    fun setVibrates(context: Context, value: Boolean) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(BITE_KEY, value).apply()

    fun gameStarts(context: Context) { ready = wanted(context) && GameScreen.canResize(context) }

    /** MainActivity turns the screen by the event; the game's window follows the new surface. */
    fun set(value: Boolean) {
        if (on == value || (value && !ready)) return
        on = value
        PluviaApp.events.emit(AndroidEvent.SetAllowedOrientation(PrefManager.allowedOrientation))
        GameScreen.check()
    }
}
