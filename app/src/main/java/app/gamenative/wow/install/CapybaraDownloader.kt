package app.gamenative.wow.install

import app.gamenative.wow.product.CapybaraConfig
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.security.MessageDigest
import java.util.zip.ZipInputStream
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject

/**
 * Downloads and verifies the public Capybara Paradise (水豚服) 1.14.2 base client zip and patched
 * `WowClassic.exe` from the public CDN mirrors defined in [CapybaraConfig].
 *
 * This downloader intentionally handles only public client distribution assets. It does not spoof,
 * intercept, or bypass any server attestation (`/bnetserver/attest/`).
 */
object CapybaraDownloader {

    fun parseBaseClientInfo(jsonText: String): CapybaraConfig.BaseClientInfo {
        val obj = JSONObject(jsonText)
        return CapybaraConfig.BaseClientInfo(
            version = obj.getString("version"),
            url = obj.getString("url"),
            size = obj.getLong("size"),
            sha256 = obj.getString("sha256").lowercase(),
            unpackedSize = obj.optLong("unpacked_size", obj.getLong("size")),
            files = obj.optInt("files", 0),
        )
    }

    fun parseExePatchInfo(jsonText: String): CapybaraConfig.ExePatchInfo {
        val obj = JSONObject(jsonText)
        val replaces = obj.optJSONArray("replaces")?.let { arr ->
            List(arr.length()) { arr.getString(it).lowercase() }
        }.orEmpty()
        return CapybaraConfig.ExePatchInfo(
            path = obj.getString("path"),
            sha256 = obj.getString("sha256").lowercase(),
            size = obj.getLong("size"),
            url = obj.getString("url"),
            replaces = replaces,
        )
    }

    fun fetchBaseClientInfo(http: OkHttpClient, mirrors: List<String> = CapybaraConfig.BASE_INFO_MIRRORS): CapybaraConfig.BaseClientInfo =
        parseBaseClientInfo(fetchText(http, mirrors, "classic-base.json"))

    fun fetchExePatchInfo(http: OkHttpClient, mirrors: List<String> = CapybaraConfig.EXE_INFO_MIRRORS): CapybaraConfig.ExePatchInfo =
        parseExePatchInfo(fetchText(http, mirrors, "classic-exe.json"))

    /**
     * Downloads the archive from [url] to [target] with HTTP Range resume support and SHA-256 verification.
     */
    fun downloadResumable(
        http: OkHttpClient,
        url: String,
        target: File,
        expectedSha256: String,
        expectedSize: Long = -1L,
        onProgress: (downloaded: Long, total: Long) -> Unit = { _, _ -> },
    ): File {
        val part = File(target.parentFile, "${target.name}.part")
        target.parentFile?.mkdirs()
        if (target.isFile && sha256Of(target).equals(expectedSha256, ignoreCase = true)) {
            onProgress(target.length(), target.length())
            return target
        }

        val existing = if (part.isFile) part.length() else 0L
        val reqBuilder = Request.Builder().url(url)
        if (existing > 0L) reqBuilder.header("Range", "bytes=$existing-")
        http.newCall(reqBuilder.build()).execute().use { resp ->
            if (!resp.isSuccessful && resp.code != 206) {
                throw IOException("HTTP ${resp.code} downloading $url")
            }
            val body = resp.body ?: throw IOException("Empty response body for $url")
            val resumed = resp.code == 206 && existing > 0L
            val startOffset = if (resumed) existing else 0L
            val total = when {
                expectedSize > 0L -> expectedSize
                body.contentLength() > 0L -> startOffset + body.contentLength()
                else -> -1L
            }
            FileOutputStream(part, resumed).use { out ->
                body.byteStream().use { input ->
                    val buf = ByteArray(64 * 1024)
                    var written = startOffset
                    while (true) {
                        val n = input.read(buf)
                        if (n <= 0) break
                        out.write(buf, 0, n)
                        written += n
                        onProgress(written, total)
                    }
                }
            }
        }

        val digest = sha256Of(part)
        if (!digest.equals(expectedSha256, ignoreCase = true)) {
            part.delete()
            throw IOException("SHA-256 mismatch for ${target.name}: expected $expectedSha256, got $digest")
        }
        if (target.exists()) target.delete()
        if (!part.renameTo(target)) throw IOException("Failed to move ${part.path} to ${target.path}")
        return target
    }

    /** Extracts a zip archive into [destDir] while blocking zip-slip path traversal. */
    fun extractZipSafely(zipFile: File, destDir: File) {
        destDir.mkdirs()
        val destCanonical = destDir.canonicalFile
        ZipInputStream(zipFile.inputStream().buffered()).use { zis ->
            while (true) {
                val entry = zis.nextEntry ?: break
                val outFile = File(destCanonical, entry.name).canonicalFile
                if (!outFile.path.startsWith(destCanonical.path + File.separator)) {
                    throw IOException("Refusing unsafe zip entry: ${entry.name}")
                }
                if (entry.isDirectory) {
                    outFile.mkdirs()
                } else {
                    outFile.parentFile?.mkdirs()
                    FileOutputStream(outFile).use { out -> zis.copyTo(out) }
                }
                zis.closeEntry()
            }
        }
    }

