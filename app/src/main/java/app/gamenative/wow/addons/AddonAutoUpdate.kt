package app.gamenative.wow.addons

import android.content.Context

/** Whether addons are updated when the app opens. */
object AddonAutoUpdate {
    private const val KEY = "addon_auto_update"

    private fun prefs(context: Context) = context.getSharedPreferences("wow_settings", Context.MODE_PRIVATE)

    fun isOn(context: Context) = prefs(context).getBoolean(KEY, true)

    fun set(context: Context, on: Boolean) = prefs(context).edit().putBoolean(KEY, on).apply()
}
