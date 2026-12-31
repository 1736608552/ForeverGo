package app.gamenative.wow.product

import java.net.URI

/**
 * Public download metadata and CDN configuration for the Capybara Paradise (水豚服) 1.14.2 client,
 * verified statically from CapybaraParadise-1.0.15-setup.exe and live HTTP HEAD checks against
 * shuitun.huaijiufu.com.
 *
 * Note on launch compliance: the official Windows Tauri launcher (`capy-launcher.exe`) also runs
 * `Arctium WoW Launcher.exe --version=ClassicEra`, local loopback relay/content servers, and a
 * server attestation step (`/bnetserver/attest/`). ForeverGo never spoofs, intercepts, or bypasses
 * server attestation; this object only holds public client metadata and CDN rewrite helpers.
 */
object CapybaraConfig {
    const val PRODUCT_CODE = "wow_classic_era"
    const val FLAVOR_DIR = "_classic_era_"
    const val EXE_NAME = "WowClassic.exe"
    const val DEFAULT_FOLDER = "Capybara 1.14.2"
    const val DISPLAY_NAME = "水豚服 1.14.2"
    const val INTERFACE_NUMBER = 11402
    val INTERFACE_RANGE = 11400..11499

    const val DEFAULT_REALMLIST = "apac.capycraft.io"
    const val REALMLIST_URL = "https://capycraft.io/realmlist.wtf"
    const val LAUNCHER_SETUP_URL = "https://shuitun.huaijiufu.com/launcher/download/CapybaraParadise-1.0.15-setup.exe"

    const val PRIMARY_CDN = "https://shuitun.huaijiufu.com"
    val CDN_MIRRORS = listOf(
        PRIMARY_CDN,
        "https://capycdn.b-cdn.net",
        "https://launcher.capycraft.io/files/cdn",
        "https://cdn.capycraft.io",
    )

    const val BASE_INFO_PATH = "/wow_classic_era/base/classic-base-zhCN.json"
    const val BASE_INFO_EN_PATH = "/wow_classic_era/base/classic-base.json"
    const val EXE_INFO_PATH = "/wow_classic_era/base/classic-exe.json"
    const val CASC_PATH = "wow_classic_era/tpr/wow"
    const val VERSIONS_PATH = "/$CASC_PATH/versions"
    const val MANIFEST_DIR_PATH = "/$CASC_PATH/manifests"

    data class MirrorOption(val label: String, val baseUrl: String)

    val MIRROR_OPTIONS = listOf(
        MirrorOption("国内 CDN (推荐)", "https://shuitun.huaijiufu.com"),
        MirrorOption("海外 CDN (Bunny)", "https://capycdn.b-cdn.net"),
        MirrorOption("官方备用 CDN", "https://launcher.capycraft.io/files/cdn"),
    )

    private const val PREFS = "wow_settings"
    private const val KEY_CDN_MIRROR = "capybara_cdn_mirror"

    fun selectedCdn(context: android.content.Context): String {
        val saved = context.getSharedPreferences(PREFS, android.content.Context.MODE_PRIVATE)
            .getString(KEY_CDN_MIRROR, null)
        return MIRROR_OPTIONS.firstOrNull { it.baseUrl == saved }?.baseUrl ?: PRIMARY_CDN
    }

    fun saveSelectedCdn(context: android.content.Context, baseUrl: String) {
        context.getSharedPreferences(PREFS, android.content.Context.MODE_PRIVATE)
            .edit().putString(KEY_CDN_MIRROR, baseUrl).apply()
    }

    const val BASE_INFO_URL = "$PRIMARY_CDN$BASE_INFO_PATH"
    const val EXE_INFO_URL = "$PRIMARY_CDN$EXE_INFO_PATH"

    val BASE_INFO_MIRRORS = listOf(
        BASE_INFO_URL,
        "https://cdn.capycraft.io$BASE_INFO_PATH",
    )

    val EXE_INFO_MIRRORS = listOf(
        EXE_INFO_URL,
        "https://cdn.capycraft.io$EXE_INFO_PATH",
    )

    /** COS origin host referenced inside `classic-base.json` (returns 403 directly; must use a CDN mirror). */
    private const val COS_ORIGIN_HOST = "shuitun-1358354172.cos.ap-shanghai.myqcloud.com"

    /**
     * Rewrites a direct COS origin URL from `classic-base.json` onto a public CDN mirror base.
     * URLs on other hosts are returned unchanged.
     */
    fun rewriteCosToCdn(url: String, cdnBase: String = PRIMARY_CDN): String {
        val uri = runCatching { URI(url) }.getOrNull() ?: return url
        if (!uri.host.equals(COS_ORIGIN_HOST, ignoreCase = true)) return url
        val path = uri.rawPath.orEmpty().ifEmpty { "/" }
        val query = uri.rawQuery?.let { "?$it" }.orEmpty()
        return cdnBase.trimEnd('/') + path + query
    }

    /** Metadata parsed from `classic-base.json`. */
    data class BaseClientInfo(
        val version: String,
        val url: String,
        val size: Long,
        val sha256: String,
        val unpackedSize: Long,
        val files: Int,
    ) {
        /** Public CDN URL suitable for direct HTTP downloads (rewrites COS origin host to [cdnBase]). */
        fun downloadUrl(cdnBase: String = PRIMARY_CDN): String = rewriteCosToCdn(url, cdnBase)
    }

    /** Metadata parsed from `classic-exe.json`. */
    data class ExePatchInfo(
        val path: String,
        val sha256: String,
        val size: Long,
        val url: String,
        val replaces: List<String> = emptyList(),
    )
}
