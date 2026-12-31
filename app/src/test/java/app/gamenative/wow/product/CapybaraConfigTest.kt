package app.gamenative.wow.product

import app.gamenative.wow.addons.AddonTarget
import app.gamenative.wow.addons.FlavorRules
import app.gamenative.wow.addons.TocParser
import app.gamenative.wow.addons.addonTarget
import app.gamenative.wow.install.CapybaraDownloader
import app.gamenative.wow.install.CapybaraPatchSync
import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CapybaraConfigTest {

    @Test
    fun rewritesCosOriginToCdnMirror() {
        val cosUrl = "https://shuitun-1358354172.cos.ap-shanghai.myqcloud.com/wow_classic_era/base/CapyClient114-enUS-20261030-2155.zip"
        assertEquals(
            "https://shuitun.huaijiufu.com/wow_classic_era/base/CapyClient114-enUS-20261030-2155.zip",
            CapybaraConfig.rewriteCosToCdn(cosUrl),
        )
        assertEquals(
            "https://capycdn.b-cdn.net/wow_classic_era/base/CapyClient114-enUS-20261030-2155.zip",
            CapybaraConfig.rewriteCosToCdn(cosUrl, "https://capycdn.b-cdn.net/"),
        )
        val other = "https://example.com/file.zip?x=1"
        assertEquals(other, CapybaraConfig.rewriteCosToCdn(other))
    }

    @Test
    fun detectsClassicEraWithoutBuildInfoWhilePreservingLegacyDetectProduct() {
        val root = Files.createTempDirectory("capy1142").toFile()
        File(root, "_classic_era_").mkdirs()
        File(root, "_classic_era_/WowClassic.exe").writeText("mz")
        File(root, "Data").mkdirs()
        File(root, "Data/dummy.idx").writeText("idx")

        assertNull(detectProduct(root))
        assertEquals(WowProduct.CLASSIC_ERA, detectSupportedProduct(root))
        assertEquals("WowClassic.exe", WowProduct.CLASSIC_ERA.resolveExeName(root))
        assertTrue(WowProduct.CLASSIC_ERA.usesX64Exe(root))
        assertTrue(WowProduct.CLASSIC_ERA.supportsTouch)
    }

    @Test
    fun detectsTurtle1181RootWowExeWithMpqData() {
        val root = Files.createTempDirectory("turtle1181").toFile()
        File(root, "wow.exe").writeText("mz")
        File(root, "Data").mkdirs()
        File(root, "Data/patch.MPQ").writeText("mpq")

        assertNull(detectProduct(root))
        assertEquals(WowProduct.TURTLE, detectSupportedProduct(root))
        assertEquals("wow.exe", WowProduct.TURTLE.resolveExeName(root))
        assertTrue(WowProduct.TURTLE.usesX64Exe(root))
        assertTrue(WowProduct.TURTLE.isLegacyVanilla)
        assertFalse(WowProduct.TURTLE.supportsTouch)
        assertEquals(root, WowProduct.TURTLE.resolveDir(root))
        assertEquals(11200..11299, AddonTarget.TURTLE_1120.main.interfaces)
        assertEquals(AddonTarget.TURTLE_1120, GameVersion.TURTLE.addonTarget())
    }

    @Test
    fun addonCompatibilityChecks1142Range() {
        val both = TocParser.parse("ForeverGo", "ForeverGo.toc", "## Interface: 16001, 11402\n## Title: ForeverGo\n")
        val era115 = TocParser.parse("Other", "Other.toc", "## Interface: 11507\n## Title: Other\n")
        assertTrue(FlavorRules.isCompatibleWith1142(listOf(both)))
        assertFalse(FlavorRules.isCompatibleWith1142(listOf(era115)))
        assertEquals(11400..11499, AddonTarget.CAPYBARA_1142.main.interfaces)
        assertEquals(AddonTarget.CAPYBARA_1142, GameVersion.CLASSIC_ERA.addonTarget())
    }

    @Test
    fun parsesBaseClientAndExePatchMetadata() {
        val base = CapybaraDownloader.parseBaseClientInfo(
            """{"format":1,"version":"20261030-2155","url":"https://shuitun-1358354172.cos.ap-shanghai.myqcloud.com/wow_classic_era/base/CapyClient114.zip","size":100,"sha256":"AABB","unpacked_size":120,"files":10}""",
        )
        assertEquals("20261030-2155", base.version)
        assertEquals("aabb", base.sha256)
        assertEquals("https://shuitun.huaijiufu.com/wow_classic_era/base/CapyClient114.zip", base.downloadUrl())

        val exe = CapybaraDownloader.parseExePatchInfo(
            """{"path":"_classic_era_/WowClassic.exe","sha256":"CCDD","size":50,"url":"https://shuitun.huaijiufu.com/exe","replaces":["EEFF"]}""",
        )
        assertEquals("_classic_era_/WowClassic.exe", exe.path)
        assertEquals(listOf("eeff"), exe.replaces)
    }

    @Test
    fun flattensSingleWrapperFolderContainingClassicEra() {
        val dest = Files.createTempDirectory("capy-flat").toFile()
        val wrapper = File(dest, "CapyClient114").apply { mkdirs() }
        File(wrapper, "_classic_era_").mkdirs()
        File(wrapper, "_classic_era_/WowClassic.exe").writeText("mz")
        File(wrapper, "Data").mkdirs()
        File(wrapper, "Data/test.idx").writeText("idx")

        CapybaraDownloader.flattenSingleRootIfNeeded(dest)

        assertTrue(File(dest, "_classic_era_/WowClassic.exe").isFile)
        assertTrue(File(dest, "Data/test.idx").isFile)
        assertFalse(wrapper.exists())
    }

    @Test
    fun parsesVersionsAndSafeManifestEntries() {
        val versions = """
            Region!STRING:0|BuildConfig!HEX:16|CDNConfig!HEX:16|KeyRing!HEX:16|BuildId!DEC:4|VersionsName!String:0|ProductConfig!HEX:16
            cn|5bde2f99ab0500d41f2f3885abf572b5|d02af42b958756cdca0e86faa6bb7f6b||42597|1.14.2.42597|53020d32e1a25648c8e1eafd5771935f
        """.trimIndent()
        val info = CapybaraPatchSync.parseVersions(versions)!!
        assertEquals("5bde2f99ab0500d41f2f3885abf572b5", info.buildConfig)
        assertEquals("42597", info.buildId)
        assertEquals("1.14.2.42597", info.versionsName)

        val manifest = """
            # capy build 5bde2f99ab0500d41f2f3885abf572b5
            config/5b/de/5bde2f99ab0500d41f2f3885abf572b5	667
            data/00/00/000032da0eb4fa38b5baf96a8745e982	4570
            ../evil/file	10
            /abs/path	10
            other/dir/file	10
        """.trimIndent()
        val parsed = CapybaraPatchSync.parseManifest(manifest)
        assertEquals(2, parsed.size)
        assertEquals("config/5b/de/5bde2f99ab0500d41f2f3885abf572b5", parsed[0].relativePath)
        assertEquals(4570L, parsed[1].size)
    }

    @Test
    fun downloadResumableVerifiesCompletePartWithoutRangeRequest() {
        val dir = Files.createTempDirectory("capy-part").toFile()
        val target = File(dir, "sample.bin")
        val part = File(dir, "sample.bin.part").apply { writeBytes("hello-capybara".toByteArray()) }
        val expectedSha = CapybaraDownloader.sha256Of(part)

        val result = CapybaraDownloader.downloadResumable(
            http = okhttp3.OkHttpClient(),
            url = "https://invalid.example/should-not-be-called",
            target = target,
            expectedSha256 = expectedSha,
            expectedSize = part.length(),
        )
        assertEquals(target, result)
        assertTrue(target.isFile)
        assertFalse(part.exists())
        assertEquals("hello-capybara", target.readText())
    }
}
