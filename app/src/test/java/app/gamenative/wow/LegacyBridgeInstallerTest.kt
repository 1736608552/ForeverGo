package app.gamenative.wow

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class LegacyBridgeInstallerTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private fun filled(size: Int, byte: Byte): ByteArray = ByteArray(size) { byte }

    @Test
    fun freshInstallRenamesOriginalDxvkAndDeploysProxyAndCapi() {
        val dir = tmp.newFolder("game")
        val original = filled(600_000, 0x11)
        java.io.File(dir, "d3d9.dll").writeBytes(original)
        val proxy = filled(30_000, 0x22)
        val capi = filled(100_000, 0x33)

        val result = LegacyBridgeInstaller.deployBridge(dir, proxy, capi)

        assertEquals("installed", result)
        assertArrayEquals(proxy, java.io.File(dir, "d3d9.dll").readBytes())
        assertArrayEquals(original, java.io.File(dir, "d3d9_real.dll").readBytes())
        assertArrayEquals(capi, java.io.File(dir, "ClassicAPI.dll").readBytes())
    }

    @Test
    fun repeatedSyncAndOlderProxyNeverRenameProxyOverReal() {
        val dir = tmp.newFolder("game")
        val original = filled(600_000, 0x11)
        java.io.File(dir, "d3d9.dll").writeBytes(original)
        val proxy = filled(30_000, 0x22)
        val capi = filled(100_000, 0x33)

        assertEquals("installed", LegacyBridgeInstaller.deployBridge(dir, proxy, capi))
        assertEquals("already", LegacyBridgeInstaller.deployBridge(dir, proxy, capi))
        assertArrayEquals(original, java.io.File(dir, "d3d9_real.dll").readBytes())

        // Simulate a previous manual bridge version already installed: d3d9.dll is an older proxy, d3d9_real.dll is DXVK.
        java.io.File(dir, "d3d9.dll").writeBytes(filled(29_000, 0x44))
        assertEquals("already", LegacyBridgeInstaller.deployBridge(dir, proxy, capi))
        assertArrayEquals(proxy, java.io.File(dir, "d3d9.dll").readBytes())
        assertArrayEquals(original, java.io.File(dir, "d3d9_real.dll").readBytes())
    }

    @Test
    fun missingOriginalDllSkipsWithoutBrokenProxyOrUsesFallback() {
        val dir = tmp.newFolder("game-empty")
        val proxy = filled(30_000, 0x22)
        val capi = filled(100_000, 0x33)

        assertEquals("skipped-no-dxvk", LegacyBridgeInstaller.deployBridge(dir, proxy, capi) { null })
        assertFalse(java.io.File(dir, "d3d9.dll").exists())

        val fallback = tmp.newFile("fallback-d3d9.dll")
        fallback.writeBytes(filled(600_000, 0x55))
        assertEquals("installed", LegacyBridgeInstaller.deployBridge(dir, proxy, capi) { fallback })
        assertTrue(java.io.File(dir, "d3d9_real.dll").isFile)
        assertArrayEquals(proxy, java.io.File(dir, "d3d9.dll").readBytes())
    }
}
