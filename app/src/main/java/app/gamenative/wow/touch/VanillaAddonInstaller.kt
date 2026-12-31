package app.gamenative.wow.touch

import android.content.Context
import com.winlator.core.FileUtils
import java.io.File
import timber.log.Timber

/**
 * Installs the Lua 5.0 (`## Interface: 11200`) companion addon `ForeverGo_Vanilla` for
 * 1.18.1 / 1.12.1 clients, and removes any incompatible modern (`16001` / `11402`) ForeverGo
 * addons so the game loads cleanly with zero Lua 5.0 syntax errors.
 */
object VanillaAddonInstaller {
    const val ADDON_FOLDER = "ForeverGo_Vanilla"
    private val FILES = listOf("ForeverGo_Vanilla.toc", "ForeverGo_Vanilla.lua")

    fun sync(context: Context, gameRoot: File) {
        val addOns = File(gameRoot, "Interface/AddOns")
        try {
            addOns.mkdirs()
            // Remove modern Lua 5.1+ ForeverGo addons that would fail to parse in 1.12.1 Lua 5.0.
            FileUtils.delete(File(addOns, TouchSpec.OLD_ADDON_FOLDER))
            TouchSpec.ADDON_FOLDERS.forEach { FileUtils.delete(File(addOns, it)) }

            val targetDir = File(addOns, ADDON_FOLDER).apply { mkdirs() }
            for (name in FILES) {
                context.assets.open("wow/addons/$ADDON_FOLDER/$name").use { input ->
                    File(targetDir, name).outputStream().use { output -> input.copyTo(output) }
                }
            }
            Timber.i("Synced $ADDON_FOLDER into ${targetDir.path}")
        } catch (e: Exception) {
            Timber.w(e, "Failed to sync $ADDON_FOLDER")
        }
    }
}
