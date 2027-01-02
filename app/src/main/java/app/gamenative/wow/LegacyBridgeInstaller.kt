package app.gamenative.wow

import android.content.Context
import com.winlator.contents.ContentProfile
import com.winlator.contents.ContentsManager
import timber.log.Timber
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest

/**
 * Bundles the 1.12 Interact Bridge directly into the APK so players never have to manually rename DLLs or extract a zip:
 *  - Proxy `d3d9.dll` (from tools/bridge/, forwards all 18 DXVK exports to `d3d9_real.*` and loads ClassicAPI)
 *  - Official `ClassicAPI.dll` v1.27.9 (third-party GPL mod, NOT shipped in the original CapyWoW client)
 *  - Original DXVK `d3d9.dll` is renamed to `d3d9_real.dll` once and kept as a permanent backup.
 *
 * Idempotent and rename-safe: never renames our own proxy over `d3d9_real.dll`, and never installs the proxy
 * unless `d3d9_real.dll` exists on disk (otherwise EAT forwarders would jump to a missing module).
 */
object LegacyBridgeInstaller {
    private const val ASSET_DIR = "wow/bridge_1120"
    /** Our proxy DLL is tens of KB; DXVK's real d3d9.dll is several MB. 512 KB cleanly separates them. */
    private const val PROXY_MAX_BYTES = 512L * 1024L

    fun sync(context: Context, gameDir: File) {
        val r = runCatching {
            val proxy = context.assets.open("$ASSET_DIR/d3d9.dll").use { it.readBytes() }
            val capi = context.assets.open("$ASSET_DIR/ClassicAPI.dll").use { it.readBytes() }
            deployBridge(gameDir, proxy, capi) { findBundledDxvk32(context) }
        }
        r.onSuccess { Timber.i("LegacyBridgeInstaller: result=%s in %s", it, gameDir.absolutePath) }
            .onFailure { Timber.w(it, "LegacyBridgeInstaller: sync failed (non-fatal)") }
    }

    /** Pure filesystem implementation, separated for JVM unit tests. Returns a short status tag. */
    fun deployBridge(
        gameDir: File,
        proxyBytes: ByteArray,
        capiBytes: ByteArray,
        fallbackDxvk32: (() -> File?)? = null,
    ): String {
        if (proxyBytes.isEmpty() || proxyBytes.size >= PROXY_MAX_BYTES || capiBytes.isEmpty()) return "invalid-assets"
        gameDir.mkdirs()
        val d9 = File(gameDir, "d3d9.dll")
        val real = File(gameDir, "d3d9_real.dll")
        val capi = File(gameDir, "ClassicAPI.dll")

        val proxySha = sha256(proxyBytes)
        val d9Exists = d9.isFile
        val d9Size = if (d9Exists) d9.length() else 0L
        val d9Sha = if (d9Exists && d9Size < PROXY_MAX_BYTES) runCatching { sha256(d9.readBytes()) }.getOrDefault("") else ""
        val capiSha = sha256(capiBytes)
        val capiUpToDate = capi.isFile && runCatching { sha256(capi.readBytes()) }.getOrDefault("") == capiSha

        val alreadyProxied = d9Sha == proxySha || (d9Exists && d9Size in 1 until PROXY_MAX_BYTES && real.isFile)
        if (alreadyProxied) {
            if (d9Sha != proxySha) atomicWrite(d9, proxyBytes)
            if (!capiUpToDate) atomicWrite(capi, capiBytes)
            return "already"
        }

        if (!real.isFile) {
            if (d9.isFile && d9.length() >= PROXY_MAX_BYTES) {
                // Rename the original DXVK d3d9.dll to d3d9_real.dll once; never delete the backup.
                val moved = d9.renameTo(real) || runCatching {
                    d9.copyTo(real, overwrite = true)
                    d9.delete()
                    true
                }.getOrDefault(false)
                if (!moved || !real.isFile || real.length() <= 0L) return "failed-rename"
            } else {
                // Client folder itself has no DXVK d3d9.dll (DXVK lives in container syswow64): copy a 32-bit DXVK there.
                val fb = runCatching { fallbackDxvk32?.invoke() }.getOrNull()
                if (fb == null || !fb.isFile || fb.length() < PROXY_MAX_BYTES) return "skipped-no-dxvk"
                runCatching { fb.copyTo(real, overwrite = true) }.getOrElse { return "failed-copy-real" }
                if (!real.isFile || real.length() < PROXY_MAX_BYTES) return "failed-copy-real"
            }
        }

        if (!real.isFile) return "skipped-no-real"
        if (d9Sha != proxySha) atomicWrite(d9, proxyBytes)
        if (!capiUpToDate) atomicWrite(capi, capiBytes)
        return "installed"
    }

    private fun atomicWrite(target: File, bytes: ByteArray) {
        val tmp = File(target.parentFile, target.name + ".fg_tmp")
        FileOutputStream(tmp).use { out ->
            out.write(bytes)
            out.fd.sync()
        }
        if (!tmp.renameTo(target)) {
            try {
                target.writeBytes(bytes)
            } finally {
                tmp.delete()
            }
        }
    }

    private fun sha256(bytes: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
        return digest.joinToString("") { "%02x".format(it) }
    }

    /** Finds a bundled 32-bit DXVK d3d9.dll (inside DXVK content packs under syswow64/) when the game root has none. */
    private fun findBundledDxvk32(context: Context): File? {
        val root = runCatching {
            ContentsManager.getContentTypeDir(context, ContentProfile.ContentType.CONTENT_TYPE_DXVK)
        }.getOrNull() ?: return null
        if (!root.isDirectory) return null
        val stack = ArrayDeque<Pair<File, Int>>()
        root.listFiles()?.forEach { stack.add(it to 0) }
        while (stack.isNotEmpty()) {
            val (f, depth) = stack.removeLast()
            if (f.isDirectory) {
                if (depth < 4) f.listFiles()?.forEach { stack.add(it to depth + 1) }
            } else if (f.name == "d3d9.dll" && f.length() >= PROXY_MAX_BYTES && isI386Pe(f)) {
                return f
            }
        }
        return null
    }

    private fun isI386Pe(file: File): Boolean = runCatching {
        val head = file.readBytes().let { full -> if (full.size > 4096) full.copyOf(4096) else full }
        if (head.size < 64 || head[0] != 'M'.code.toByte() || head[1] != 'Z'.code.toByte()) return@runCatching false
        val peOff = (head[0x3C].toInt() and 0xFF) or ((head[0x3D].toInt() and 0xFF) shl 8)
        if (peOff + 6 > head.size) return@runCatching false
        val machine = (head[peOff + 4].toInt() and 0xFF) or ((head[peOff + 5].toInt() and 0xFF) shl 8)
        machine == 0x14C
    }.getOrDefault(false)
}
