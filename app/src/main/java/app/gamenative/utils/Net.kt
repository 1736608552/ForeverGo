package app.gamenative.utils

import java.io.File
import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.joinAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import timber.log.Timber

object Net {
    val http: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(30, TimeUnit.SECONDS)
            .readTimeout(60, TimeUnit.SECONDS)
            .writeTimeout(30, TimeUnit.SECONDS)
            .callTimeout(5, TimeUnit.MINUTES)
            .pingInterval(30, TimeUnit.SECONDS)
            .retryOnConnectionFailure(true)
            .build()
    }

    val downloadHttp: OkHttpClient by lazy {
        http.newBuilder()
            .readTimeout(5, TimeUnit.MINUTES)
            .callTimeout(0, TimeUnit.MILLISECONDS)
            .protocols(listOf(Protocol.HTTP_1_1))
            .build()
    }

    /** Release-metadata calls: fail over quickly instead of hanging on a blocked api.github.com connection. */
    val apiHttp: OkHttpClient by lazy {
        http.newBuilder()
            .connectTimeout(6, TimeUnit.SECONDS)
            .readTimeout(8, TimeUnit.SECONDS)
            .callTimeout(12, TimeUnit.SECONDS)
            .build()
    }

    /** Short-lived client for mirror speed probes: a dead proxy must not hold the UI for the 30 s API timeout. */
    private val probeHttp: OkHttpClient by lazy {
        downloadHttp.newBuilder()
            .connectTimeout(5, TimeUnit.SECONDS)
            .readTimeout(6, TimeUnit.SECONDS)
            .callTimeout(8, TimeUnit.SECONDS)
            .build()
    }

    private data class HostProbe(val url: String, val bytesPerSec: Double, val total: Long)

    /**
     * Races a small Range read against every mirror and ranks them by measured throughput. A proxy that is reachable
     * but crawls at 20 kB/s is as bad as one that times out: both must lose to a faster host. Never throws.
     */
    private suspend fun probeHosts(urls: List<String>, probeBytes: Long = 512L * 1024L): List<HostProbe> = coroutineScope {
        urls.map { url ->
            async(Dispatchers.IO) {
                runCatching {
                    withTimeout(8000L) {
                        val started = System.nanoTime()
                        probeHttp.newCall(Request.Builder().url(url).header("Range", "bytes=0-${probeBytes - 1}").build()).execute().use { rsp ->
                            check(rsp.code == 206 || rsp.code == 200) { "HTTP ${rsp.code}" }
                            val body = rsp.body ?: error("no body")
                            var read = 0L
                            val buf = ByteArray(16 * 1024)
                            val input = body.byteStream()
                            while (read < probeBytes) {
                                val n = input.read(buf, 0, minOf(buf.size.toLong(), probeBytes - read).toInt())
                                if (n <= 0) break
                                read += n
                            }
                            check(read > 0L) { "empty probe" }
                            val seconds = maxOf((System.nanoTime() - started) / 1_000_000_000.0, 0.001)
                            val total = rsp.header("Content-Range")?.substringAfterLast('/')?.toLongOrNull()
                                ?: body.contentLength().takeIf { it > read } ?: 0L
                            HostProbe(url, read / seconds, total)
                        }
                    }
                }.getOrNull()
            }
        }.awaitAll().filterNotNull().sortedByDescending { it.bytesPerSec }
    }

    /** Downloads from the fastest reachable mirror(s), splitting bytes across hosts so their bandwidth adds up. */
    suspend fun fetchFileParallel(
        urls: List<String>,
        dest: File,
        onProgress: (Float) -> Unit,
        threads: Int = 8,
    ) = withContext(Dispatchers.IO) {
        if (urls.size == 1) return@withContext fetchFileParallel(urls.first(), dest, onProgress, threads)
        val ranked = probeHosts(urls)
        val hosts = ranked.map { it.url }.ifEmpty { urls }
        val total = ranked.firstOrNull { it.total > 0L }?.total
        if (total == null || total < 8L * 1024 * 1024 || hosts.size == 1) {
            return@withContext fetchFileParallel(hosts.first(), dest, onProgress, threads)
        }

        val count = threads.coerceIn(2, 12)
        val chunk = (total + count - 1) / count
        val ranges = (0 until count).mapNotNull { i ->
            val from = i * chunk
            if (from >= total) null else i to (from..minOf(from + chunk - 1, total - 1))
        }
        val tmp = File(dest.absolutePath + ".part")
        val parts = ranges.map { (i, _) -> File(dest.absolutePath + ".part.$i") }
        val done = java.util.concurrent.atomic.AtomicLong(0L)
        val shownPermille = java.util.concurrent.atomic.AtomicLong(0L)
        try {
            coroutineScope {
                ranges.map { (i, byteRange) ->
                    launch(Dispatchers.IO) {
                        val order = hosts.indices.map { (it + i) % hosts.size }
                        var last: Throwable? = null
                        for (h in order) {
                            try {
                                val req = Request.Builder().url(hosts[h])
                                    .header("Range", "bytes=${byteRange.first}-${byteRange.last}").build()
                                downloadHttp.newCall(req).execute().use { rsp ->
                                    check(rsp.code == 206) { "shard $i HTTP ${rsp.code}" }
                                    val body = rsp.body ?: error("empty shard $i")
                                    parts[i].outputStream().use { out -> body.byteStream().copyTo(out, 16 * 1024) }
                                    val want = byteRange.last - byteRange.first + 1
                                    check(parts[i].length() == want) { "short shard $i: ${parts[i].length()} != $want" }
                                }
                                last = null
                                break
                            } catch (e: CancellationException) {
                                throw e
                            } catch (e: Exception) {
                                last = e
                                parts[i].delete()
                            }
                        }
                        if (last != null) throw IOException("shard $i failed on every mirror", last)
                        val permille = (done.addAndGet(byteRange.last - byteRange.first + 1) * 1000L / total).toInt().toLong()
                        while (true) {
                            val prev = shownPermille.get()
                            if (permille <= prev || shownPermille.compareAndSet(prev, permille)) break
                        }
                        onProgress(shownPermille.get() / 1000f)
                    }
                }.joinAll()
            }
            tmp.outputStream().use { out -> parts.forEach { part -> part.inputStream().use { it.copyTo(out, 64 * 1024) } } }
            check(tmp.length() == total) { "incomplete parallel download: ${tmp.length()} != $total" }
            if (!tmp.renameTo(dest)) {
                tmp.copyTo(dest, overwrite = true)
                tmp.delete()
            }
        } catch (e: CancellationException) {
            parts.forEach { it.delete() }
            tmp.delete()
            throw e
        } catch (e: Exception) {
            parts.forEach { it.delete() }
            tmp.delete()
            throw e
        } finally {
            parts.forEach { it.delete() }
            tmp.delete()
        }
    }

    suspend fun fetchFile(
        url: String,
        dest: File,
        onProgress: (Float) -> Unit,
    ) = withContext(Dispatchers.IO) {
        val tmp = File(dest.absolutePath + ".part")
        try {
            downloadHttp.newCall(Request.Builder().url(url).build()).execute().use { rsp ->
                check(rsp.isSuccessful) { "HTTP ${rsp.code}" }
                val body = rsp.body ?: error("empty body")
                val total = body.contentLength()
                tmp.outputStream().use { out ->
                    val input = body.byteStream()
                    val buf = ByteArray(8 * 1024)
                    var read = 0L
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        if (n == 0) continue
                        out.write(buf, 0, n)
                        read += n
                        if (total > 0) onProgress(read.toFloat() / total)
                    }
                }
                if (total > 0 && tmp.length() != total) {
                    tmp.delete()
                    error("incomplete download")
                }
                if (!tmp.renameTo(dest)) {
                    tmp.copyTo(dest, overwrite = true)
                    tmp.delete()
                }
            }
        } catch (e: Exception) {
            tmp.delete()
            throw e
        }
    }

    /**
     * Parallel HTTP Range download for large release assets. GitHub's release CDN is single-stream slow from mainland
     * China mobile/telecom, but aggregates several times the throughput across parallel byte ranges. Probes with a
     * 1-byte Range first and falls back to [fetchFile] when the host/mirror does not support 206 Partial Content.
     */
    suspend fun fetchFileParallel(
        url: String,
        dest: File,
        onProgress: (Float) -> Unit,
        threads: Int = 8,
    ) = withContext(Dispatchers.IO) {
        val total = runCatching {
            downloadHttp.newCall(Request.Builder().url(url).header("Range", "bytes=0-0").build()).execute().use { rsp ->
                val range = rsp.header("Content-Range") ?: error("no Content-Range (HTTP ${rsp.code})")
                check(rsp.code == 206) { "no 206 Partial Content (HTTP ${rsp.code})" }
                check(rsp.header("Accept-Ranges")?.contains("bytes", ignoreCase = true) != false) { "Accept-Ranges missing" }
                range.substringAfterLast('/').toLongOrNull()?.takeIf { it > 0 } ?: error("bad Content-Range: $range")
            }
        }.getOrNull()
        if (total == null || total < 8L * 1024 * 1024) return@withContext fetchFile(url, dest, onProgress)

        val count = threads.coerceIn(2, 12)
        val chunk = (total + count - 1) / count
        val ranges = (0 until count).mapNotNull { i ->
            val from = i * chunk
            if (from >= total) null else i to (from..minOf(from + chunk - 1, total - 1))
        }
        val tmp = File(dest.absolutePath + ".part")
        val parts = ranges.map { (i, _) -> File(dest.absolutePath + ".part.$i") }
        val done = java.util.concurrent.atomic.AtomicLong(0L)
        val shownPermille = java.util.concurrent.atomic.AtomicLong(0L)
        try {
            kotlinx.coroutines.coroutineScope {
                ranges.map { (i, byteRange) ->
                    launch(Dispatchers.IO) {
                        val req = Request.Builder().url(url)
                            .header("Range", "bytes=${byteRange.first}-${byteRange.last}")
                            .build()
                        downloadHttp.newCall(req).execute().use { rsp ->
                            check(rsp.code == 206) { "shard $i HTTP ${rsp.code}" }
                            val body = rsp.body ?: error("empty shard $i")
                            val part = parts[i]
                            part.outputStream().use { out -> body.byteStream().copyTo(out, 16 * 1024) }
                            val want = byteRange.last - byteRange.first + 1
                            check(part.length() == want) { "short shard $i: ${part.length()} != $want" }
                        }
                        val permille = (done.addAndGet(byteRange.last - byteRange.first + 1) * 1000L / total).toInt().toLong()
                        while (true) {
                            val prev = shownPermille.get()
                            if (permille <= prev || shownPermille.compareAndSet(prev, permille)) break
                        }
                        onProgress(shownPermille.get() / 1000f)
                    }
                }.joinAll()
            }
            tmp.outputStream().use { out -> parts.forEach { part -> part.inputStream().use { it.copyTo(out, 64 * 1024) } } }
            check(tmp.length() == total) { "incomplete parallel download: ${tmp.length()} != $total" }
            if (!tmp.renameTo(dest)) {
                tmp.copyTo(dest, overwrite = true)
                tmp.delete()
            }
        } catch (e: CancellationException) {
            parts.forEach { it.delete() }
            tmp.delete()
            throw e
        } catch (e: Exception) {
            parts.forEach { it.delete() }
            tmp.delete()
            throw e
        } finally {
            parts.forEach { it.delete() }
            tmp.delete()
        }
    }

    /** Reports -1 at the start of each attempt until the total size is known. */
    suspend fun fetchFileWithFallback(
        fileName: String,
        dest: File,
        onProgress: (Float) -> Unit,
    ) = withContext(Dispatchers.IO) {
        try {
            onProgress(-1f)
            fetchFile("https://downloads.gamenative.app/$fileName", dest, onProgress)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Timber.w(e, "Primary download failed; retrying with fallback URL")
            try {
                onProgress(-1f)
                fetchFile("https://pub-9fcd5294bd0d4b85a9d73615bf98f3b5.r2.dev/$fileName", dest, onProgress)
            } catch (e2: CancellationException) {
                throw e2
            } catch (e2: Exception) {
                dest.delete()
                throw IOException(
                    "Failed to download $fileName. Please check your network connection or try a VPN.",
                    e2,
                )
            }
        }
    }
}
