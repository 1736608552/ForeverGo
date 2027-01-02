package app.gamenative.wow.addons

import app.gamenative.BuildConfig
import app.gamenative.utils.AppUpdater
import app.gamenative.utils.Net
import app.gamenative.wow.touch.TouchSpec
import com.winlator.core.FileUtils
import java.io.File
import java.io.IOException
import java.util.zip.ZipFile
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import timber.log.Timber

/**
 * Hot-updates the 4 built-in ForeverGo addon folders (plus the bundled 1.12 companions in the same zip) straight from a
 * GitHub release's `ForeverGo-addon-*.zip`, without rebuilding or reinstalling the APK.
 *
 * A `.fg_hot` stamp file (tag on line 1, the APK's versionCode on line 2) is written into every folder replaced this way.
 * TouchAddonInstaller skips asset overwrite for stamped folders as long as the running APK has the same versionCode;
 * installing a newer APK automatically drops the stamp and lets the newer APK's bundled addons take over.
 */
open class BuiltInAddonUpdater(
    private val repo: String = BuildConfig.GITHUB_REPO,
    private val http: OkHttpClient = Net.http,
    private val apiBaseUrl: String = "https://api.github.com",
    private val directBaseUrl: String = "https://github.com",
) {
    data class PackageRef(
        val tag: String,
        val assetName: String,
        val url: String,
        val assetId: Long,
        val size: Long,
    )

    companion object {
        const val HOT_MARKER = ".fg_hot"
        const val ASSET_PREFIX = "ForeverGo-addon-"
        const val COMPANION_FOLDERS = "ModernSpellBook,ModernMapMarkers,Bagnon"

        /** Every top-level folder the hot zip is allowed to write; anything else in the zip is ignored. */
        val ALLOWED_FOLDERS: List<String>
            get() = TouchSpec.ADDON_FOLDERS + COMPANION_FOLDERS.split(',')

        private val CORE_FOLDER get() = TouchSpec.ADDON_FOLDER
        private const val SETTINGS_FILE = "Settings.lua"
        private const val MAX_UNPACK_BYTES = 1024L * 1024L * 1024L

        /** Picks the `ForeverGo-addon-*.zip` asset uploaded most recently (largest asset id) across non-draft releases. */
        fun pickPackage(jsonText: String): PackageRef? {
            val arr = JSONArray(jsonText)
            var best: PackageRef? = null
            for (i in 0 until arr.length()) {
                val rel = arr.optJSONObject(i) ?: continue
                if (rel.optBoolean("draft", false)) continue
                val tag = rel.optString("tag_name").trim()
                if (tag.isEmpty()) continue
                val assets = rel.optJSONArray("assets") ?: continue
                for (j in 0 until assets.length()) {
                    val a = assets.optJSONObject(j) ?: continue
                    val name = a.optString("name")
                    val url = a.optString("browser_download_url")
                    if (!name.startsWith(ASSET_PREFIX) || !name.endsWith(".zip", ignoreCase = true) || url.isBlank()) continue
                    val candidate = PackageRef(tag, name, url, a.optLong("id", 0L), a.optLong("size", 0L))
                    if (best == null || candidate.assetId > best!!.assetId) best = candidate
                }
            }
            return best
        }

        /** True while the folder holds a hot update made for this APK build; an APK upgrade clears the stamp. */
        fun isHotActive(folder: File, apkVersionCode: Int = BuildConfig.VERSION_CODE): Boolean {
            val marker = File(folder, HOT_MARKER)
            if (!marker.isFile) return false
            val lines = runCatching { marker.readLines(Charsets.UTF_8) }.getOrNull() ?: return false
            val code = lines.getOrNull(1)?.trim()?.toIntOrNull()
            if (code != apkVersionCode) {
                marker.delete()
                return false
            }
            return lines.firstOrNull().orEmpty().isNotBlank()
        }

        /** Tag of the active hot update on the core addon, or null when the folders come from the APK assets. */
        fun activeHotTag(addonsDir: File, apkVersionCode: Int = BuildConfig.VERSION_CODE): String? {
            for (folder in TouchSpec.ADDON_FOLDERS) {
                val dir = File(addonsDir, folder)
                if (!isHotActive(dir, apkVersionCode)) continue
                val lines = runCatching { File(dir, HOT_MARKER).readLines(Charsets.UTF_8) }.getOrNull() ?: continue
                lines.firstOrNull()?.trim()?.takeIf { it.isNotEmpty() }?.let { return it }
            }
            return null
        }

        /** True only when [latestTag] is a real release tag different from the installed hot stamp or this APK's bundled version. */
        fun hasUpdate(latestTag: String?, currentHotTag: String?, apkVersionName: String = BuildConfig.VERSION_NAME): Boolean {
            val latest = latestTag?.trim().orEmpty()
            if (latest.isEmpty()) return false
            val hot = currentHotTag?.trim().orEmpty()
            if (hot.isNotEmpty()) return latest != hot
            val clean = apkVersionName.removeSuffix("-capy").trim()
            if (clean.isEmpty()) return true
            return latest != clean && latest != "turtle-$clean" && latest != clean.removePrefix("turtle-")
        }

        /** Replaces allowed folders from [zip] with staged copies, preserving `Settings.lua` and writing `.fg_hot`. */
        fun installZip(zip: File, addonsDir: File, tag: String, apkVersionCode: Int = BuildConfig.VERSION_CODE): List<String> {
            val topFolders = LinkedHashSet<String>()
            var unpackedTotal = 0L
            ZipFile(zip).use { zf ->
                val entries = zf.entries()
                while (entries.hasMoreElements()) {
                    val entry = entries.nextElement()
                    val clean = entry.name.replace('\\', '/').trimStart('/')
                    if (clean.isEmpty() || clean.startsWith("../") || clean.contains("/../")) continue
                    val top = clean.substringBefore('/')
                    if (top !in ALLOWED_FOLDERS) continue
                    unpackedTotal += entry.size.coerceAtLeast(0L)
                    if (unpackedTotal > MAX_UNPACK_BYTES) throw IOException("addon zip too large when unpacked")
                    topFolders.add(top)
                }
            }
            if (CORE_FOLDER !in topFolders) throw IOException("hot-update zip has no $CORE_FOLDER folder")

            val stage = File(addonsDir, ".fg_hot_stage_${System.nanoTime()}").apply { mkdirs() }
            val targets = ALLOWED_FOLDERS.filter { it in topFolders }
            try {
                ZipFile(zip).use { zf ->
                    val entries = zf.entries()
                    while (entries.hasMoreElements()) {
                        val entry = entries.nextElement()
                        val clean = entry.name.replace('\\', '/').trimStart('/')
                        val top = clean.substringBefore('/')
                        if (top !in targets) continue
                        val out = File(stage, clean)
                        val rootPath = stage.canonicalPath + File.separator
                        if (!out.canonicalPath.startsWith(rootPath)) throw IOException("unsafe zip entry: ${entry.name}")
                        if (entry.isDirectory || clean.endsWith('/')) {
                            out.mkdirs()
                            continue
                        }
                        out.parentFile?.mkdirs()
                        zf.getInputStream(entry).use { input -> out.outputStream().use { outStream -> input.copyTo(outStream, 32 * 1024) } }
                    }
                }

                val installed = mutableListOf<String>()
                for (folder in targets) {
                    val stagedDir = File(stage, folder)
                    if (!File(stagedDir, "$folder.toc").isFile) {
                        Timber.w("Skipping hot folder without $folder.toc: $folder")
                        continue
                    }
                    val target = File(addonsDir, folder)
                    val savedSettings = if (folder == CORE_FOLDER) File(target, SETTINGS_FILE).takeIf { it.isFile }?.readText(Charsets.UTF_8) else null
                    val backup = File(addonsDir, ".$folder.hotbak")
                    FileUtils.delete(backup)
                    val hadOld = target.exists()
                    try {
                        if (hadOld && !target.renameTo(backup)) {
                            target.copyRecursively(backup, overwrite = true)
                            FileUtils.delete(target)
                        }
                        if (!stagedDir.renameTo(target)) {
                            stagedDir.copyRecursively(target, overwrite = true)
                        }
                        if (!target.isDirectory) throw IOException("could not place $folder")
                        savedSettings?.let { File(target, SETTINGS_FILE).writeText(it, Charsets.UTF_8) }
                        File(target, ".dev").delete()
                        File(target, HOT_MARKER).writeText("$tag\n$apkVersionCode\n", Charsets.UTF_8)
                        installed.add(folder)
                        FileUtils.delete(backup)
                    } catch (e: Exception) {
                        FileUtils.delete(target)
                        if (backup.exists()) backup.renameTo(target)
                        throw e
                    }
                }
                return installed
            } finally {
                FileUtils.delete(stage)
            }
        }
    }

    /** Finds the newest hot-update zip: Releases API first, then the latest release page redirect. */
    open suspend fun findLatestPackage(): PackageRef = withContext(Dispatchers.IO) {
        val fromApi = runCatching {
            val req = Request.Builder()
                .url("$apiBaseUrl/repos/$repo/releases?per_page=30")
                .header("User-Agent", "ForeverGo")
                .header("Accept", "application/vnd.github+json")
                .build()
            http.newCall(req).execute().use { rsp ->
                if (!rsp.isSuccessful) error("HTTP ${rsp.code}")
                pickPackage(rsp.body?.string() ?: error("empty body"))
            }
        }.onFailure { Timber.w(it, "Built-in hot update: releases API failed") }.getOrNull()
        fromApi ?: fallbackLatestPackage()
    }

    protected open suspend fun fallbackLatestPackage(): PackageRef = withContext(Dispatchers.IO) {
        val noRedirect = http.newBuilder().followRedirects(false).followSslRedirects(false).build()
        val latestPage = "$directBaseUrl/$repo/releases/latest"
        var tag: String? = null
        for (candidate in AppUpdater.candidateUrls(latestPage)) {
            val found = runCatching {
                noRedirect.newCall(Request.Builder().url(candidate).header("User-Agent", "ForeverGo").build()).execute().use { rsp ->
                    if (!rsp.isRedirect) error("HTTP ${rsp.code}")
                    rsp.header("Location")?.substringAfterLast("/releases/tag/")?.takeIf { it.isNotBlank() }
                }
            }.getOrNull()
            if (found != null) {
                tag = found
                break
            }
        }
        val foundTag = tag ?: throw IOException("could not find latest release tag")
        val name = "$ASSET_PREFIX$foundTag.zip"
        PackageRef(foundTag, name, "$directBaseUrl/$repo/releases/download/$foundTag/$name", 0L, 0L)
    }

    /** Full tap-to-hot-update flow: find the package, download with mirror fallback, install into [addonsDir]. */
    open suspend fun hotUpdate(
        addonsDir: File,
        cacheDir: File,
        apkVersionCode: Int = BuildConfig.VERSION_CODE,
        onDownload: (bytes: Long, total: Long?) -> Unit,
        onUnpack: () -> Unit,
    ): List<String> = withContext(Dispatchers.IO) {
        val ref = findLatestPackage()
        val zip = downloadZip(ref, cacheDir, onDownload)
        try {
            onUnpack()
            installZip(zip, addonsDir, ref.tag, apkVersionCode)
        } finally {
            zip.delete()
        }
    }

    private suspend fun downloadZip(ref: PackageRef, cacheDir: File, onDownload: (Long, Long?) -> Unit): File {
        val zip = File(cacheDir, "builtin-hot-${ref.tag}-${ref.assetId}.zip")
        var last: Throwable? = null
        for (url in AppUpdater.candidateUrls(ref.url)) {
            try {
                zip.delete()
                Net.fetchFileParallel(url, zip, onProgress = { f ->
                    val total = ref.size.takeIf { it > 0L }
                    onDownload((f.coerceIn(0f, 1f) * (total ?: 0L)).toLong(), total)
                })
                return zip
            } catch (e: CancellationException) {
                zip.delete()
                throw e
            } catch (e: Exception) {
                Timber.w(e, "Parallel hot zip download failed for $url, trying single stream")
                try {
                    Net.fetchFile(url, zip) { f -> onDownload((f * ref.size).toLong(), ref.size.takeIf { it > 0L }) }
                    return zip
                } catch (e2: CancellationException) {
                    zip.delete()
                    throw e2
                } catch (e2: Exception) {
                    last = e2
                }
            }
        }
        throw IOException("hot-update download failed: ${last?.message ?: ref.url}", last)
    }
}