    /** Ensures `_classic_era_/WowClassic.exe` matches [info] when an update is published. */
    fun updateExeIfNeeded(
        http: OkHttpClient,
        gameRoot: File,
        info: CapybaraConfig.ExePatchInfo,
        onProgress: (downloaded: Long, total: Long) -> Unit = { _, _ -> },
    ): File {
        val target = File(gameRoot, info.path)
        if (target.isFile && sha256Of(target).equals(info.sha256, ignoreCase = true)) return target
        val url = CapybaraConfig.rewriteCosToCdn(info.url)
        return downloadResumable(http, url, target, info.sha256, info.size, onProgress)
    }

    /**
     * Full end-to-end installer for the public Capybara Paradise 1.14.2 client archive:
     * resolves `classic-base.json`, checks free disk space, downloads the zip via CDN with HTTP Range
     * resume and SHA-256 verification, extracts safely (flattening a single wrapper root folder if present),
     * deletes the temporary zip, checks `classic-exe.json`, and writes `realmlist.wtf` if missing.
     */
    fun installFullClient(
        http: OkHttpClient,
        destRoot: File,
        primaryCdn: String = CapybaraConfig.PRIMARY_CDN,
        onProgress: (InstallProgress) -> Unit = {},
    ): String {
        val mirrors = (listOf(primaryCdn) + CapybaraConfig.CDN_MIRRORS).distinct()
        onProgress(InstallProgress(InstallProgress.Phase.RESOLVING, 0, 0, "正在获取水豚服 1.14.2 客户端清单..."))
        val baseInfo = fetchBaseClientInfo(http, mirrors.map { "${it.trimEnd('/')}${CapybaraConfig.BASE_INFO_PATH}" })
        val probeDir = generateSequence(destRoot) { it.parentFile }.firstOrNull { it.exists() } ?: destRoot
        val needed = baseInfo.size + baseInfo.unpackedSize
        if (probeDir.usableSpace in 1 until needed) {
            val needGb = "%.1f".format(needed / 1e9)
            val freeGb = "%.1f".format(probeDir.usableSpace / 1e9)
            throw IOException("磁盘空间不足：下载并解压水豚服 1.14.2 需要约 ${needGb} GB，当前仅剩 ${freeGb} GB")
        }

        val staging = File(destRoot, ".capybara-download")
        val zipFile = File(staging, "CapyClient114-${baseInfo.version}.zip")
        val downloadUrl = baseInfo.downloadUrl(primaryCdn)
        var lastReport = 0L
        downloadResumable(http, downloadUrl, zipFile, baseInfo.sha256, baseInfo.size) { done, total ->
            val now = System.currentTimeMillis()
            if (now - lastReport >= 250L || (total > 0L && done >= total)) {
                lastReport = now
                onProgress(
                    InstallProgress(
                        phase = InstallProgress.Phase.DOWNLOADING,
                        doneBytes = done,
                        totalBytes = total,
                        currentFile = "水豚服 1.14.2 客户端 (${baseInfo.version})",
                        fetchedBytes = done,
                    ),
                )
            }
        }

        onProgress(InstallProgress(InstallProgress.Phase.FINALIZING, baseInfo.size, baseInfo.size, "正在解压客户端文件..."))
        extractZipSafely(zipFile, destRoot)
        flattenSingleRootIfNeeded(destRoot)
        zipFile.delete()
        staging.delete()

        runCatching {
            CapybaraPatchSync.sync(http, destRoot, primaryCdn = primaryCdn, forceVerify = false, onProgress = onProgress)
        }

        val realmlist = File(destRoot, "realmlist.wtf")
        if (!realmlist.exists()) {
            realmlist.writeText("SET realmList \"${CapybaraConfig.DEFAULT_REALMLIST}\"\nSET patchList \"${CapybaraConfig.DEFAULT_REALMLIST}\"\n")
        }

        onProgress(InstallProgress(InstallProgress.Phase.DONE, baseInfo.size, baseInfo.size, null))
        return baseInfo.version
    }

    /** If the zip unpacked into a single wrapper directory containing `_classic_era_`, move its children up into [destRoot]. */
    internal fun flattenSingleRootIfNeeded(destRoot: File) {
        if (File(destRoot, CapybaraConfig.FLAVOR_DIR).isDirectory) return
        val entries = destRoot.listFiles()?.filter { it.name != ".capybara-download" }.orEmpty()
        if (entries.size == 1 && entries[0].isDirectory && File(entries[0], CapybaraConfig.FLAVOR_DIR).isDirectory) {
            val wrapper = entries[0]
            wrapper.listFiles().orEmpty().forEach { child ->
                val target = File(destRoot, child.name)
                if (!target.exists()) child.renameTo(target)
            }
            wrapper.delete()
        }
    }

    fun sha256Of(file: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val buf = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buf)
                if (n <= 0) break
                md.update(buf, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    private fun fetchText(http: OkHttpClient, mirrors: List<String>, label: String): String {
        var lastError: Exception? = null
        for (url in mirrors) {
            try {
                http.newCall(Request.Builder().url(url).build()).execute().use { resp ->
                    if (!resp.isSuccessful) throw IOException("HTTP ${resp.code} from $url")
                    return resp.body?.string() ?: throw IOException("Empty response from $url")
                }
            } catch (e: Exception) {
                lastError = e
            }
        }
        throw IOException("Failed to fetch $label from all mirrors", lastError)
    }
}
