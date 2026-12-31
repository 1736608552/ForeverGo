package app.gamenative.wow.product

import java.io.File

/**
 * The Blizzard products this app can run. Each product installs into its own flavor folder inside the
 * game root, while `Data/` is shared between them (both use the same CDN archives).
 */
enum class WowProduct(
    val code: String,
    val flavorDir: String,
    val armExe: String,
    val x64Exe: String,
    val portal: String,
    val displayName: String,
) {
    FOREVER("wowf", "_forever_", "Wow-arm64.exe", "Wow.exe", "US", "WoW Forever"),
    BETA("wow_classic_beta", "_classic_beta_", "WowB-ARM64.exe", "WowB.exe", "test", "WoW Forever Beta"),

    // Other official versions: only old installs and addon flavor/TOC matching still meet these.
    CLASSIC_ERA("wow_classic_era", "_classic_era_", "WowClassic-arm64.exe", "WowClassic.exe", "US", "Classic Era"),
    TURTLE("wow_turtle", "", "Wow.exe", "Wow.exe", "", "Turtle WoW 1.18.1"),
    ANNIVERSARY("wow_anniversary", "_anniversary_", "WowClassic-arm64.exe", "WowClassic.exe", "US", "Burning Crusade Anniversary"),
    MISTS("wow_classic", "_classic_", "WowClassic-arm64.exe", "WowClassic.exe", "US", "Mists of Pandaria Classic"),
    RETAIL("wow", "_retail_", "Wow-ARM64.exe", "Wow.exe", "US", "Retail"),
    ;

    companion object {
        fun fromCode(code: String?): WowProduct? = entries.firstOrNull { it.code == code }
    }

    /** Whether ForeverGo installs its bundled touch/controller addons for this product. */
    val supportsTouch: Boolean get() = this == FOREVER || this == CLASSIC_ERA || this == TURTLE

    /** Whether this product is a legacy 1.12.1-era MPQ / DirectX 9 install (e.g. Turtle WoW 1.18.1). */
    val isLegacyVanilla: Boolean get() = this == TURTLE

    /** Whether this product may legitimately run via the x86/x86_64 client executable (e.g. 1.14.2 or 1.18.1). */
    val allowsX64Fallback: Boolean get() = this == CLASSIC_ERA || this == TURTLE

    /** Directory holding the game executable, `WTF/`, and `Interface/AddOns/`. */
    fun resolveDir(root: File): File = if (flavorDir.isEmpty()) root else File(root, flavorDir)

    /**
     * Picks the executable file name inside [resolveDir] for [root]: native ARM64 always wins when
     * present; [CLASSIC_ERA] falls back to [x64Exe] (`WowClassic.exe`); [TURTLE] matches root `Wow.exe`
     * case-insensitively.
     */
    fun resolveExeName(root: File): String {
        val dir = resolveDir(root)
        if (this == TURTLE) {
            return findLegacyWowExe(root)?.name ?: x64Exe
        }
        if (File(dir, armExe).exists()) return armExe
        if (allowsX64Fallback && File(dir, x64Exe).exists()) return x64Exe
        return if (allowsX64Fallback) x64Exe else armExe
    }

    /** True when launching [root] selects the x86/x86_64 executable rather than the native ARM64 build. */
    fun usesX64Exe(root: File): Boolean = this == TURTLE || resolveExeName(root) == x64Exe
}

/** Finds a root-level 1.12.1/1.18.1 `Wow.exe` (case-insensitive) when paired with MPQ files under `Data/`. */
fun findLegacyWowExe(root: File): File? {
    val dataDir = File(root, "Data")
    val hasMpq = dataDir.listFiles()?.any { it.isFile && it.name.endsWith(".mpq", ignoreCase = true) } == true
    if (!hasMpq) return null
    return root.listFiles()?.firstOrNull { it.isFile && it.name.equals("Wow.exe", ignoreCase = true) }
}

/** The preferred WoW Forever product installed in [root] (see [BuildInfo.products]), or null if none. */
fun detectProduct(root: File): WowProduct? = BuildInfo.read(root)?.products()?.firstOrNull()

/**
 * The preferred runnable product in [root], including Classic Era / Capybara 1.14.2 and
 * Turtle WoW 1.18.1 (`Wow.exe` + MPQ files in `Data/`). Forever products always win when present.
 */
fun detectSupportedProduct(root: File): WowProduct? {
    BuildInfo.read(root)?.let { info ->
        info.products(GameVersion.FOREVER).firstOrNull()?.let { return it }
        info.products(GameVersion.CLASSIC_ERA).firstOrNull()?.let { return it }
    }
    val hasClassicExe = File(root, "${WowProduct.CLASSIC_ERA.flavorDir}/${WowProduct.CLASSIC_ERA.x64Exe}").isFile
    val hasData = File(root, "Data").listFiles()?.isNotEmpty() == true
    if (hasClassicExe && hasData) return WowProduct.CLASSIC_ERA
    if (findLegacyWowExe(root) != null) return WowProduct.TURTLE
    return null
}
