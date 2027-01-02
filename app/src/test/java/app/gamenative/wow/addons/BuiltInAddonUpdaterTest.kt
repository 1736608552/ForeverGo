package app.gamenative.wow.addons

import app.gamenative.BuildConfig
import app.gamenative.wow.touch.TouchSpec
import java.io.File
import kotlinx.coroutines.runBlocking
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import okio.Buffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class BuiltInAddonUpdaterTest {
    @get:Rule
    val temp = TemporaryFolder()

    private fun fullZipBytes(marker: String) = TestZips.text(
        *(
            TouchSpec.ADDON_FOLDERS.map { "$it/$it.toc" to "## Interface: 11200\n## Version: $marker\n" } +
                TouchSpec.ADDON_FOLDERS.map { "$it/Init.lua" to "-- $marker $it" } +
                listOf(
                    "ModernSpellBook/ModernSpellBook.toc" to "## Interface: 11200\n",
                    "ModernMapMarkers/ModernMapMarkers.toc" to "## Interface: 11200\n",
                    "Bagnon/Bagnon.toc" to "## Interface: 11200\n",
                    "UnrelatedAddon/UnrelatedAddon.toc" to "## Interface: 11200\n",
                    "UnrelatedAddon/Injected.lua" to "-- should never be installed",
                )
            ).toTypedArray(),
    )

    @Test
    fun pickPackageChoosesNewestUploadedAddonZipAndSkipsDraftsAndBundles() {
        val json = """
            [
              {
                "tag_name": "turtle-v0.1.0-alpha.45",
                "draft": false,
                "assets": [
                  {"id": 200, "name": "ForeverGo-Turtle-turtle-v0.1.0-alpha.45-debug.apk", "size": 100, "browser_download_url": "https://example/1.apk"},
                  {"id": 201, "name": "ForeverGo-addon-turtle-v0.1.0-alpha.45.zip", "size": 16000, "browser_download_url": "https://example/a45.zip"},
                  {"id": 999, "name": "ForeverGo-FULL-UI-addon-v99.zip", "size": 99, "browser_download_url": "https://example/full.zip"}
                ]
              },
              {
                "tag_name": "addon-v99",
                "draft": true,
                "assets": [
                  {"id": 888, "name": "ForeverGo-addon-addon-v99.zip", "size": 1, "browser_download_url": "https://example/draft.zip"}
                ]
              },
              {
                "tag_name": "addon-v32",
                "draft": false,
                "assets": [
                  {"id": 150, "name": "ForeverGo-addon-addon-v32.zip", "size": 15000, "browser_download_url": "https://example/v32.zip"}
                ]
              }
            ]
        """.trimIndent()
        val ref = BuiltInAddonUpdater.pickPackage(json)
        assertNotNull(ref)
        assertEquals("turtle-v0.1.0-alpha.45", ref!!.tag)
        assertEquals(201L, ref.assetId)
        assertEquals(16000L, ref.size)
        assertNull(BuiltInAddonUpdater.pickPackage("[]"))
    }

    @Test
    fun hasUpdateOnlyTrueWhenRemoteTagDiffersFromHotOrBundledVersion() {
        assertFalse(BuiltInAddonUpdater.hasUpdate(null, null, "v0.1.0-alpha.50-capy"))
        assertFalse(BuiltInAddonUpdater.hasUpdate("", "addon-v33", "v0.1.0-alpha.50"))
        assertTrue(BuiltInAddonUpdater.hasUpdate("turtle-v0.1.0-alpha.50", "turtle-v0.1.0-alpha.49"))
        assertFalse(BuiltInAddonUpdater.hasUpdate("turtle-v0.1.0-alpha.50", "turtle-v0.1.0-alpha.50"))
        assertTrue(BuiltInAddonUpdater.hasUpdate("addon-v34", "addon-v33"))
        assertTrue(BuiltInAddonUpdater.hasUpdate("turtle-v0.1.0-alpha.50", null, "v0.1.0-alpha.49"))
        assertFalse(BuiltInAddonUpdater.hasUpdate("turtle-v0.1.0-alpha.50", null, "v0.1.0-alpha.50"))
        assertFalse(BuiltInAddonUpdater.hasUpdate("turtle-v0.1.0-alpha.50", null, "v0.1.0-alpha.50-capy"))
    }

    @Test
    fun installZipSwapsOnlyAllowedFoldersKeepsSettingsAndHonoursHotStamp() {
        val addOns = temp.newFolder("Interface", "AddOns")
        val core = File(addOns, "ForeverGo").apply { mkdirs() }
        File(core, "Core.lua").writeText("-- old stale core")
        File(core, "Obsolete.lua").writeText("-- removed in new version")
        File(core, "Settings.lua").writeText("ForeverGoAppSettings = { touch = true }")
        File(core, ".dev").writeText("dev")
        val touchDir = File(addOns, "ForeverGo_Touch").apply { mkdirs() }
        File(touchDir, "OldOnly.lua").writeText("-- stale")

        val zip = TestZips.write(
            temp.newFile("pkg.zip"),
            TestZips.text(
                "ForeverGo/ForeverGo.toc" to "## Interface: 11200\n",
                "ForeverGo/Core.lua" to "-- hot core",
                "ForeverGo_Touch/ForeverGo_Touch.toc" to "## Interface: 11200\n",
                "ForeverGo_Touch/Hud.lua" to "-- hot hud",
                "../outside.txt" to "escape",
                "OtherMod/OtherMod.toc" to "## Interface: 11200\n",
            ),
        )

        val installed = BuiltInAddonUpdater.installZip(zip, addOns, "addon-v33", apkVersionCode = 400)

        assertEquals(listOf("ForeverGo", "ForeverGo_Touch"), installed)
        assertEquals("-- hot core", File(core, "Core.lua").readText())
        assertFalse("stale file removed with full folder swap", File(core, "Obsolete.lua").exists())
        assertFalse(File(touchDir, "OldOnly.lua").exists())
        assertEquals("-- hot hud", File(touchDir, "Hud.lua").readText())
        assertEquals("settings preserved", "ForeverGoAppSettings = { touch = true }", File(core, "Settings.lua").readText())
        assertFalse(".dev cleared", File(core, ".dev").exists())
        assertFalse("non-whitelisted folder ignored", File(addOns, "OtherMod").exists())
        assertFalse("zip-slip target never written", File(addOns.parentFile!!.parentFile, "outside.txt").exists())

        assertTrue(BuiltInAddonUpdater.isHotActive(core, apkVersionCode = 400))
        assertEquals("addon-v33", BuiltInAddonUpdater.activeHotTag(addOns, apkVersionCode = 400))
        // APK upgraded: stamp cleared and the new APK's own addons take over.
        assertFalse(BuiltInAddonUpdater.isHotActive(core, apkVersionCode = 401))
        assertFalse(File(core, BuiltInAddonUpdater.HOT_MARKER).exists())
        assertNull(BuiltInAddonUpdater.activeHotTag(addOns, apkVersionCode = 401))
    }

    @Test
    fun unsafeEntryRollsBackTheFolderItWasReplacing() {
        val addOns = temp.newFolder("Interface", "AddOns")
        val core = File(addOns, "ForeverGo").apply { mkdirs() }
        File(core, "Core.lua").writeText("-- keep me")
        val zip = TestZips.write(
            temp.newFile("evil.zip"),
            TestZips.text("ForeverGo/ForeverGo.toc" to "toc", "ForeverGo/../../evil.txt" to "bad"),
        )
        try {
            BuiltInAddonUpdater.installZip(zip, addOns, "bad", apkVersionCode = 1)
            fail("expected unsafe entry to abort")
        } catch (expected: java.io.IOException) {
            assertEquals("-- keep me", File(core, "Core.lua").readText())
            assertFalse(File(core, BuiltInAddonUpdater.HOT_MARKER).exists())
        }
    }

    @Test
    fun hotUpdateDownloadsFromReleaseApiAndInstallsIntoAddOns() = runBlocking {
        val server = MockWebServer()
        val zipBytes = fullZipBytes("alpha45")
        server.start()
        try {
            val pkgUrl = server.url("/pkg.zip").toString()
            val json = """
                [{"tag_name":"turtle-v0.1.0-alpha.45","draft":false,"assets":[
                  {"id":77,"name":"ForeverGo-addon-turtle-v0.1.0-alpha.45.zip","size":${zipBytes.size},"browser_download_url":"$pkgUrl"}]}]
            """.trimIndent()
            server.enqueue(MockResponse.Builder().body(Buffer().writeUtf8(json)).build())
            // fetchFileParallel probes Range bytes=0-0 first, then falls back to a plain full download on a 200 response.
            server.enqueue(MockResponse.Builder().body(Buffer().write(zipBytes)).build())
            server.enqueue(MockResponse.Builder().body(Buffer().write(zipBytes)).build())

            val addOns = temp.newFolder("HotAddOns")
            val cache = temp.newFolder("cache")
            File(File(addOns, "ForeverGo").apply { mkdirs() }, "Settings.lua").writeText("localKeep = 1")

            val updater = BuiltInAddonUpdater(repo = "1736608552/ForeverGo", apiBaseUrl = server.url("/").toString().trimEnd('/'))
            val progress = mutableListOf<Pair<Long, Long?>>()
            var unpacked = 0
            val folders = updater.hotUpdate(addOns, cache, apkVersionCode = 400, onDownload = { b, t -> progress.add(b to t) }, onUnpack = { unpacked++ })

            assertEquals(BuiltInAddonUpdater.ALLOWED_FOLDERS.sorted(), folders.sorted())
            assertFalse("extra folder outside whitelist skipped", File(addOns, "UnrelatedAddon").exists())
            assertEquals(1, unpacked)
            assertTrue("download progress reported", progress.isNotEmpty() && progress.last().first > 0L)
            assertEquals("alpha45 tag in stamp", "turtle-v0.1.0-alpha.45", BuiltInAddonUpdater.activeHotTag(addOns, 400))
            assertEquals("localKeep = 1", File(addOns, "ForeverGo/Settings.lua").readText())
            assertEquals("-- alpha45 ForeverGo_Touch", File(addOns, "ForeverGo_Touch/Init.lua").readText())

            // Cache holds no leftover .part files and temp zips were cleaned after unpack.
            assertEquals(emptyList<File>(), cache.listFiles()?.toList().orEmpty())
            addOns.listFiles()!!.forEach { assertFalse("no stage/backup dirs left: ${it.name}", it.name.contains("hot_stage") || it.name.endsWith(".hotbak")) }
        } finally {
            server.close()
        }
    }
}
