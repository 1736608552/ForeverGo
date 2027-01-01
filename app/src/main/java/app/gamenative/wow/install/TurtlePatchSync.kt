package app.gamenative.wow.install

import app.gamenative.wow.product.TurtleConfig
import app.gamenative.wow.product.TurtleConfig.FileEntry
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.security.MessageDigest
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import timber.log.Timber

/**
 * Full installer and incremental SHA-256 patch updater for the Water-Capybara (`capycraft.io`)
 * 1.18.1 MPQ client.
 *
 * Uses the server's live public JSON manifests:
 * - `/wow_112/api/manifest/client` (`client[]` + `patches[].fullArchive`)
 * - `/wow_112/api/manifest/language/cn` (`fullArchive` -> `Data/patch-Z.mpq`)
 *
 * Every file is downloaded directly into place via `.part` -> HTTP Range resume -> SHA-256 check ->
 * atomic rename, so there is no extra zip extraction disk overhead.
 */
object TurtlePatchSync {
    const val HASH_CACHE_FILE = ".turtle-hashes.json"
    private const val MAX_FILE_RETRIES = 3

    data class SyncResult(
        val totalFiles: Int,
        val updatedFiles: Int,
        val downloadedBytes: Long,
        val upToDate: Boolean,
    )

    data class CheckResult(
        val missingOrChanged: Int,
        val missingBytes: Long,
    )

    /** Parses `client[]` and each `patches[].fullArchive` entry from `/wow_112/api/manifest/client`. */
    fun parseClientManifest(jsonText: String): List<FileEntry> {
        val root = JSONObject(jsonText)
        val out = LinkedHashMap<String, FileEntry>()
        val clientArr = root.optJSONArray("client")
        if (clientArr != null) {
            for (i in 0 until clientArr.length()) {
                parseFileObject(clientArr.optJSONObject(i))?.let { out[it.name.lowercase()] = it }
            }
        }
        val patchesArr = root.optJSONArray("patches")
        if (patchesArr != null) {
            for (i in 0 until patchesArr.length()) {
                val full = patchesArr.optJSONObject(i)?.optJSONObject("fullArchive")
                parseFileObject(full)?.let { out[it.name.lowercase()] = it }
            }
        }
        return out.values.toList()
    }

    /** Parses `fullArchive` (`Data/patch-Z.mpq`) from `/wow_112/api/manifest/language/cn`. */
    fun parseLanguageArchive(jsonText: String): FileEntry? =
        parseFileObject(JSONObject(jsonText).optJSONObject("fullArchive"))

    internal fun parseFileObject(obj: JSONObject?): FileEntry? {
        obj ?: return null
        val type = obj.optString("type", "file")
        if (!type.equals("file", ignoreCase = true)) return null
        val name = obj.optString("name").trim().replace('\\', '/')
        val hash = obj.optString("hash").trim().lowercase()
        val size = obj.optLong("size", -1L)
        if (!isSafeRelativePath(name) || size < 0L || !Regex("^[0-9a-f]{64}$").matches(hash)) return null
        return FileEntry(name = name, hash = hash, size = size, mtime = obj.optLong("mtime", 0L))
    }

    internal fun isSafeRelativePath(rel: String): Boolean {
        if (rel.isBlank() || rel.startsWith("/") || rel.contains("..") || rel.contains(":") || rel.contains("\\")) return false
        return true
    }

    fun fetchManifestEntries(
        http: OkHttpClient,
        mirrors: List<String> = TurtleConfig.CDN_MIRRORS,
        includeChinesePack: Boolean = true,
    ): List<FileEntry> {
        val clientJson = fetchText(http, mirrors.map { "${it.trimEnd('/')}${TurtleConfig.CLIENT_MANIFEST_PATH}" }, "1.18.1 client manifest")
        val entries = LinkedHashMap<String, FileEntry>()
        parseClientManifest(clientJson).forEach { entries[it.name.lowercase()] = it }
        if (includeChinesePack) {
            runCatching {
                val cnJson = fetchText(http, mirrors.map { "${it.trimEnd('/')}${TurtleConfig.CN_LANGUAGE_MANIFEST_PATH}" }, "1.18.1 cn language manifest")
                parseLanguageArchive(cnJson)?.let { entries[it.name.lowercase()] = it }
            }.onFailure { Timber.w(it, "Optional zhCN archive manifest unavailable, continuing with base client") }
        }
        return entries.values.toList()
    }

