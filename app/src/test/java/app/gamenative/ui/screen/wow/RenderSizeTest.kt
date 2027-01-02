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
        assertEquals("1280x720", renderSize(RenderSize.P720, "1280x720", 2400, 1080))
        assertEquals("1920x1080", renderSize(RenderSize.P1080, "1280x720", 2400, 1080))
        assertEquals("1600x900", renderSize(RenderSize.P900, "1280x720", 3200, 1440))
        assertEquals("1280x720", scaledRenderSize("1600x900", 0.8f))
    }

    @Test
    fun fixedSizesKeepTheirPixelCountAndFitTheScreen() {
        assertEquals("1920x1080", renderSize(RenderSize.P1080, "1280x720", 1920, 1080))
        assertEquals("1600x900", renderSize(RenderSize.P900, "1280x720", 1080, 1920))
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
