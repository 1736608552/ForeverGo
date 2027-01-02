package app.gamenative.ui.screen.wow

import app.gamenative.wow.product.RenderSize
import app.gamenative.wow.product.scaledRenderSize
import org.junit.Assert.assertEquals
import org.junit.Test

class RenderSizeTest {

    @Test
    fun automaticFollowsPhoneResolutionAndAspect() {
        assertEquals("1920x1080", renderSize(RenderSize.AUTO, "1280x720", 1920, 1080))
        assertEquals("2400x1080", renderSize(RenderSize.AUTO, "1280x720", 2400, 1080))
        // 2K/1.5K phones cap the short edge at 1080 while keeping the phone's 20:9 aspect ratio.
        assertEquals("2400x1080", renderSize(RenderSize.AUTO, "1280x720", 3200, 1440))
        assertEquals("1600x720", renderSize(RenderSize.P720, "1280x720", 2400, 1080))
        assertEquals("2400x1080", renderSize(RenderSize.P1080, "1280x720", 2400, 1080))
        // 20:9 phone at 900p tier: height stays 900, width follows the phone's real 3200:1440 aspect (2000), never fixed 1600.
        assertEquals("2000x900", renderSize(RenderSize.P900, "1280x720", 3200, 1440))
        assertEquals("1280x720", scaledRenderSize("1600x900", 0.8f))
        assertEquals("1600x720", scaledRenderSize("2000x900", 0.8f))
    }

    @Test
    fun tierHeightsFollowPhoneAspectInsteadOfFixed16By9() {
        assertEquals("1920x1080", renderSize(RenderSize.P1080, "1280x720", 1920, 1080))
        assertEquals("1600x900", renderSize(RenderSize.P900, "1280x720", 1600, 900))
        // Portrait metrics are normalised to landscape before computing aspect.
        assertEquals("2000x900", renderSize(RenderSize.P900, "1280x720", 1440, 3200))
        // Foldable near-square inner screen keeps its aspect at 720p height (rounded to even width).
        val fold = renderSize(RenderSize.P720, "1280x720", 2208, 1840).split('x').map { it.toInt() }
        assertEquals(720, fold[1])
        assertEquals(0, fold[0] % 2)
        assertEquals(2208f / 1840f, fold[0].toFloat() / fold[1], 0.01f)
    }

    @Test
    fun nativeUsesTheScreenInLandscape() {
        assertEquals("1920x1080", renderSize(RenderSize.NATIVE, "1280x720", 1080, 1920))
        assertEquals("2400x1080", renderSize(RenderSize.NATIVE, "1280x720", 2400, 1080))
    }

    @Test
    fun unpickedSizeIsAutoAndAPickIsKept() {
        assertEquals(RenderSize.AUTO, RenderSize.fromKey(null))
        assertEquals(RenderSize.AUTO, RenderSize.fromKey("auto"))
        assertEquals(RenderSize.P1080, RenderSize.fromKey("1080"))
    }

    @Test
    fun renderScaleScalesRenderBufferForVanilla() {
        assertEquals("1600x900", scaledRenderSize("1600x900", 1f))
        assertEquals("1360x764", scaledRenderSize("1600x900", 0.85f))
        assertEquals("1200x674", scaledRenderSize("1600x900", 0.75f))
        assertEquals("1600x900", scaledRenderSize("1600x900", 0f))
    }
}