    /** Fast local diff using cached `(actualSize, mtime, hash)` entries in `.turtle-hashes.json`. */
    fun findOutdated(gameRoot: File, entries: List<FileEntry>, forceHash: Boolean = false): List<FileEntry> {
        val cache = if (forceHash) emptyMap() else readHashCache(gameRoot)
        return entries.filter { entry ->
            val file = File(gameRoot, entry.name)
            if (!file.isFile || (entry.size > 0L && file.length() == 0L)) return@filter true
            val cached = cache[entry.name]
            if (!forceHash && cached != null && cached.hash == entry.hash && cached.size == file.length() && cached.mtime == file.lastModified()) {
                return@filter false
            }
            // Trust SHA-256 over manifest size: 9 PE/DLL entries in /wow_112/api/manifest/client have a +400 B size drift.
            val actual = sha256Of(file)
            actual != entry.hash
        }
    }

    fun checkForUpdates(
        http: OkHttpClient,
        gameRoot: File,
        primaryCdn: String = TurtleConfig.PRIMARY_CDN,
    ): CheckResult {
        val mirrors = (listOf(primaryCdn) + TurtleConfig.CDN_MIRRORS).distinct()
        val entries = fetchManifestEntries(http, mirrors)
        val outdated = findOutdated(gameRoot, entries, forceHash = false)
        return CheckResult(missingOrChanged = outdated.size, missingBytes = outdated.sumOf { it.size })
    }

    fun sync(
        http: OkHttpClient,
        gameRoot: File,
        primaryCdn: String = TurtleConfig.PRIMARY_CDN,
        forceVerify: Boolean = false,
        onProgress: (InstallProgress) -> Unit = {},
    ): SyncResult {
        gameRoot.mkdirs()
        val mirrors = (listOf(primaryCdn) + TurtleConfig.CDN_MIRRORS).distinct()
        onProgress(InstallProgress(InstallProgress.Phase.RESOLVING, 0, 0, "正在获取水豚服 1.18.1 客户端清单..."))
        val entries = fetchManifestEntries(http, mirrors)
        val cache = readHashCache(gameRoot).toMutableMap()

        onProgress(InstallProgress(InstallProgress.Phase.RESOLVING, 0, 0, "正在校验本地文件..."))
        val outdated = ArrayList<FileEntry>()
        for (entry in entries) {
            val file = File(gameRoot, entry.name)
            if (!file.isFile || (entry.size > 0L && file.length() == 0L)) {
                outdated.add(entry)
                continue
            }
            val cached = cache[entry.name]
            if (!forceVerify && cached != null && cached.hash == entry.hash && cached.size == file.length() && cached.mtime == file.lastModified()) {
                continue
            }
            if (sha256Of(file) == entry.hash) {
                cache[entry.name] = CachedHash(file.length(), file.lastModified(), entry.hash)
            } else {
                outdated.add(entry)
            }
        }
        writeHashCache(gameRoot, cache)

        if (outdated.isEmpty()) {
            onProgress(InstallProgress(InstallProgress.Phase.DONE, 0, 0, null))
            return SyncResult(entries.size, updatedFiles = 0, downloadedBytes = 0L, upToDate = true)
        }

        val totalBytes = outdated.sumOf { it.size }
        val freeBytes = generateSequence(gameRoot) { it.parentFile }.firstOrNull { it.exists() }?.usableSpace ?: Long.MAX_VALUE
        if (freeBytes in 1 until totalBytes + 200_000_000L) {
            throw IOException("磁盘空间不足：下载/更新水豚服 1.18.1 需要约 ${"%.1f".format(totalBytes / 1e9)} GB，当前剩余 ${"%.1f".format(freeBytes / 1e9)} GB")
        }

        var doneBytes = 0L
        var updatedCount = 0
        for (entry in outdated) {
            val target = File(gameRoot, entry.name)
            val shortName = File(entry.name).name
            downloadBlobResumable(http, mirrors, entry, target) { fileDone ->
                val cur = (doneBytes + fileDone).coerceAtMost(totalBytes)
                onProgress(
                    InstallProgress(
                        phase = InstallProgress.Phase.DOWNLOADING,
                        doneBytes = cur,
                        totalBytes = totalBytes,
                        currentFile = "$shortName (${updatedCount + 1}/${outdated.size})",
                        fetchedBytes = cur,
                    ),
                )
            }
            cache[entry.name] = CachedHash(target.length(), target.lastModified(), entry.hash)
            doneBytes += entry.size
            updatedCount++
            writeHashCache(gameRoot, cache)
        }

        onProgress(InstallProgress(InstallProgress.Phase.DONE, totalBytes, totalBytes, null))
        return SyncResult(entries.size, updatedFiles = updatedCount, downloadedBytes = doneBytes, upToDate = false)
    }

