package app.gamenative.wow.product

import android.content.Context
import java.net.URI

/**
 * Public download and incremental update metadata for the Water-Capybara (`capycraft.io`)
 * 1.18.1 (1.12.1 MPQ / 32-bit DX9 `WoW.exe`) client, verified live against `shuitun.huaijiufu.com`.
 *
 * All blobs are content-addressed by SHA-256 and verified before replacing local files.
 */
object TurtleConfig {
    const val DISPLAY_NAME = "水豚服 1.18.1"
    const val DEFAULT_FOLDER = "Capybara 1.18.1"
    const val VERSION_LABEL = "1.18.1"
    const val INTERFACE_NUMBER = 11200
    val INTERFACE_RANGE = 11200..11299

    const val PRIMARY_CDN = "https://shuitun.huaijiufu.com"
    const val FALLBACK_CDN = "https://launcher.capycraft.io/files/cdn"

    val CDN_MIRRORS = listOf(
        PRIMARY_CDN,
        FALLBACK_CDN,
    )

    const val CLIENT_MANIFEST_PATH = "/wow_112/api/manifest/client"
    const val CN_LANGUAGE_MANIFEST_PATH = "/wow_112/api/manifest/language/cn"
    const val BLOBS_PATH_PREFIX = "/wow_112/blobs/"

    /** Direct Tencent COS origin returns HTTP 403; rewrite onto public CDN mirrors. */
    private const val COS_ORIGIN_HOST = "shuitun-1358354172.cos.ap-shanghai.myqcloud.com"

    data class MirrorOption(val label: String, val baseUrl: String)

    val MIRROR_OPTIONS = listOf(
        MirrorOption("国内 CDN (推荐)", PRIMARY_CDN),
        MirrorOption("官方备用 CDN", FALLBACK_CDN),
    )

    private const val PREFS = "wow_settings"
    private const val KEY_CDN_MIRROR = "turtle_cdn_mirror"

    fun selectedCdn(context: Context): String {
        val saved = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_CDN_MIRROR, null)
        return MIRROR_OPTIONS.firstOrNull { it.baseUrl == saved }?.baseUrl ?: PRIMARY_CDN
    }

    fun saveSelectedCdn(context: Context, baseUrl: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY_CDN_MIRROR, baseUrl).apply()
    }

    fun blobUrl(hash: String, cdnBase: String = PRIMARY_CDN): String =
        "${cdnBase.trimEnd('/')}$BLOBS_PATH_PREFIX${hash.lowercase()}"

    /** Rewrites a COS origin blob URL onto [cdnBase], keeping other URLs unchanged. */
    fun rewriteCosToCdn(url: String, cdnBase: String = PRIMARY_CDN): String {
        val uri = runCatching { URI(url) }.getOrNull() ?: return url
        if (!uri.host.equals(COS_ORIGIN_HOST, ignoreCase = true)) return url
        val path = uri.rawPath.orEmpty().ifEmpty { "/" }
        return cdnBase.trimEnd('/') + path
    }

    data class FileEntry(
        val name: String,
        val hash: String,
        val size: Long,
        val mtime: Long = 0L,
    )
}
