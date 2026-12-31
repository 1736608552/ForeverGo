package app.gamenative.wow.addons

import android.content.Context
import app.gamenative.wow.product.GameVersion

/** Whether addons are updated when the app opens. Off until the player turns it on: an update also replaces a build put into the folder by hand. */
object AddonAutoUpdate {
    private const val KEY = "addon_auto_update"

    private fun prefs(context: Context) = context.getSharedPreferences("wow_settings", Context.MODE_PRIVATE)

    fun isOn(context: Context) = prefs(context).getBoolean(KEY, false)

    fun set(context: Context, on: Boolean) = prefs(context).edit().putBoolean(KEY, on).apply()

    /**
     * Classic Era 1.14.2 (Capybara Paradise) shares the CurseForge/GitHub `classic` bucket with 1.15.x,
     * so auto-updating on open is disabled to avoid overwriting working 11402 addons with 1150x builds.
     */
    fun isAllowedFor(context: Context, version: GameVersion): Boolean =
        version != GameVersion.CLASSIC_ERA && version != GameVersion.TURTLE && isOn(context)
}
