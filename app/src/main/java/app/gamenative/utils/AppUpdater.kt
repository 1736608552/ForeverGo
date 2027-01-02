package app.gamenative.utils

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.core.content.FileProvider
import app.gamenative.BuildConfig
import app.gamenative.R
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.Request
import org.json.JSONObject
import timber.log.Timber

object AppUpdater {
    private const val REPO = BuildConfig.GITHUB_REPO
    private const val RELEASES_URL = "https://api.github.com/repos/$REPO/releases/latest"
    private const val USER_AGENT = "ForeverGo"

    // github.com redirects this to the latest tag without counting against the API's 60 requests an hour per
    // address, which phones sharing one mobile data address can run out of.
    private const val LATEST_PAGE_URL = "https://github.com/$REPO/releases/latest"

    /** True when the last [check] couldn't reach GitHub, as opposed to finding no newer version. */
    @Volatile
    var lastCheckFailed = false
        private set

    // Direct GitHub Release CDN first: its release-assets edge supports HTTP Range, so 8 parallel shards beat single-stream
    // third-party proxies in mainland China (mobile / telecom). Proxies remain as fallbacks if github.com is unreachable.
    // A dedicated domestic APK CDN can be inserted here as "https://<cdn>/https://github.com/" without touching the downloader.
    private val DOWNLOAD_MIRRORS = listOf(
        "",
        "https://gh-proxy.com/",
        "https://ghproxy.net/",
    )

    internal fun candidateUrls(url: String): List<String> =
        if (url.startsWith("https://github.com/")) DOWNLOAD_MIRRORS.map { it + url } else listOf(url)

    data class Release(
        val version: String,
        val name: String,
        val notes: String,
        val downloadUrl: String,
        val sizeBytes: Long,
        val sha256Url: String? = null,
    )

    /** A dev build is a separate package, so a release APK can't update it. */
    fun isTestBuild(version: String = BuildConfig.VERSION_NAME) = version.endsWith("-dev")

    fun isNewer(latest: String, current: String = BuildConfig.VERSION_NAME): Boolean {
        if (isTestBuild(current)) return false

        // Core numbers, whether it is a final release, and the pre-release numbers. "+401" style metadata is dropped:
        // it only exists so beta 1-3, which read the digits at the end of a tag, see 4.1 and later as newer.
        fun parse(v: String): Triple<List<Int>, Boolean, List<Long>> {
            val body = v.removePrefix("capy-").removePrefix("turtle-").trimStart('v', 'V').replace(Regex("""\+\d+"""), "")
            val cut = body.indexOfAny(charArrayOf('-', '_', '+'))
            val core = (if (cut < 0) body else body.take(cut)).split('.').mapNotNull { it.toIntOrNull() }
            if (cut < 0) return Triple(core, true, emptyList())
            return Triple(core, false, Regex("""\d+""").findAll(body.substring(cut + 1)).map { it.value.toLongOrNull() ?: 0L }.toList())
        }

        val (lCore, lRelease, lPre) = parse(latest)
        val (cCore, cRelease, cPre) = parse(current)
        for (i in 0 until maxOf(lCore.size, cCore.size)) {
            val lv = lCore.getOrElse(i) { 0 }
            val cv = cCore.getOrElse(i) { 0 }
            if (lv != cv) return lv > cv
        }
        if (lRelease != cRelease) return lRelease
        for (i in 0 until maxOf(lPre.size, cPre.size)) {
            val lv = lPre.getOrElse(i) { 0L }
            val cv = cPre.getOrElse(i) { 0L }
            if (lv != cv) return lv > cv
        }
        return false
    }