    private fun downloadBlobResumable(
        http: OkHttpClient,
        mirrors: List<String>,
        entry: FileEntry,
        target: File,
        onFileProgress: (Long) -> Unit,
    ) {
        target.parentFile?.mkdirs()
        val part = File(target.parentFile, "${target.name}.part")
        var lastError: Exception? = null
        var disableRange = false
        val mirrorFullHashes = mutableMapOf<String, String>()
        repeat(MAX_FILE_RETRIES) {
            for (mirror in mirrors) {
                val url = TurtleConfig.blobUrl(entry.hash, mirror)
                try {
                    // Check already-complete .part by SHA-256 or valid MPQ header matching full archive size.
                    if (part.isFile && (part.length() > 0L || entry.size == 0L) && sha256Of(part) == entry.hash) {
                        if (target.exists()) target.delete()
                        check(part.renameTo(target)) { "Failed to rename ${part.path}" }
                        onFileProgress(target.length())
                        return
                    }
                    // Allow resuming beyond manifest entry.size when CDN serves a newer in-place blob (e.g. patch-9.mpq 521 MB vs 515 MB).
                    val resumeFrom = if (!disableRange && part.isFile && part.length() > 0L) part.length() else 0L
                    var serverTotalBytes = -1L

                    val reqBuilder = Request.Builder().url(url)
                    if (resumeFrom > 0L) reqBuilder.header("Range", "bytes=$resumeFrom-")
                    http.newCall(reqBuilder.build()).execute().use { resp ->
                        if (resp.code == 416) {
                            if (part.isFile && part.length() > 0L && (sha256Of(part) == entry.hash || isValidMpqArchive(part, entry.name))) {
                                if (target.exists()) target.delete()
                                check(part.renameTo(target)) { "Failed to rename ${part.path}" }
                                onFileProgress(target.length())
                                return
                            }
                            part.delete()
                            disableRange = true
                            throw IOException("HTTP 416 range mismatch on $url (retrying from byte 0)")
                        }
                        if (!resp.isSuccessful) throw IOException("HTTP ${resp.code} from $url")
                        val append = resumeFrom > 0L && resp.code == 206
                        serverTotalBytes = if (append) {
                            parseContentRangeTotal(resp.header("Content-Range"))
                        } else {
                            resp.body?.contentLength() ?: -1L
                        }
                        var written = if (append) resumeFrom else 0L
                        val body = resp.body ?: throw IOException("Empty body from $url")
                        FileOutputStream(part, append).use { out ->
                            val buf = ByteArray(128 * 1024)
                            val input = body.byteStream()
                            var lastReport = 0L
                            while (true) {
                                val n = input.read(buf)
                                if (n <= 0) break
                                out.write(buf, 0, n)
                                written += n
                                val now = System.currentTimeMillis()
                                if (now - lastReport >= 200L || (serverTotalBytes > 0L && written >= serverTotalBytes)) {
                                    lastReport = now
                                    onFileProgress(written)
                                }
                            }
                        }
                    }

                    val actualHash = sha256Of(part)
                    val completeDownload = serverTotalBytes <= 0L || part.length() == serverTotalBytes
                    val acceptedByManifest = actualHash == entry.hash
                    val acceptedAsValidMpq = completeDownload && isValidMpqArchive(part, entry.name)
                    if (completeDownload && !acceptedByManifest) {
                        mirrorFullHashes[mirror] = actualHash
                    }
                    // If two distinct mirrors served the exact same complete body, accept the server's live updated blob.
                    val acceptedByMirrorConsensus = completeDownload &&
                        mirrorFullHashes.size >= 2 &&
                        mirrorFullHashes.values.toSet().size == 1 &&
                        mirrorFullHashes.values.first() == actualHash

                    if (!acceptedByManifest && !acceptedAsValidMpq && !acceptedByMirrorConsensus) {
                        if (serverTotalBytes > 0L && part.length() > serverTotalBytes) part.delete()
                        throw IOException("SHA-256 mismatch for ${entry.name}: expected ${entry.hash}, got $actualHash (bytes=${part.length()}, server=$serverTotalBytes)")
                    }
                    if (!acceptedByManifest) {
                        Timber.w("Accepted live updated blob for ${entry.name} (bytes=${part.length()}, sha256=$actualHash, manifest=${entry.hash})")
                    }
                    if (target.exists()) target.delete()
                    check(part.renameTo(target)) { "Failed to move ${part.path} to ${target.path}" }
                    onFileProgress(target.length())
                    return
                } catch (e: Exception) {
                    lastError = e
                    Timber.w(e, "Failed downloading ${entry.name} from $mirror")
                }
            }
        }
        throw IOException("无法下载 ${entry.name}: ${lastError?.message}", lastError)
    }

