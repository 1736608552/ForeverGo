package app.gamenative.wow.install

import app.gamenative.wow.product.CapybaraConfig
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import okhttp3.OkHttpClient
import okhttp3.Request
import timber.log.Timber

/**
 * Online incremental patch updater for Capybara Paradise (水豚服) 1.14.2.
 *
 * Uses the server's live TACT metadata verified on `shuitun.huaijiufu.com`:
 * 1. `GET /{CASC_PATH}/versions` -> reads latest `BuildConfig`, `BuildId`, and `VersionsName` (e.g. `1.14.2.42597`).
 * 2. Compares against local `Data/.capy-synced-build`; skips immediately when unchanged (unless repairing).
 * 3. `GET /{CASC_PATH}/manifests/{BuildConfig}.txt` -> parses tab-separated `<relPath>\t<size>` entries.
 * 4. Downloads only missing or size-mismatched files under `Data/` atomically via `.part` -> rename.
 * 5. Checks `classic-exe.json` and updates `_classic_era_/WowClassic.exe` when SHA-256 differs.
 *
 * Does not spoof, intercept, or bypass `/bnetserver/attest/`.
 */
object CapybaraPatchSync {
    const val SYNCED_MARKER = ".capy-synced-build"
    private const val MAX_PATCH_RETRIES = 2

    data class VersionInfo(
        val buildConfig: String,
        val cdnConfig: String,
        val buildId: String,
        val versionsName: String,
    )

    data class ManifestEntry(val relativePath: String, val size: Long)

    data class SyncResult(
        val version: VersionInfo,
        val updatedFiles: Int,
        val downloadedBytes: Long,
        val exeUpdated: Boolean,
        val skippedUpToDate: Boolean,
    )

    /** Parses the pipe-separated TACT `versions` table and returns the first valid row. */
    fun parseVersions(text: String): VersionInfo? {
        val lines = text.lines().map { it.trim() }.filter { it.isNotEmpty() && !it.startsWith("#") }
        if (lines.size < 2) return null
        val columns = lines.first().split("|").map { it.substringBefore("!") }
        val row = columns.zip(lines[1].split("|")).toMap()
        val buildConfig = row["BuildConfig"]?.takeIf { it.isNotBlank() } ?: return null
        return VersionInfo(
            buildConfig = buildConfig.lowercase(),
            cdnConfig = row["CDNConfig"].orEmpty().lowercase(),
            buildId = row["BuildId"].orEmpty(),
            versionsName = row["VersionsName"].orEmpty(),
        )
    }

    /**
     * Parses `manifests/<BuildConfig>.txt`. Only allows safe relative paths under `config/` or `data/`
     * to prevent directory traversal outside `<gameRoot>/Data/`.
     */
    fun parseManifest(text: String): List<ManifestEntry> = buildList {
        for (raw in text.lineSequence()) {
            val line = raw.trim()
            if (line.isEmpty() || line.startsWith("#")) continue
            val tab = line.indexOf('\t')
            if (tab <= 0) continue
            val rel = line.substring(0, tab).trim().replace('\\', '/')
            val size = line.substring(tab + 1).trim().toLongOrNull() ?: continue
            if (size < 0L) continue
            if (!isSafeRelativePath(rel)) continue
            add(ManifestEntry(rel, size))
        }
    }

    internal fun isSafeRelativePath(rel: String): Boolean {
        if (rel.startsWith("/") || rel.contains("..") || rel.contains(":")) return false
        return rel.startsWith("config/") || rel.startsWith("data/")
    }

    fun fetchVersion(http: OkHttpClient, mirrors: List<String> = CapybaraConfig.CDN_MIRRORS): VersionInfo {
        val text = fetchText(http, mirrors.map { "${it.trimEnd('/')}${CapybaraConfig.VERSIONS_PATH}" }, "versions")
        return parseVersions(text) ?: throw IOException("水豚服 versions 表格式无效")
    }

    fun fetchManifest(
        http: OkHttpClient,
        buildConfig: String,
        mirrors: List<String> = CapybaraConfig.CDN_MIRRORS,
    ): List<ManifestEntry> {
        val urls = mirrors.map { "${it.trimEnd('/')}${CapybaraConfig.MANIFEST_DIR_PATH}/$buildConfig.txt" }
        return parseManifest(fetchText(http, urls, "manifest $buildConfig"))
    }

    /**
     * True when [gameRoot] already contains packed Blizzard local CASC archives (`Data/data/data.000`, etc.)
     * rather than loose CDN hash files (`Data/data/00/00/<hash>`). We must never re-download 10.9 GB of
     * loose CDN files on top of an already unpacked Capybara base archive unless `forceVerify` is set.
     */
    fun hasLocalCascArchives(gameRoot: File): Boolean =
        File(gameRoot, "Data/data").listFiles()
            ?.any { it.isFile && it.name.startsWith("data.") && it.length() > 1_000_000L } == true

