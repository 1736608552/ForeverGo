package app.gamenative.ui.screen.wow

import org.junit.Test
import org.junit.Assert.assertTrue
import org.junit.Assert.assertFalse

import app.gamenative.wow.product.WowProduct

class GamePathStatusTest {

    @Test
    fun isWrongGame_unreadableBuildInfo_isNotWrongGame() {
        val status = GamePath.Status(buildInfoExists = true, product = null, productCode = "", hasStorageAccess = false)
        assertFalse(status.isWrongGame)
    }

    @Test
    fun isWrongGame_otherProduct_isWrongGame() {
        val status = GamePath.Status(buildInfoExists = true, product = null, productCode = "wow")
        assertTrue(status.isWrongGame)
    }

    @Test
    fun isWrongGame_detectedProduct_isNotWrongGame() {
        val status = GamePath.Status(product = WowProduct.FOREVER, productCode = "wowf")
        assertFalse(status.isWrongGame)
    }

    @Test
    fun hasRequiredFiles_turtleWithoutBuildInfo_isReady() {
        val status = GamePath.Status(exeExists = true, dataExists = true, buildInfoExists = false, product = WowProduct.TURTLE)
        assertTrue(status.hasRequiredFiles)
        assertTrue(status.isReady)
    }

    @Test
    fun hasRequiredFiles_turtleWithoutExe_isNotReady() {
        val status = GamePath.Status(exeExists = false, dataExists = true, buildInfoExists = false, product = WowProduct.TURTLE)
        assertFalse(status.hasRequiredFiles)
        assertFalse(status.isReady)
    }

    @Test
    fun hasRequiredFiles_foreverWithoutBuildInfo_isMissing() {
        val status = GamePath.Status(exeExists = true, dataExists = true, buildInfoExists = false, product = WowProduct.FOREVER)
        assertFalse(status.hasRequiredFiles)
        assertFalse(status.isReady)
    }
}