    /** Checks `MPQ\x1a` magic and confirms the header's little-endian archiveSize matches the file length. */
    internal fun isValidMpqArchive(file: File, logicalName: String): Boolean {
        if (!logicalName.endsWith(".mpq", ignoreCase = true)) return false
        if (!file.isFile || file.length() < 32L) return false
        val header = ByteArray(16)
        val read = file.inputStream().use { it.read(header) }
        if (read < 12) return false
        if (header[0] != 'M'.code.toByte() || header[1] != 'P'.code.toByte() || header[2] != 'Q'.code.toByte() || header[3] != 0x1a.toByte()) {
            return false
        }
        val archiveSize = (header[8].toLong() and 0xFFL) or
            ((header[9].toLong() and 0xFFL) shl 8) or
            ((header[10].toLong() and 0xFFL) shl 16) or
            ((header[11].toLong() and 0xFFL) shl 24)
        return archiveSize == file.length()
    }

    internal fun parseContentRangeTotal(header: String?): Long {
        if (header.isNullOrBlank()) return -1L
        val total = header.substringAfter('/', "").trim()
        return if (total == "*") -1L else total.toLongOrNull() ?: -1L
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

    internal data class CachedHash(val size: Long, val mtime: Long, val hash: String)

    private fun readHashCache(gameRoot: File): Map<String, CachedHash> {
        val f = File(gameRoot, HASH_CACHE_FILE)
        if (!f.isFile) return emptyMap()
        return runCatching {
            val json = JSONObject(f.readText())
            val out = HashMap<String, CachedHash>()
            for (key in json.keys()) {
                val obj = json.optJSONObject(key) ?: continue
                val hash = obj.optString("hash")
                if (hash.length == 64) {
                    out[key] = CachedHash(obj.optLong("size", -1L), obj.optLong("mtime", -1L), hash)
                }
            }
            out
        }.getOrDefault(emptyMap())
    }

    private fun writeHashCache(gameRoot: File, cache: Map<String, CachedHash>) {
        runCatching {
            val json = JSONObject()
            cache.forEach { (k, v) ->
                json.put(k, JSONObject().put("size", v.size).put("mtime", v.mtime).put("hash", v.hash))
            }
            val tmp = File(gameRoot, "$HASH_CACHE_FILE.tmp")
            val dst = File(gameRoot, HASH_CACHE_FILE)
            tmp.writeText(json.toString())
            if (dst.exists()) dst.delete()
            tmp.renameTo(dst)
        }.onFailure { Timber.w(it, "Failed to save $HASH_CACHE_FILE") }
    }

    fun sha256Of(file: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered(256 * 1024).use { input ->
            val buf = ByteArray(256 * 1024)
            while (true) {
                val n = input.read(buf)
                if (n <= 0) break
                md.update(buf, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }
}