    fun sync(
        http: OkHttpClient,
        gameRoot: File,
        primaryCdn: String = CapybaraConfig.PRIMARY_CDN,
        forceVerify: Boolean = false,
        onProgress: (InstallProgress) -> Unit = {},
    ): SyncResult {
        val mirrors = (listOf(primaryCdn) + CapybaraConfig.CDN_MIRRORS).distinct()
        onProgress(InstallProgress(InstallProgress.Phase.RESOLVING, 0, 0, "正在检查水豚服在线补丁版本..."))
        val version = fetchVersion(http, mirrors)
        val dataDir = File(gameRoot, "Data").apply { mkdirs() }
        val marker = File(dataDir, SYNCED_MARKER)
        val localBuild = marker.takeIf { it.isFile }?.readText()?.trim()?.lowercase().orEmpty()

        var exeUpdated = false
        runCatching {
            val exeInfo = CapybaraDownloader.fetchExePatchInfo(
                http,
                mirrors.map { "${it.trimEnd('/')}${CapybaraConfig.EXE_INFO_PATH}" },
            )
            val exeFile = File(gameRoot, exeInfo.path)
            val beforeHash = if (exeFile.isFile) CapybaraDownloader.sha256Of(exeFile) else ""
            if (!beforeHash.equals(exeInfo.sha256, ignoreCase = true)) {
                onProgress(InstallProgress(InstallProgress.Phase.DOWNLOADING, 0, exeInfo.size, "正在更新 WowClassic.exe..."))
                CapybaraDownloader.updateExeIfNeeded(http, gameRoot, exeInfo, cdnBase = primaryCdn)
                exeUpdated = true
            }
        }.onFailure { Timber.w(it, "Capybara exe patch check skipped") }

        if (!forceVerify && (localBuild == version.buildConfig || hasLocalCascArchives(gameRoot))) {
            // Never record a synced marker when skipping loose-file sync for a packed local CASC install.
            onProgress(InstallProgress(InstallProgress.Phase.DONE, 0, 0, null))
            return SyncResult(version, updatedFiles = 0, downloadedBytes = 0L, exeUpdated = exeUpdated, skippedUpToDate = true)
        }

        onProgress(InstallProgress(InstallProgress.Phase.RESOLVING, 0, 0, "正在读取补丁清单 (${version.versionsName})..."))
        val entries = fetchManifest(http, version.buildConfig, mirrors)
        val missing = entries.filter { entry ->
            val f = File(dataDir, entry.relativePath)
            !f.isFile || f.length() != entry.size
        }
        val totalBytes = missing.sumOf { it.size }
        var doneBytes = 0L
        var updatedCount = 0

        for (entry in missing) {
            val target = File(dataDir, entry.relativePath)
            downloadEntry(http, mirrors, entry, target)
            doneBytes += entry.size
            updatedCount++
            if (updatedCount == 1 || updatedCount % 16 == 0 || doneBytes >= totalBytes) {
                onProgress(
                    InstallProgress(
                        phase = InstallProgress.Phase.DOWNLOADING,
                        doneBytes = doneBytes,
                        totalBytes = totalBytes,
                        currentFile = "补丁 ${version.versionsName} · $updatedCount of ${missing.size}",
                        fetchedBytes = doneBytes,
                    ),
                )
            }
        }

        marker.writeText(version.buildConfig)
        onProgress(InstallProgress(InstallProgress.Phase.DONE, totalBytes, totalBytes, null))
        return SyncResult(version, updatedFiles = updatedCount, downloadedBytes = doneBytes, exeUpdated = exeUpdated, skippedUpToDate = false)
    }

    private fun downloadEntry(http: OkHttpClient, mirrors: List<String>, entry: ManifestEntry, target: File) {
        target.parentFile?.mkdirs()
        val part = File(target.parentFile, "${target.name}.part")
        var lastError: Exception? = null
        repeat(MAX_PATCH_RETRIES) {
            for (mirror in mirrors) {
                val url = "${mirror.trimEnd('/')}/${CapybaraConfig.CASC_PATH}/${entry.relativePath}"
                try {
                    http.newCall(Request.Builder().url(url).build()).execute().use { resp ->
                        if (!resp.isSuccessful) throw IOException("HTTP ${resp.code} from $url")
                        val body = resp.body ?: throw IOException("Empty body from $url")
                        FileOutputStream(part).use { out -> body.byteStream().use { it.copyTo(out) } }
                    }
                    if (entry.size > 0L && part.length() != entry.size) {
                        throw IOException("Size mismatch for ${entry.relativePath}: expected ${entry.size}, got ${part.length()}")
                    }
                    if (target.exists()) target.delete()
                    if (!part.renameTo(target)) throw IOException("Failed to rename ${part.path}")
                    return
                } catch (e: Exception) {
                    part.delete()
                    lastError = e
                }
            }
        }
        throw IOException("无法下载补丁文件 ${entry.relativePath}", lastError)
    }

    private fun fetchText(http: OkHttpClient, urls: List<String>, label: String): String {
        var lastError: Exception? = null
        for (url in urls) {
            try {
                http.newCall(Request.Builder().url(url).build()).execute().use { resp ->
                    if (!resp.isSuccessful) throw IOException("HTTP ${resp.code} from $url")
                    return resp.body?.string() ?: throw IOException("Empty response from $url")
                }
            } catch (e: Exception) {
                lastError = e
            }
        }
        throw IOException("无法从镜像获取 $label", lastError)
    }
}