    fun parseRelease(jsonString: String, currentVersion: String = BuildConfig.VERSION_NAME): Release? = runCatching {
        val json = JSONObject(jsonString)
        val tag = json.optString("tag_name")
        if (!isNewer(tag, currentVersion)) return null

        val assets = json.optJSONArray("assets") ?: return null
        var apkName = ""
        var apkUrl = ""
        var apkSize = 0L
        var shaUrl: String? = null
        for (i in 0 until assets.length()) {
            val asset = assets.optJSONObject(i) ?: continue
            val name = asset.optString("name")
            val url = asset.optString("browser_download_url")
            if (name.endsWith(".apk", ignoreCase = true) && url.isNotBlank() && apkUrl.isEmpty()) {
                apkName = name
                apkUrl = url
                apkSize = asset.optLong("size", 0L)
            }
        }
        if (apkUrl.isEmpty()) return null
        val wantedSha = "$apkName.sha256"
        for (i in 0 until assets.length()) {
            val asset = assets.optJSONObject(i) ?: continue
            if (asset.optString("name").equals(wantedSha, ignoreCase = true)) {
                shaUrl = asset.optString("browser_download_url").takeIf { it.isNotBlank() }
                break
            }
        }
        return Release(
            version = tag.removePrefix("capy-").removePrefix("turtle-").trimStart('v', 'V').substringBefore('+'),
            name = json.optString("name", tag),
            notes = json.optString("body"),
            downloadUrl = apkUrl,
            sizeBytes = apkSize,
            sha256Url = shaUrl,
        )
    }.getOrNull()

    suspend fun check(currentVersion: String = BuildConfig.VERSION_NAME): Release? = withContext(Dispatchers.IO) {
        val api = fetchFromApi(currentVersion)
        if (api.isSuccess) {
            lastCheckFailed = false
            return@withContext api.getOrNull()
        }
        Timber.w(api.exceptionOrNull(), "AppUpdater API check failed, trying the releases page")
        val page = fetchFromReleasesPage(currentVersion)
        lastCheckFailed = page.isFailure
        page.onFailure { Timber.w(it, "AppUpdater releases page check failed") }
        page.getOrNull()
    }

    private fun fetchFromApi(currentVersion: String): Result<Release?> = runCatching {
        val request = Request.Builder()
            .url(RELEASES_URL)
            .header("User-Agent", USER_AGENT)
            .header("Accept", "application/vnd.github+json")
            .build()
        Net.apiHttp.newCall(request).execute().use { response ->
            if (!response.isSuccessful) error("HTTP ${response.code}, rate limit left ${response.header("X-RateLimit-Remaining")}")
            parseRelease(response.body?.string() ?: error("Empty response"), currentVersion)
        }
    }

    private val noRedirectHttp by lazy { Net.http.newBuilder().followRedirects(false).followSslRedirects(false).build() }

    private fun fetchFromReleasesPage(currentVersion: String): Result<Release?> = runCatching {
        var lastError: Throwable? = null
        var location: String? = null
        for (url in candidateUrls(LATEST_PAGE_URL)) {
            val attempt = runCatching {
                val request = Request.Builder().url(url).header("User-Agent", USER_AGENT).build()
                noRedirectHttp.newCall(request).execute().use { response ->
                    if (!response.isRedirect) error("HTTP ${response.code}")
                    response.header("Location")
                }
            }
            if (attempt.isSuccess && tagFromLatestRedirect(attempt.getOrNull()) != null) {
                location = attempt.getOrNull()
                break
            }
            lastError = attempt.exceptionOrNull()
        }
        val tag = tagFromLatestRedirect(location) ?: throw (lastError ?: IllegalStateException("No tag in redirect: $location"))
        if (!isNewer(tag, currentVersion)) return@runCatching null
        val apkName = fallbackApkName(tag)
        val downloadUrl = "https://github.com/$REPO/releases/download/$tag/$apkName"
        Release(
            version = tag.removePrefix("capy-").removePrefix("turtle-").trimStart('v', 'V').substringBefore('+'),
            name = tag,
            notes = fetchReleaseNotes(tag),
            downloadUrl = downloadUrl,
            sizeBytes = 0L,
            sha256Url = "$downloadUrl.sha256",
        )
    }

    // release.yml publishes ForeverGo-<tag>.apk; Capybara/Turtle builds publish dedicated debug APK names.
    fun fallbackApkName(tag: String) = when {
        tag.startsWith("capy-") -> "ForeverGo-Capybara-$tag-debug.apk"
        tag.startsWith("turtle-") -> "ForeverGo-Turtle-$tag-debug.apk"
        else -> "ForeverGo-$tag.apk"
    }

    fun tagFromLatestRedirect(location: String?): String? =
        location?.substringAfter("/releases/tag/", "")?.substringBefore('?')?.trimEnd('/')?.takeIf { it.isNotBlank() && '/' !in it }

