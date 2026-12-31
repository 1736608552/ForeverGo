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

    private const val MAX_DOWNLOAD_ATTEMPTS = 8
    private const val STAGING_DIR = "capybara-download"
    private const val LEGACY_STAGING_DIR = ".capybara-download"

    /**
     * Downloads the archive from [url] to [target] with HTTP Range resume support, automatic retries,
     * proper handling of already-complete `.part` files (avoiding HTTP 416), and SHA-256 verification.
     *
     * Never deletes an incomplete `.part` file on network interruption so the next attempt can resume.
     */
    fun downloadResumable(
        http: OkHttpClient,
        url: String,
        target: File,
        expectedSha256: String,
        expectedSize: Long = -1L,
        onProgress: (downloaded: Long, total: Long) -> Unit = { _, _ -> },
        onPhase: ((String) -> Unit)? = null,
    ): File {
        val part = File(target.parentFile, "${target.name}.part")
        target.parentFile?.mkdirs()
        if (target.isFile && (expectedSize <= 0L || target.length() == expectedSize)) {
            onPhase?.invoke("正在校验已下载文件...")
            if (sha256Of(target, onProgress = { done, total -> onProgress(done, total) }).equals(expectedSha256, ignoreCase = true)) {
                onProgress(target.length(), target.length())
                return target
            }
            target.delete()
        }

        // If a previous attempt downloaded more bytes than expected (corrupt resume), reset cleanly.
        if (expectedSize > 0L && part.isFile && part.length() > expectedSize) {
            part.delete()
        }

        var lastError: Exception? = null
        for (attempt in 1..MAX_DOWNLOAD_ATTEMPTS) {
            val existing = if (part.isFile) part.length() else 0L
            // Skip network transfer if the full file is already on disk as `.part` (avoids HTTP 416).
            if (expectedSize > 0L && existing == expectedSize) break
            try {
                val reqBuilder = Request.Builder().url(url)
                if (existing > 0L) reqBuilder.header("Range", "bytes=$existing-")
                http.newCall(reqBuilder.build()).execute().use { resp ->
                    if (resp.code == 416 && expectedSize > 0L && existing == expectedSize) {
                        return@use
                    }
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
                            val buf = ByteArray(128 * 1024)
                            var written = startOffset
                            while (true) {
                                val n = input.read(buf)
                                if (n < 0) break
                                if (n == 0) continue
                                out.write(buf, 0, n)
                                written += n
                                onProgress(written, total)
                            }
                        }
                    }
                }
                if (expectedSize <= 0L || part.length() >= expectedSize) break
                lastError = IOException("下载中断（已保存 ${part.length()}/${expectedSize} 字节）")
            } catch (e: Exception) {
                lastError = e
                if (attempt < MAX_DOWNLOAD_ATTEMPTS) {
                    onPhase?.invoke("网络波动，正在自动续传（第 ${attempt + 1}/$MAX_DOWNLOAD_ATTEMPTS 次）...")
                    Thread.sleep(minOf(attempt * 1500L, 6000L))
                }
            }
        }

        if (!part.isFile || (expectedSize > 0L && part.length() != expectedSize)) {
            val saved = if (part.isFile) part.length() else 0L
            throw IOException(
                "下载未完成（已保留 ${"%.2f".format(saved / 1e9)} GB，下次点击重试可继续）：${lastError?.message ?: "连接中断"}",
                lastError,
            )
        }

        onPhase?.invoke("下载完成，正在校验 SHA-256...")
        val digest = sha256Of(part) { done, total -> onProgress(done, total) }
        if (!digest.equals(expectedSha256, ignoreCase = true)) {
            part.delete()
            throw IOException("文件校验失败（SHA-256 不匹配，期望 $expectedSha256，实际 $digest），请重试下载")
        }
        if (target.exists()) target.delete()
        if (!part.renameTo(target)) throw IOException("Failed to move ${part.path} to ${target.path}")
        return target
    }

    /** Extracts a zip archive into [destDir] while blocking zip-slip path traversal and reporting file progress. */
    fun extractZipSafely(
        zipFile: File,
        destDir: File,
        totalFiles: Int = 0,
        onFile: ((extracted: Int, total: Int, name: String) -> Unit)? = null,
    ) {
        destDir.mkdirs()
        val destCanonical = destDir.canonicalFile
        var count = 0
        ZipInputStream(zipFile.inputStream().buffered(128 * 1024)).use { zis ->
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
                    FileOutputStream(outFile).use { out -> zis.copyTo(out, 128 * 1024) }
                    count++
                    if (count == 1 || count % 25 == 0 || (totalFiles > 0 && count >= totalFiles)) {
                        onFile?.invoke(count, totalFiles, entry.name)
                    }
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
        cdnBase: String = CapybaraConfig.PRIMARY_CDN,
        onProgress: (downloaded: Long, total: Long) -> Unit = { _, _ -> },
    ): File {
        val target = File(gameRoot, info.path)
        if (target.isFile && sha256Of(target).equals(info.sha256, ignoreCase = true)) return target
        val url = CapybaraConfig.rewriteCosToCdn(info.url, cdnBase)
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

        // Reuse legacy hidden `.capybara-download` folder if a previous alpha.3 download is already sitting there.
        val legacyStaging = File(destRoot, LEGACY_STAGING_DIR)
        val staging = if (legacyStaging.listFiles()?.isNotEmpty() == true) legacyStaging else File(destRoot, STAGING_DIR)
        val zipFile = File(staging, "CapyClient114-${baseInfo.version}.zip")
        val downloadUrl = baseInfo.downloadUrl(primaryCdn)
        var lastReport = 0L
        downloadResumable(
            http = http,
            url = downloadUrl,
            target = zipFile,
            expectedSha256 = baseInfo.sha256,
            expectedSize = baseInfo.size,
            onProgress = { done, total ->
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
            },
            onPhase = { label ->
                onProgress(InstallProgress(InstallProgress.Phase.FINALIZING, baseInfo.size, baseInfo.size, label))
            },
        )

        onProgress(InstallProgress(InstallProgress.Phase.FINALIZING, baseInfo.size, baseInfo.size, "正在解压客户端文件..."))
        extractZipSafely(zipFile, destRoot, totalFiles = baseInfo.files) { extracted, total, _ ->
            onProgress(
                InstallProgress(
                    phase = InstallProgress.Phase.FINALIZING,
                    doneBytes = extracted.toLong(),
                    totalBytes = total.toLong().coerceAtLeast(extracted.toLong()),
                    currentFile = if (total > 0) "正在解压 $extracted / $total" else "正在解压 $extracted 个文件",
                ),
            )
        }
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
        val entries = destRoot.listFiles()?.filter { it.name != STAGING_DIR && it.name != LEGACY_STAGING_DIR }.orEmpty()
        if (entries.size == 1 && entries[0].isDirectory && File(entries[0], CapybaraConfig.FLAVOR_DIR).isDirectory) {
            val wrapper = entries[0]
            wrapper.listFiles().orEmpty().forEach { child ->
                val target = File(destRoot, child.name)
                if (!target.exists()) child.renameTo(target)
            }
            wrapper.delete()
        }
    }

    fun sha256Of(file: File, onProgress: ((done: Long, total: Long) -> Unit)? = null): String {
        val md = MessageDigest.getInstance("SHA-256")
        val total = file.length()
        var done = 0L
        var lastReport = 0L
        file.inputStream().buffered(128 * 1024).use { input ->
            val buf = ByteArray(128 * 1024)
            while (true) {
                val n = input.read(buf)
                if (n <= 0) break
                md.update(buf, 0, n)
                done += n
                if (onProgress != null) {
                    val now = System.currentTimeMillis()
                    if (now - lastReport >= 350L || done >= total) {
                        lastReport = now
                        onProgress(done, total)
                    }
                }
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
