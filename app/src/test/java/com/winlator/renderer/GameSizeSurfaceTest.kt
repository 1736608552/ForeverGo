package com.winlator.renderer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class GameSizeSurfaceTest {
    private val views = listOf(2340 to 1080, 3120 to 1440, 1080 to 2340, 2176 to 1812, 2560 to 1600, 1920 to 1080, 2202 to 1080)
    private val games = listOf(1280 to 720, 1560 to 720, 960 to 540, 1412 to 652, 1024 to 768, 1919 to 1079)

    private fun size(view: Pair<Int, Int>, game: Pair<Int, Int>) = ViewTransformation.gameSizeSurface(view.first, view.second, game.first, game.second)

    @Test
    fun theGameIsDrawnAtItsOwnSizeOnWholePixels() = forAll { _, game, surface ->
        val inside = ViewTransformation().apply { update(surface[0], surface[1], game.first, game.second) }
        assertEquals(1f, inside.aspect, 0f)
        assertEquals(0, (surface[0] - game.first) % 2)
        assertEquals(0, (surface[1] - game.second) % 2)
    }

    /** Touch goes by the view, so the picture has to be where it is with a full size surface, to within a pixel of the game. */
    @Test
    fun theGameStaysWhereItIsOnTheScreen() = forAll { view, game, surface ->
        val full = ViewTransformation().apply { update(view.first, view.second, game.first, game.second) }
        val left = (surface[0] - game.first) / 2f * view.first / surface[0]
        val top = (surface[1] - game.second) / 2f * view.second / surface[1]
        assertTrue("$view $game", Math.abs(left - full.viewOffsetX) <= full.aspect + 1)
        assertTrue("$view $game", Math.abs(top - full.viewOffsetY) <= full.aspect + 1)
    }

    @Test
    fun aGameAsLargeAsTheViewKeepsTheLayoutsSize() {
        assertNull(size(1280 to 720, 1280 to 720))
        assertNull(size(1280 to 720, 1920 to 1080))
        assertNull(size(2340 to 700, 1280 to 720))
        assertNull(size(0 to 0, 1280 to 720))
    }

    private fun forAll(check: (Pair<Int, Int>, Pair<Int, Int>, IntArray) -> Unit) =
        views.forEach { view -> games.forEach { game -> size(view, game)?.let { check(view, game, it) } } }
}