    private fun fetchReleaseNotes(tag: String): String = runCatching {
        val request = Request.Builder()
            .url("https://raw.githubusercontent.com/$REPO/$tag/.github/release-notes.md")
            .header("User-Agent", USER_AGENT)
            .build()
        Net.http.newCall(request).execute().use { if (it.isSuccessful) it.body?.string().orEmpty() else "" }
    }.getOrDefault("")

    private fun fetchExpectedSha256(sha256Url: String?): String? {
        if (sha256Url.isNullOrBlank()) return null
        for (url in candidateUrls(sha256Url)) {
            val digest = runCatching {
                val request = Request.Builder().url(url).header("User-Agent", USER_AGENT).build()
                Net.http.newCall(request).execute().use { response ->
                    if (!response.isSuccessful) return@use null
                    response.body?.string()?.trim()?.split(Regex("""\s+"""))?.firstOrNull()
                        ?.lowercase()?.takeIf { Regex("""^[0-9a-f]{64}$""").matches(it) }
                }
            }.getOrNull()
            if (digest != null) return digest
        }
        return null
    }

    private fun fileSha256(file: File): String {
        val md = java.security.MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buf = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buf)
                if (n <= 0) break
                md.update(buf, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    suspend fun download(
        context: Context,
        release: Release,
        onProgress: (Float) -> Unit,
    ): File = withContext(Dispatchers.IO) {
        val dir = File(context.cacheDir, "updates").apply { mkdirs() }
        val dest = File(dir, "ForeverGo-${release.version}.apk")
        val expectedSha = fetchExpectedSha256(release.sha256Url)
        if (dest.exists() && dest.length() == release.sizeBytes && release.sizeBytes > 0) {
            if (expectedSha == null || fileSha256(dest) == expectedSha) {
                onProgress(1f)
                return@withContext dest
            }
            dest.delete()
        }
        val urls = candidateUrls(release.downloadUrl)
        // One race across all mirrors: shards are spread over the fastest hosts, so a slow-but-working direct
        // connection no longer strands the download while an idle proxy sits in the fallback list.
        val attempt = runCatching {
            onProgress(0f)
            Net.fetchFileParallel(urls, dest, onProgress)
            if (expectedSha != null) {
                val actual = fileSha256(dest)
                check(actual == expectedSha) { "SHA-256 mismatch: expected $expectedSha, got $actual" }
            }
        }
        if (attempt.isSuccess) return@withContext dest
        val lastError = attempt.exceptionOrNull()
        Timber.w(lastError, "AppUpdater download failed via all %d mirrors", urls.size)
        dest.delete()
        throw (lastError ?: IllegalStateException("All update mirrors failed"))
    }

    fun canInstall(context: Context): Boolean = runCatching {
        context.packageManager.canRequestPackageInstalls()
    }.getOrElse {
        Timber.w(it, "canRequestPackageInstalls check failed")
        false
    }

    fun openInstallPermissionSettings(context: Context) {
        runCatching {
            context.startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                    data = Uri.parse("package:${context.packageName}")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                },
            )
        }.onFailure {
            runCatching {
                context.startActivity(
                    Intent(Settings.ACTION_SECURITY_SETTINGS).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    },
                )
            }
        }
    }

    suspend fun install(context: Context, apkFile: File) {
        if (!canInstall(context)) {
            openInstallPermissionSettings(context)
            return
        }
        check(!SelfInstaller.gameOpen) { context.getString(R.string.fw_storage_blocked_game) }
        val installing = withContext(Dispatchers.IO) {
            refuseOtherApp(context, apkFile)
            GameBooster.isOn(context) && SelfInstaller.install(context, apkFile)
        }
        if (!installing) openInstaller(context, apkFile)
    }

    /**
     * Android refuses an update of this app signed with another key, but its installer would offer an APK of another app as a new one.
     * An unreadable file is left to the installer, which says what is wrong with it.
     */
    private fun refuseOtherApp(context: Context, apkFile: File) {
        val name = context.packageManager.getPackageArchiveInfo(apkFile.path, 0)?.packageName ?: return
        if (name == context.packageName) return

        apkFile.delete()
        error("The downloaded file is another app: $name")
    }

    internal fun openInstaller(context: Context, apkFile: File) {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", apkFile)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }
}
