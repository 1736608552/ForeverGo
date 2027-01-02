package app.gamenative.wow.product

import android.content.Context

/** The game's resolution, chosen in Settings. [AUTO] follows the phone's resolution/aspect (short side capped at 1080); [DEFAULT] until one is picked. */
enum class RenderSize(val key: String, val label: String, val size: String?) {
    AUTO("auto", "Automatic", null),
    P720("720", "720p", "1280x720"),
    P900("900", "900p", "1600x900"),
    P1080("1080", "1080p", "1920x1080"),
    NATIVE("native", "Native", null),
    ;

    companion object {
        /** Follow the current phone's resolution and aspect ratio until the player picks a fixed size. */
        val DEFAULT = AUTO

        fun fromKey(key: String?): RenderSize = entries.firstOrNull { it.key == key } ?: DEFAULT
    }
}

/** Scales a WxH render size by [scale] (rounded to even pixels); 1.0 or non-finite returns [size] unchanged. */
fun scaledRenderSize(size: String, scale: Float): String {
    if (scale == 1f || scale.isNaN() || scale <= 0f) return size
    val parts = size.split('x')
    if (parts.size != 2) return size
    val w = (parts[0].toIntOrNull() ?: return size) * scale
    val h = (parts[1].toIntOrNull() ?: return size) * scale
    val wi = (w / 2f).toInt() * 2
    val hi = (h / 2f).toInt() * 2
    if (wi <= 0 || hi <= 0) return size
    return "${wi}x$hi"
}

/** The chosen [RenderSize], saved in SharedPreferences. */
object RenderSizes {
    private const val PREFS = "wow_settings"
    private const val KEY = "render_size"

    @Volatile
    var selected: RenderSize = RenderSize.DEFAULT

    fun load(context: Context) {
        selected = RenderSize.fromKey(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null))
    }

    fun save(context: Context, size: RenderSize) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, size.key).apply()
        selected = size
    }
}
