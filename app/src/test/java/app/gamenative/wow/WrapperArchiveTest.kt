package app.gamenative.wow

import com.winlator.core.TarCompressorUtils
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File

@RunWith(RobolectricTestRunner::class)
class WrapperArchiveTest {
    @get:Rule val temp = TemporaryFolder()

    @Test fun archiveSelectionUsesTheResolvedName() {
        assertEquals(WrapperArchive.STANDARD, WrapperArchive.forSelection("Wrapper"))
        assertEquals(WrapperArchive.GAMENATIVE, WrapperArchive.forSelection("wrapper-gamenative"))
        assertNull(WrapperArchive.forSelection("wrapper-custom"))
        assertNotEquals(WrapperArchive.STANDARD.installId, WrapperArchive.GAMENATIVE.installId)
    }

    @Test fun missingOrTruncatedLibraryCannotCountAsInstalled() {
        val image = temp.root
        val icd = File(image, "usr/share/vulkan/icd.d/wrapper_icd.aarch64.json")
        icd.parentFile!!.mkdirs()
        icd.writeText("libvulkan_wrapper.so")
        val library = File(image, "usr/lib/libvulkan_wrapper.so")
        library.parentFile!!.mkdirs()
        for (archive in WrapperArchive.entries) {
            library.delete()
            assertFalse(archive.installed(image))
            library.writeBytes(byteArrayOf(0x7f, 69, 76, 70))
            assertFalse(archive.installed(image))
        }
    }

    @Test fun everyArchiveIsFetchedAndHasAChecksum() {
        val checksums = File("../tools/components.sha256").readLines().map { it.substringAfter("  ") }
        val fetched = File("../tools/fetch_components.sh").readLines().map { it.trim() }
        for (archive in WrapperArchive.entries) {
            assertTrue(archive.asset, archive.asset in checksums && archive.asset in fetched)
        }
    }

    @Test fun oldStandardWrapperIsUnpackedAgainOnceAndOnlyTheArchive() {
        val image = unpack(WrapperArchive.STANDARD)
        // The replaced archive had the same main library, so only the two hook libraries tell them apart.
        val hooks = listOf("libadrenotools.so", "libhook_impl.so").map { File(image, "usr/lib/$it") }
        for (hook in hooks) {
            val fixed = hook.readBytes()
            hook.writeText("old")
            assertFalse(hook.name, WrapperArchive.STANDARD.installed(image))
            hook.delete()
            assertFalse(hook.name, WrapperArchive.STANDARD.installed(image))
            hook.writeBytes(fixed)
            assertTrue(hook.name, WrapperArchive.STANDARD.installed(image))
        }
        hooks.forEach { it.writeText("old") }
        assertNotEquals(OLD_STANDARD_ID, WrapperArchive.STANDARD.installId)
        assertTrue(WrapperArchive.STANDARD.updatesInstalled(image, OLD_STANDARD_ID))

        unpack(WrapperArchive.STANDARD)
        assertTrue(WrapperArchive.STANDARD.installed(image))
        assertFalse(WrapperArchive.STANDARD.updatesInstalled(image, WrapperArchive.STANDARD.installId))
    }

    @Test fun onlyAnIntactOldStandardWrapperCountsAsAnUpdate() {
        val image = unpack(WrapperArchive.STANDARD)
        for (lastInstalled in listOf("", "wrapper-custom", WrapperArchive.GAMENATIVE.installId)) {
            assertFalse(lastInstalled, WrapperArchive.STANDARD.updatesInstalled(image, lastInstalled))
        }
        assertFalse(WrapperArchive.GAMENATIVE.updatesInstalled(image, OLD_STANDARD_ID))
        File(image, "usr/lib/libvulkan_wrapper.so").writeText("damaged")
        assertFalse(WrapperArchive.STANDARD.updatesInstalled(image, OLD_STANDARD_ID))
    }

    @Test fun secondWrapperIsNotInstalledAgain() {
        assertEquals("wrapper-gamenative-20261212.tzst:ebd7a1e4d67c1735bc92322a8cfd378edce749e713a830ce01c924b5dc464618",
            WrapperArchive.GAMENATIVE.installId)
        val image = unpack(WrapperArchive.GAMENATIVE)
        assertTrue(WrapperArchive.GAMENATIVE.installed(image))
        assertFalse(WrapperArchive.STANDARD.installed(image))
    }

    private fun unpack(archive: WrapperArchive): File {
        val asset = File("src/main/assets/bundled_components", archive.asset)
        // Unit-only CI checkouts do not include the binary components.
        assumeTrue(asset.isFile)
        assertTrue(TarCompressorUtils.extract(TarCompressorUtils.Type.ZSTD, asset, temp.root))
        return temp.root
    }

    private companion object {
        const val OLD_STANDARD_ID = "wrapper.tzst:b598a54166790a6fc071f08495f141f92dc192f1eb339e029bfc7a303c7486ce"
    }
}
