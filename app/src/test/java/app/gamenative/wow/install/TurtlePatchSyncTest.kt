package app.gamenative.wow.install

import app.gamenative.wow.product.TurtleConfig
import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TurtlePatchSyncTest {

    @Test
    fun parsesClientManifestPatchesAndRejectsUnsafePaths() {
        val hashA = "a".repeat(64)
        val hashB = "b".repeat(64)
        val hashC = "c".repeat(64)
        val json = """
            {
              "client": [
                {"name": "WoW.exe", "type": "file", "hash": "$hashA", "size": 4907408, "mtime": 1798264000},
                {"name": "../evil.exe", "type": "file", "hash": "$hashB", "size": 10},
                {"name": "Data/patch-2.MPQ", "type": "dir", "hash": "$hashB", "size": 0}
              ],
              "patches": [
                {
                  "name": "patch-9",
                  "fullArchive": {"name": "Data/patch-9.mpq", "type": "file", "hash": "$hashC", "size": 515023454, "mtime": 1793682049}
                }
              ]
            }
        """.trimIndent()
        val entries = TurtlePatchSync.parseClientManifest(json)
        assertEquals(2, entries.size)
        assertEquals("WoW.exe", entries[0].name)
        assertEquals("Data/patch-9.mpq", entries[1].name)
        assertEquals(hashC, entries[1].hash)
    }

    @Test
    fun parsesLanguageArchiveAndRewritesCosUrl() {
        val hashZ = "f".repeat(64)
        val cnJson = """
            {"key":"cn","name":"cn","fullArchive":{"name":"Data/patch-Z.mpq","type":"file","hash":"$hashZ","size":334752591}}
        """.trimIndent()
        val entry = TurtlePatchSync.parseLanguageArchive(cnJson)
        assertNotNull(entry)
        assertEquals("Data/patch-Z.mpq", entry!!.name)
        assertEquals(
            "https://shuitun.huaijiufu.com/wow_112/blobs/$hashZ",
            TurtleConfig.blobUrl(hashZ),
        )
        assertEquals(
            "https://launcher.capycraft.io/files/cdn/wow_112/blobs/$hashZ",
            TurtleConfig.rewriteCosToCdn(
                "https://shuitun-1358354172.cos.ap-shanghai.myqcloud.com/wow_112/blobs/$hashZ",
                TurtleConfig.FALLBACK_CDN,
            ),
        )
    }

    @Test
    fun findOutdatedMatchesBySizeAndSha256() {
        val root = Files.createTempDirectory("turtle-sync").toFile()
        val okFile = File(root, "realmlist.wtf").apply { writeText("SET realmList \"apac.capycraft.io\"\n") }
        val okHash = TurtlePatchSync.sha256Of(okFile)
        val entries = listOf(
            // Even with manifest size drift (+400 bytes), matching SHA-256 counts as up to date.
            TurtleConfig.FileEntry("realmlist.wtf", okHash, okFile.length() + 400L),
            TurtleConfig.FileEntry("WoW.exe", "0".repeat(64), 4907408),
        )
        val outdated = TurtlePatchSync.findOutdated(root, entries, forceHash = true)
        assertEquals(1, outdated.size)
        assertEquals("WoW.exe", outdated[0].name)
    }

    @Test
    fun installScannerDetectsLocal1181WithoutBuildInfo() {
        val storage = Files.createTempDirectory("turtle-scan").toFile()
        val game = File(storage, "Capybara 1.18.1").apply { mkdirs() }
        File(game, "WoW.exe").writeText("mz")
        File(game, "Data").mkdirs()
        File(game, "Data/patch-2.MPQ").writeText("mpq")

        val found = app.gamenative.wow.product.InstallScanner.scan(listOf(storage))
        assertEquals(1, found.size)
        assertEquals(app.gamenative.wow.product.WowProduct.TURTLE, found[0].product)
        assertEquals(game.absolutePath, found[0].root)
    }

    @Test
    fun validatesMpqHeaderAndContentRange() {
        val root = Files.createTempDirectory("turtle-mpq").toFile()
        val f = File(root, "patch-9.mpq")
        val bytes = ByteArray(48)
        bytes[0] = 'M'.code.toByte(); bytes[1] = 'P'.code.toByte(); bytes[2] = 'Q'.code.toByte(); bytes[3] = 0x1a.toByte()
        bytes[8] = 48.toByte()
        f.writeBytes(bytes)
        assertTrue(TurtlePatchSync.isValidMpqArchive(f, "Data/patch-9.mpq"))
        assertFalse(TurtlePatchSync.isValidMpqArchive(f, "Data/other.bin"))
        bytes[8] = 99.toByte()
        f.writeBytes(bytes)
        assertFalse(TurtlePatchSync.isValidMpqArchive(f, "Data/patch-9.mpq"))
        assertEquals(521400843L, TurtlePatchSync.parseContentRangeTotal("bytes 100-200/521400843"))
        assertEquals(-1L, TurtlePatchSync.parseContentRangeTotal("bytes 100-200/*"))
    }

    @Test
    fun zeroByteFileMatchesManifestAndIsNotOutdated() {
        val root = Files.createTempDirectory("turtle-empty").toFile()
        val emptyFile = File(root, "dlls.txt")
        emptyFile.writeBytes(ByteArray(0))
        val emptySha = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        val entry = TurtleConfig.FileEntry("dlls.txt", emptySha, 0L)
        assertTrue(TurtlePatchSync.findOutdated(root, listOf(entry)).isEmpty())
    }

    @Test
    fun vanillaAddonUsesPureLua50Syntax() {
        val code = File("src/main/assets/wow/addons/ForeverGo_Vanilla/ForeverGo_Vanilla.lua")
            .readLines()
            .joinToString("\n") { it.substringBefore("--") }
        val toc = File("src/main/assets/wow/addons/ForeverGo_Vanilla/ForeverGo_Vanilla.toc").readText()
        assertTrue(toc.contains("## Interface: 11200"))
        assertFalse(code.contains("string.match"))
        assertFalse(code.contains("C_Item"))
        assertFalse(code.contains("C_Spell"))
        assertFalse(code.contains("C_Timer"))
        assertFalse(code.contains("hooksecurefunc"))
        assertFalse(code.contains("..."))
    }
}
