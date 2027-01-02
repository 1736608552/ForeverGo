package app.gamenative.ui.screen.wow

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import android.os.Environment
import android.view.WindowManager
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import app.gamenative.BuildConfig
import app.gamenative.R
import app.gamenative.ui.screen.wow.WowClientDownloader.BUILD_INFO
import app.gamenative.utils.StorageUtils
import app.gamenative.utils.writeTextSafely
import app.gamenative.wow.product.WowProduct
import app.gamenative.utils.LsfgVkManager
import app.gamenative.wow.FrameGenEngine
import app.gamenative.wow.FrameGenReport
import app.gamenative.wow.FrameGeneration
import app.gamenative.wow.GameGraphicsPresets
import app.gamenative.wow.GraphicsDrivers
import app.gamenative.wow.GameScreen
import app.gamenative.wow.WrapperSettings
import app.gamenative.wow.ProtonMouseFix
import app.gamenative.wow.STANDARD_WRAPPER
import app.gamenative.wow.isGameNativeWrapper
import app.gamenative.wow.GraphicsWrapper
import app.gamenative.wow.GraphicsOption
import app.gamenative.wow.GraphicsPlan
import app.gamenative.wow.DriverKind
import app.gamenative.wow.PanVk
import app.gamenative.wow.TurnipCatalog
import app.gamenative.wow.afterPanVkProbe
import app.gamenative.wow.canUseTurnip
import app.gamenative.wow.driverKind
import app.gamenative.wow.needsNoLrz
import app.gamenative.wow.resolveDxvk
import app.gamenative.wow.resolveGraphics
import app.gamenative.wow.resolveWrapper
import app.gamenative.wow.probePanVk
import app.gamenative.wow.product.GameRegion
import app.gamenative.wow.product.GameRegions
import app.gamenative.wow.product.RenderSize
import app.gamenative.wow.product.RenderSizes
import app.gamenative.wow.product.TouchModes
import app.gamenative.wow.touch.TouchAddonInstaller
import app.gamenative.wow.touch.TouchGesturePreset
import app.gamenative.wow.product.GameVersion
import app.gamenative.wow.product.detectProduct
import app.gamenative.wow.product.detectSupportedProduct
import app.gamenative.wow.ui.GameMicrophone
import com.winlator.container.Container
import com.winlator.container.ContainerManager
import com.winlator.contents.ContentProfile
import com.winlator.contents.ContentsManager
import com.winlator.core.FileUtils
import com.winlator.core.GPUInformation
import com.winlator.core.KeyValueSet
import com.winlator.core.TarCompressorUtils
import com.winlator.xenvironment.ImageFs
import com.winlator.xenvironment.ImageFsInstaller
import kotlin.math.roundToInt
import kotlin.math.sqrt
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject
import timber.log.Timber
import java.io.File

object WoWLauncherState {
    private const val PREFS = "wow_settings"
    private const val KEY_START_ON_OPEN = "start_on_open"

    var shouldAutoLaunch = true

    fun startsOnOpen(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_START_ON_OPEN, false)

    /** Counts from the next time the app opens: a start still waiting for the update checks is dropped, whichever way this changes. */
    fun setStartsOnOpen(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY_START_ON_OPEN, enabled).apply()
        shouldAutoLaunch = false
    }
}

internal const val CONTAINER_ID = "wow_forever"

object GamePath {
    private const val PREFS = "wow_forever"
    private const val KEY_GAME_PATH = "game_path"

    private val defaultPath get() = File(Environment.getExternalStorageDirectory(), GameVersion.FOREVER.defaultFolder)

    data class Status(
        val exeExists: Boolean = false,
        val dataExists: Boolean = false,
        val buildInfoExists: Boolean = false,
        val product: WowProduct? = null,
        val productCode: String = "",
        val hasStorageAccess: Boolean = true,
    ) {
        val isWrongGame get() = productCode.isNotEmpty() && product == null
        /** Legacy clients (`TURTLE` 1.18.1 / `CLASSIC_ERA` 1.14.2) have no `.build.info`; `Data/` + `WoW.exe` means installed. */
        val hasRequiredFiles get() = dataExists && (buildInfoExists || ((product == WowProduct.CLASSIC_ERA || product == WowProduct.TURTLE) && exeExists))
        val isReady get() = exeExists && hasRequiredFiles && hasStorageAccess && !isWrongGame
    }

    fun status(context: Context, path: String): Status {
        val root = File(path)
        val product = detectSupportedProduct(root)
        val exeName = product?.resolveExeName(root)
        return Status(
            exeExists = product != null && exeName != null && File(product.resolveDir(root), exeName).exists(),
            dataExists = File(root, "Data").listFiles()?.isNotEmpty() == true,
            buildInfoExists = File(root, BUILD_INFO).isFile,
            product = product,
            productCode = WowClientDownloader.readBuildInfo(File(root, BUILD_INFO))?.get("Product").orEmpty(),
            hasStorageAccess = StorageUtils.hasStoragePermission(context, path),
        )
    }

    fun load(context: Context): String {
        val saved = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_GAME_PATH, null)?.let(::File)
        val usable = listOfNotNull(saved, defaultPath).firstOrNull { detectSupportedProduct(it) != null }
        return (usable ?: saved ?: defaultPath).absolutePath
    }

    fun save(context: Context, path: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY_GAME_PATH, path).apply()
    }

    fun isReady(context: Context, path: String = load(context)): Boolean =
        path.isNotEmpty() && status(context, path).isReady

    fun findGameRoot(picked: File): File? =
        sequenceOf(
            picked,
            picked.parentFile,
            File(picked, app.gamenative.wow.product.TurtleConfig.DEFAULT_FOLDER),
            File(picked, "Turtle WoW"),
            File(picked, "WoW Forever"),
            File(picked, "World of Warcraft"),
        )
            .filterNotNull()
            .firstOrNull { File(it, BUILD_INFO).isFile || detectSupportedProduct(it) != null }
}

internal class StorageAccessDeniedException(cause: Throwable) : Exception(cause)

internal fun Throwable.isPermissionDenied() =
    message?.let { "EPERM" in it || "Operation not permitted" in it } == true

internal const val DEFAULT_DRIVER = "Turnip-WoW-26.3.2-kgsl"
internal const val ADRENO_8XX_DRIVER = "Turnip-V32-kgsl-RP6sched"

private const val PROTON_VERSION = "proton-11.0-3-arm64ec"
private const val PROTON_X64_VERSION = "proton-11.0-3-x86_64"
private const val FEXCORE_CAPY = "2612-n110"
private const val FEXCORE_CAPY_VER = "2612-n110-2650"
private const val FEXCORE_TURTLE = "2612"

/** The DXVK for Turnip and PanVK, see [resolveDxvk][app.gamenative.wow.resolveDxvk]. */
internal const val DXVK_STANDARD = "2.4.1-wow-aarch64-test"

/** x86_64/i386 DXVK for x86_64 clients such as Capybara Paradise 1.14.2 (`WowClassic.exe`). */
internal const val DXVK_X64 = "2.4.1-x64"

/** The same version with tools/dxvk/vk-pipeline-cache.patch, for every driver that isn't Mesa's. */
internal const val DXVK_CACHED = "2.4.1-wow-aarch64-vkcache1"

/** A newer DXVK with the same patch and tools/dxvk/powervr-bgra8-memcap.patch, for PowerVR only. */
internal const val DXVK_PATCHED = "2.6.2-wow-aarch64-powervr2"

internal data class GpuProfile(
    val driver: String,
    val tuDebug: String,
    val screenSize: String,
    val label: String,
    val edition: String,
    /** MB of video memory the game is told it has; 0 leaves it to the driver. */
    val maxDeviceMemory: Int = 0,
    val isMali: Boolean = false,
    val isPowerVr: Boolean = false,
    val supported: Boolean = true,
) {
    /** Every supported non-Mali profile is a Snapdragon one; unknown GPUs come back unsupported. */
    val isAdreno get() = !isMali && supported

    companion object {
        val ADRENO_740 = GpuProfile(DEFAULT_DRIVER, "noconform", "1920x1080", "Adreno 740", "Snapdragon 8 Series / Adreno 740")

        /**
         * Adreno 750 (Snapdragon 8 Gen 3, e.g. Galaxy S24 Ultra): the 740's driver and flags, since the bundled Turnip knows
         * the FD750 chip id, but 900p by default because these fanless phones throttle at 1080p.
         */
        val ADRENO_750 = GpuProfile(DEFAULT_DRIVER, "noconform", "1600x900", "Adreno 750", "Snapdragon 8 Gen 3 / Adreno 750")
        val ADRENO_8XX = GpuProfile(ADRENO_8XX_DRIVER, "noconform,sysmem", "1280x720", "Adreno 8xx", "Snapdragon 8 Elite / Adreno 8xx")

        // The same settings as every 8xx. Named separately so Settings and reports say which chip it is.
        val ADRENO_830 = ADRENO_8XX.copy(label = "Adreno 830", edition = "Snapdragon 8 Elite / Adreno 830")
        val ADRENO_840 = ADRENO_8XX.copy(label = "Adreno 840", edition = "Snapdragon 8 Elite Gen 5 / Adreno 840")

        /**
         * Meta Quest 3 / 3S: the headset's own driver ("System"), because every Turnip build runs out of
         * device memory under Horizon OS (issue #2). 720p and a 1.5 GB video memory cap ease the shared memory.
         */
        val QUEST = GpuProfile("System", "", "1280x720", "Meta Quest 3", "Meta Quest 3 / XR2 Gen 2", maxDeviceMemory = 1536)

        /**
         * Adreno 722 (Retroid Pocket Duo's CQ7790S): the device's own driver ("System"), because the Turnip builds
         * we ship don't see this GPU at all, so WoW found no usable graphics card (#65).
         */
        val ADRENO_722 = GpuProfile("System", "", "1280x720", "Adreno 722", "Adreno 722")

        /**
         * Adreno 850 and newer (RedMagic 12 Pro): the device's own driver ("System"). Turnip V32 doesn't know these GPUs,
         * so WoW said the 3D accelerator isn't supported (#76, #78); the Adreno 840 still runs on V32.
         */
        val ADRENO_85X = GpuProfile("System", "", "1280x720", "Adreno 850", "Adreno 850 or newer")

        /**
         * Adreno 845 (Snapdragon 8 Elite Gen 6, e.g. Xiaomi 18 Pro): the device's own driver, because neither bundled V32 has
         * this chip's id. The flags are for a Turnip the player picks, the same as on the other 8xx.
         */
        val ADRENO_845 = GpuProfile("System", "noconform,sysmem", "1280x720", "Adreno 845", "Snapdragon 8 Elite Gen 6 / Adreno 845")

        /**
         * An Adreno without a profile of its own, such as the 710, 720 and 732, or one whose renderer gives no [model].
         * It runs on the 740's settings but isn't named or treated as a confirmed 740.
         */
        private fun otherAdreno(model: String?) =
            ADRENO_740.copy(label = model?.let { "Adreno $it" } ?: "Adreno", edition = model?.let { "Adreno $it" } ?: "Unrecognized Adreno")

        private const val VK_CACHE_PREFS = "gpu_profile_cache"
        private const val VK_CACHE_RENDERER = "vk_renderer"
        private const val VK_CACHE_FINGERPRINT = "vk_fingerprint"

        // What the native check answers when it fails. Kept, one bad start would hide the chip until the next Android update.
        private const val VK_FAILED = "Unknown"

        internal fun cachedVulkanRenderer(
            context: Context,
            fingerprint: String = Build.FINGERPRINT.orEmpty(),
            probe: () -> String? = { runCatching { GPUInformation.getRenderer(null, context) }.getOrNull() },
        ): String {
            val prefs = runCatching {
                context.applicationContext.getSharedPreferences(VK_CACHE_PREFS, Context.MODE_PRIVATE)
            }.getOrNull()
            if (prefs != null && prefs.getString(VK_CACHE_FINGERPRINT, null) == fingerprint) {
                val cached = prefs.getString(VK_CACHE_RENDERER, "").orEmpty()
                if (cached.isNotBlank()) return cached
            }
            val measured = probe().orEmpty().trim()
            if (measured.isNotBlank() && measured != VK_FAILED && prefs != null) {
                prefs.edit()
                    .putString(VK_CACHE_FINGERPRINT, fingerprint)
                    .putString(VK_CACHE_RENDERER, measured)
                    .apply()
            }
            return measured
        }

        private const val SIX_GB_THRESHOLD_BYTES = 6_979_321_856L   // 6.5 GiB (covers 6 GB phones after kernel/modem carveout)
        private const val EIGHT_GB_THRESHOLD_BYTES = 9_126_805_504L // 8.5 GiB (covers 8 GB phones after kernel/modem carveout)

        /**
         * The video memory limit in MB for a phone with this much RAM, so the game doesn't grow until Android closes it in
         * crowded areas. 0 is no limit: above 8 GB, or when the RAM isn't known. Only a default, see [graphicsDriverConfig].
         */
        internal fun ramMemoryCapMb(totalMemBytes: Long): Int = when {
            totalMemBytes <= 0L -> 0
            totalMemBytes <= SIX_GB_THRESHOLD_BYTES -> 1536
            totalMemBytes <= EIGHT_GB_THRESHOLD_BYTES -> 2048
            else -> 0
        }

        internal fun ramMemoryCapMb(context: Context): Int = ramMemoryCapMb(
            runCatching { ActivityManager.MemoryInfo().also(context.getSystemService(ActivityManager::class.java)::getMemoryInfo).totalMem }.getOrDefault(0L),
        )

        fun detect(context: Context): GpuProfile {
            val soc = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Build.SOC_MODEL else ""
            if (isMetaQuest3(Build.MANUFACTURER, Build.MODEL, soc)) return QUEST
            val gl = runCatching { GPUInformation.getRenderer(context) }.getOrNull().orEmpty()
            PanVk.profile(gl, Build.VERSION.SDK_INT)?.let { return it }
            val renderer = if (gl.contains("adreno", true)) gl else {
                cachedVulkanRenderer(context).ifBlank { gl }
            }
            return forRenderer(renderer, Build.VERSION.SDK_INT, soc, Build.HARDWARE)
        }

        fun forRenderer(renderer: String, api: Int, soc: String = "", hardware: String = ""): GpuProfile {
            PanVk.profile(renderer, api)?.let { return it }
            // A renderer that names the Adreno model is right; the chip and board only fill in for one that doesn't.
            val model = Regex("""adreno\D*(\d{3})\b""", RegexOption.IGNORE_CASE).find(renderer)?.groupValues?.get(1)
            val chip = if (model == null) soc else ""
            val board = if (model == null) hardware else ""
            return when {
                isAdreno85x(renderer) -> ADRENO_85X
                model == "845" -> ADRENO_845
                model == "830" || chip.contains("SM8750", true) -> ADRENO_830
                model == "840" || chip.contains("SM8850", true) -> ADRENO_840
                // "sun" is the 8 Elite's board name. A chip we know under another name wins over it.
                board.equals("sun", true) && !isAdreno8xx(renderer, chip, "") -> ADRENO_830
                isAdreno8xx(renderer, chip, board) -> ADRENO_8XX
                isAdreno722(renderer) -> ADRENO_722
                model == "750" || chip.contains("SM8650", true) -> ADRENO_750
                model == "740" || chip.contains("SM8550", true) -> ADRENO_740
                renderer.contains("adreno", true) -> otherAdreno(model)
                renderer.contains("powervr", true) -> GpuProfile(
                    driver = GraphicsDrivers.SYSTEM,
                    tuDebug = "",
                    screenSize = "1280x720",
                    label = renderer.trim(),
                    edition = renderer.trim(),
                    maxDeviceMemory = 2048,
                    isPowerVr = true,
                    supported = false,
                )
                else -> GpuProfile(GraphicsDrivers.SYSTEM, "", "1280x720", renderer, renderer.ifBlank { "Unknown GPU" }, supported = false)
            }
        }
    }
}

/**
 * The wrapper's settings for [gpu]'s driver. [options] are overrides [planGraphics][app.gamenative.wow.planGraphics] accepted.
 * [ramCapMb] is the memory limit for this phone's RAM. It only fills in for a limit the player didn't choose, and isn't part of
 * [gpu]: drivers are matched on the whole profile, so a changed one would lose its downloads and render modes.
 */
internal fun graphicsDriverConfig(
    gpu: GpuProfile,
    wrapper: GraphicsWrapper = GraphicsWrapper.AUTO,
    options: Map<GraphicsOption, String> = emptyMap(),
    ramCapMb: Int = 0,
): String {
    val memory = options[GraphicsOption.MEMORY]?.toIntOrNull()?.let { if (gpu.maxDeviceMemory > 0) minOf(it, gpu.maxDeviceMemory) else it }
        ?: listOf(gpu.maxDeviceMemory, ramCapMb).filter { it > 0 }.minOrNull() ?: 0
    return "version=${gpu.driver},adrenotoolsTurnip=1,resourceType=buffer,bcnEmulation=${options[GraphicsOption.BCN] ?: "auto"},quality=high" +
        (if (isGameNativeWrapper(resolveWrapper(gpu, wrapper))) {
            // The renderer applies the vendor exclusions before enabling the external compute layer.
            ",bcnEmulationType=compute,bcnEmulationCache=${if (options[GraphicsOption.TEXTURE_CACHE] == "off") 0 else 1},gpuName=Device"
        } else "") +
        (if (gpu.isMali) ",mali=1" else "") +
        (if (gpu.isMali && resolveWrapper(gpu, wrapper) == STANDARD_WRAPPER) ",gpuName=Device" else "") +
        (if (memory > 0) ",maxDeviceMemory=$memory" else "")
}

/**
 * Any Adreno 8xx GPU: the renderer says "Adreno (TM) 8xx", or the chip is one of the Snapdragon 8xx-GPU
 * parts (SM8735 8s Gen 4, SM8750 8 Elite, SM8845 8 Gen 5, SM8850 8 Elite Gen 5; "sun" is the 8 Elite's board name).
 * The 7xx driver can't run these, so WoW would see no usable graphics card.
 */
internal fun isAdreno8xx(renderer: String, socModel: String, hardware: String): Boolean =
    Regex("""adreno\D*8\d\d""", RegexOption.IGNORE_CASE).containsMatchIn(renderer) ||
        listOf("SM8735", "SM8750", "SM8845", "SM8850").any { socModel.contains(it, ignoreCase = true) } ||
        hardware.equals("sun", ignoreCase = true)

/** The display socket Wine connects to: TMPDIR (imagefs/usr/tmp) + /.X11-unix/X0. */
internal fun xSocketPath(imageFsRoot: File) = "${imageFsRoot.path}/usr/tmp/.X11-unix/X0"

/** A Unix socket path has to fit in sun_path: 108 bytes with the closing NUL. */
internal fun fitsSocketPath(path: String) = path.toByteArray(Charsets.UTF_8).size <= 107

/** An Adreno 850 to 899, from the renderer name ("Adreno (TM) 850"). */
internal fun isAdreno85x(renderer: String): Boolean = Regex("""adreno\D*8[5-9]\d\b""", RegexOption.IGNORE_CASE).containsMatchIn(renderer)

/** An Adreno 722, from the renderer name ("Adreno (TM) 722"). */
internal fun isAdreno722(renderer: String): Boolean = Regex("""adreno\D*722\b""", RegexOption.IGNORE_CASE).containsMatchIn(renderer)

/** Meta Quest 3 or 3S: Oculus hardware with the Snapdragon XR2 Gen 2 (SXR2230P). */
internal fun isMetaQuest3(manufacturer: String, model: String, socModel: String): Boolean =
    manufacturer.equals("Oculus", ignoreCase = true) &&
        (model.startsWith("Quest 3", ignoreCase = true) || socModel.equals("SXR2230P", ignoreCase = true))

internal fun fitScreenSizeToWindow(context: Context, baseSize: String, choice: RenderSize = RenderSizes.selected): String {
    val (windowWidth, windowHeight) = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        context.getSystemService(WindowManager::class.java).currentWindowMetrics.bounds.let { it.width() to it.height() }
    } else {
        context.resources.displayMetrics.let { it.widthPixels to it.heightPixels }
    }
    return renderSize(choice, baseSize, windowWidth, windowHeight)
}

/**
 * The game's screen size for [choice], matched to the phone's current landscape aspect ratio so the picture fills the screen
 * without side bars on any phone: [RenderSize.NATIVE] is the phone's exact pixels; [RenderSize.AUTO] follows the phone
 * resolution (short edge capped at 1080); 720p/900p/1080p keep their short-edge tier (720/900/1080) and derive the width from
 * the live window aspect ratio (rounded to an even pixel count).
 */
internal fun renderSize(choice: RenderSize, profileSize: String, windowWidth: Int, windowHeight: Int): String {
    val landscapeW = maxOf(windowWidth, windowHeight)
    val landscapeH = minOf(windowWidth, windowHeight)
    if (landscapeW <= 0 || landscapeH <= 0) {
        return if (choice == RenderSize.AUTO) fitScreenSize(profileSize, landscapeW, landscapeH) else (choice.size ?: profileSize)
    }
    if (choice == RenderSize.NATIVE) return "${landscapeW / 2 * 2}x${landscapeH / 2 * 2}"
    val aspect = landscapeW.toFloat() / landscapeH
    val targetH = when (choice) {
        RenderSize.AUTO -> minOf(landscapeH, 1080)
        else -> (choice.size?.substringAfter('x')?.toIntOrNull() ?: 720)
    }
    val h = targetH / 2 * 2
    val w = ((h * aspect) / 2f).roundToInt() * 2
    return "${w}x${h}"
}

/**
 * Reshapes the GPU's 16:9 render budget to the current window's aspect ratio so the game fills
 * non-16:9 screens (e.g. a foldable's near-square inner display) instead of being letterboxed.
 * The pixel count stays the same as [baseSize], so GPU cost matches the 16:9 default.
 */
internal fun fitScreenSize(baseSize: String, windowWidth: Int, windowHeight: Int): String {
    if (windowWidth <= 0 || windowHeight <= 0) return baseSize
    val (baseWidth, baseHeight) = baseSize.split("x").map { it.toInt() }
    val aspect = maxOf(windowWidth, windowHeight).toFloat() / minOf(windowWidth, windowHeight)
    val height = sqrt(baseWidth * baseHeight / aspect)
    val width = height * aspect
    return "${(width / 2).roundToInt() * 2}x${(height / 2).roundToInt() * 2}"
}

/**
 * The most the game may draw. It never goes past the resolution in its config, even when its window grows, so this has
 * room for any shape of the same pixel count from square to 2.5:1 (a foldable opened or closed while playing).
 */
internal fun largestScreenSize(screenSize: String): String {
    val (width, height) = screenSize.split("x").map { it.toInt() }
    val square = sqrt(width.toFloat() * height)
    fun even(v: Float) = (v / 2).roundToInt() * 2
    return "${maxOf(width, even(square * sqrt(2.5f)))}x${maxOf(height, even(square))}"
}

internal suspend fun prepareLaunch(
    context: Context,
    gameRoot: File,
    product: WowProduct,
    gpu: GpuProfile,
    screenSize: String,
    onProgress: (String, Float) -> Unit,
): String {
    val onStatus: (String) -> Unit = { onProgress(it, -1f) }
    app.gamenative.wow.debug.DebugSessions.gameStarts(context)
    app.gamenative.wow.FishingMode.gameStarts(context)
    app.gamenative.wow.VirtualPadMode.gameStarts(context)
    // On an SD card set up as internal storage (/mnt/expand/<id>/...) the game's display socket path is too long for
    // Linux, so the game would close as it opens its window (#70). Say so instead.
    check(fitsSocketPath(xSocketPath(ImageFs.find(context).rootDir))) { context.getString(R.string.fw_adopted_storage_path_too_long) }
    installBundledComponents(context, gpu, onStatus)
    val dir = GraphicsDrivers.driversDir(context)
    val wrapper = WrapperSettings.chosen(context)
    WrapperSettings.clearUnconfirmedDriver(context, gpu)
    val selectedDriver = GraphicsDrivers.chosen(context)
    val requested = resolveGraphics(context, gpu, selectedDriver, wrapper)
    val plan = if (requested.kind == DriverKind.PANVK) {
        onStatus(context.getString(R.string.fw_panvk_check))
        val installed = requested.driver != GraphicsDrivers.PANVK || PanVk.install(dir) { context.assets.open("bundled_components/${PanVk.ASSET}") }
        val renderer = if (installed) probePanVk(context, requested.driver) else null
        val verified = requested.afterPanVkProbe(context, gpu, wrapper, renderer)
        val probeLog = "PanVK probe: driver=${requested.driver} installed=$installed renderer=$renderer game=${verified.driver} host=System"
        Timber.i(probeLog)
        if (BuildConfig.DEV) app.gamenative.wow.debug.DevLog.launch(probeLog)
        if (verified.driver == GraphicsDrivers.SYSTEM) {
            app.gamenative.ui.util.SnackbarManager.show(context.getString(R.string.fw_panvk_fallback))
        }
        verified
    } else requested
    if (plan.dxvk != DXVK_STANDARD) check(installDxvk(context, plan.dxvk, onStatus)) { context.getString(R.string.fw_tuning_dxvk_failed) }

    if (product != WowProduct.CLASSIC_ERA && !product.isLegacyVanilla) {
        check(File(gameRoot, BUILD_INFO).exists()) { "Missing $BUILD_INFO in $gameRoot. Copy it from your WoW install." }
    }
    var legacyX11Size = screenSize
    val touch = product.supportsTouch
    val wasTouch = TouchModes.lastLaunchWasTouch(context)
    // Touch mode moves through the virtual pad's analog stick, which WoW only reads with gamepad input on.
    val gamePadEnable = if (touch || wasTouch) "1" else null
    try {
        val flavorDir = product.resolveDir(gameRoot)
        if (!product.isLegacyVanilla) {
            ensureGameConfig(gameRoot, product, GameScreen.startSize(context, screenSize), gamePadEnable)
            if (GameGraphicsPresets.applyPendingIfAny(context, gameRoot, product) == GameGraphicsPresets.Result.FAILED) {
                app.gamenative.ui.util.SnackbarManager.show(context.getString(R.string.fw_preset_failed))
                app.gamenative.wow.ui.NextPlay.pending = true
            }
            app.gamenative.wow.LayoutBackup.backup(context, flavorDir)
        } else {
            BattleNetSignIn.load(context)?.let { BattleNetSignIn.ensureTurtleAccountName(gameRoot, it.email) }
            // 1.12 has no RenderScale CVar: render scale scales the backbuffer (gxResolution); fullscreen stretches it to X11 root.
            // Must use gxWindowed "0" + gxMaximize "1": gxWindowed "1" + gxMaximize "0" creates a decorated Wine window with
            // a title bar (WoW icon + minimize/maximize/close) and black side bars when gxResolution != phone aspect.
            val cfg = File(flavorDir, "WTF/Config.wtf")
            cfg.parentFile?.mkdirs()
            if (!cfg.isFile) cfg.writeText("")
            if (app.gamenative.wow.GameGraphicsPresets.applyPendingIfAny(context, gameRoot, product) == app.gamenative.wow.GameGraphicsPresets.Result.FAILED) {
                app.gamenative.ui.util.SnackbarManager.show(context.getString(R.string.fw_preset_failed))
            }
            val scale = app.gamenative.wow.GameGraphicsPresets.renderScale(context, gameRoot, product)
            // Use phone-fitted screenSize directly (not GameScreen.startSize's square fishing/pad canvas) so aspect == phone aspect.
            val startRes = app.gamenative.wow.product.scaledRenderSize(screenSize, scale)
            // X11 root (and container screenSize) must match the scaled backbuffer, otherwise 1.12 falls back to 800x600.
            legacyX11Size = startRes
            val existing = cfg.readLines()
            val updated = legacyConfigLines(existing, startRes)
            if (updated != existing) cfg.writeText(updated.joinToString("\n", postfix = "\n"))
        }
        TouchAddonInstaller.sync(context, gameRoot, product, touch)
        if (product.isLegacyVanilla) app.gamenative.wow.LegacyBridgeInstaller.sync(context, flavorDir)
        app.gamenative.wow.debug.DebugReport.gameFolder = flavorDir
    } catch (e: Exception) {
        if (e.isPermissionDenied()) throw StorageAccessDeniedException(e)
        throw e
    }

    val exeName = product.resolveExeName(gameRoot)
    val gameExe = File(product.resolveDir(gameRoot), exeName)
    if (product == WowProduct.TURTLE && gameExe.exists()) {
        // Incremental SHA-256 patch sync for Water-Capybara 1.18.1; offline failure never blocks local play.
        try {
            val primaryCdn = app.gamenative.wow.product.TurtleConfig.selectedCdn(context)
            onStatus("正在检查水豚服 1.18.1 更新...")
            val sync = app.gamenative.wow.install.TurtlePatchSync.sync(
                http = app.gamenative.utils.Net.downloadHttp,
                gameRoot = gameRoot,
                primaryCdn = primaryCdn,
                onProgress = { p ->
                    val label = p.currentFile ?: "正在同步水豚服 1.18.1 补丁..."
                    onProgress(label, p.fraction ?: -1f)
                },
            )
            if (!sync.upToDate) {
                Timber.i("Turtle 1.18.1 synced: updated=${sync.updatedFiles}/${sync.totalFiles} bytes=${sync.downloadedBytes}")
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Timber.w(e, "Turtle 1.18.1 patch check failed, launching existing local client")
        }
    }
    if (product == WowProduct.CLASSIC_ERA && gameExe.exists()) {
        // Check online incremental patches from Capybara CDN before launch; offline failure never blocks local play.
        var syncedBuildConfig: String? = null
        var syncedCdnConfig: String? = null
        var dataSynced = false
        try {
            val primaryCdn = app.gamenative.wow.product.CapybaraConfig.selectedCdn(context)
            onStatus("正在检查水豚服在线补丁...")
            val sync = app.gamenative.wow.install.CapybaraPatchSync.sync(
                http = app.gamenative.utils.Net.downloadHttp,
                gameRoot = gameRoot,
                primaryCdn = primaryCdn,
                onProgress = { p ->
                    val label = p.currentFile ?: "正在同步水豚服补丁..."
                    onProgress(label, p.fraction ?: -1f)
                },
            )
            syncedBuildConfig = sync.version.buildConfig
            syncedCdnConfig = sync.version.cdnConfig
            dataSynced = !sync.skippedUpToDate
            if (dataSynced || sync.exeUpdated) {
                Timber.i("Capybara patch synced: build=${sync.version.versionsName} files=${sync.updatedFiles} exeUpdated=${sync.exeUpdated}")
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Timber.w(e, "Capybara online patch check failed, launching existing local client")
        }
        // Only rewrite Build Key / CDN Key after a real Data/ sync; never clobber a healthy desktop-repaired .build.info.
        runCatching { ensureCapybaraBuildInfo(gameRoot, syncedBuildConfig, syncedCdnConfig, dataSynced) }
            .onFailure { Timber.w(it, "Failed to refresh Capybara .build.info") }
    }
    if (!gameExe.exists()) {
        check(product != WowProduct.CLASSIC_ERA && !product.isLegacyVanilla) {
            "Missing $exeName in ${product.resolveDir(gameRoot)}. Import your game client first."
        }
        try {
            WowClientDownloader.download(context, gameRoot, product, onProgress)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            if (!gameExe.exists()) throw IllegalStateException("Couldn't download $exeName: ${e.message}", e)
            Timber.w(e, "Client update check failed, launching the existing $exeName")
        }
    }

    onStatus(context.getString(R.string.fw_configuring_container, gpu.label))
    val containerManager = ContainerManager(context)
    Timber.i("Graphics driver: ${plan.driver} (requested ${requested.driver})")
    val useX64 = product.usesX64Exe(gameRoot)
    val usedDxvk = if (useX64) DXVK_X64 else plan.dxvk
    val usedProton = if (product == WowProduct.CLASSIC_ERA && useX64) PROTON_X64_VERSION else PROTON_VERSION
    if (BuildConfig.DEV) {
        val log = app.gamenative.wow.debug.DevLog
        log.launch(log.device(runCatching { GPUInformation.getRenderer(context) }.getOrNull() ?: "?"))
        log.launch("profile=$gpu resolution=$screenSize")
        val driverVersion = log.driverVersion(context, plan.driver)
        log.launch("driver=${plan.driver} driverVersion=$driverVersion proton=$usedProton dxvk=$usedDxvk")
    }
    val x11Size = if (product.isLegacyVanilla) legacyX11Size else screenSize
    val config = containerConfig(gameRoot, product, plan, x11Size, GameMicrophone.opensAtLaunch(context))
    val effectiveSummary = plan.summary.replace("dxvk=${plan.dxvk}", "dxvk=$usedDxvk")
    val graphicsSummary = "profile=${gpu.label} chosenWrapper=$wrapper chosenDriver=${selectedDriver ?: "Automatic"} requested=${requested.driver} " +
        "archive=${app.gamenative.wow.WrapperArchive.forSelection(plan.wrapper)?.asset} $effectiveSummary config=${plan.config} env=[${config.optString("envVars")}]"
    app.gamenative.wow.debug.DebugReport.recordGraphics(context, graphicsSummary)
    val blocker = if (FrameGeneration.isArmed(context)) FrameGeneration.blocker(context, gpu, FrameGeneration.gxLog(File(gameRoot, product.flavorDir))) else null
    val frameGeneration = FrameGeneration.isArmed(context) && blocker == null
    val engine = FrameGeneration.engine(context)
    blocker?.let {
        FrameGenReport.note("refused engine=\"${engine.fullName}\" reason=${it.name.lowercase()}")
        app.gamenative.ui.util.SnackbarManager.show(context.getString(it.message))
    }
    val place = app.gamenative.wow.debug.GamePlace.of(context, gameRoot)?.toString()
    app.gamenative.wow.debug.LaunchHistory.start(
        context,
        app.gamenative.wow.debug.LaunchHistory.Launch(
            at = System.currentTimeMillis(),
            app = app.gamenative.wow.debug.LaunchHistory.appVersion,
            wrapper = plan.wrapper,
            chosen = selectedDriver ?: "Automatic",
            planned = plan.driver,
            dxvk = usedDxvk,
            resolution = screenSize,
            options = plan.overrides.entries.joinToString("+") { "${it.key.key}:${it.value}" }.ifEmpty { "none" },
            frameGeneration = frameGeneration,
            place = place,
            engine = engine.fullName.takeIf { frameGeneration },
        ),
    )
    app.gamenative.wow.debug.DriverEvidence.start(context, plan.driver, gpu.isAdreno, plan.kind)
    app.gamenative.wow.debug.GameLog.starting(
        context, File(gameRoot, product.flavorDir),
        mapOf(
            "chosen by the player" to "wrapper $wrapper, driver ${selectedDriver ?: "automatic"}, options ${plan.overrides.entries.joinToString { "${it.key.key}=${it.value}" }.ifEmpty { "none" }}",
            "used" to graphicsSummary,
            "driver version" to app.gamenative.wow.debug.DevLog.driverVersion(context, plan.driver),
            "resolution" to "${RenderSizes.selected.label}, $screenSize",
            "Proton" to usedProton,
            "game place" to place.orEmpty(),
        ),
    )
    if (blocker == null) app.gamenative.wow.debug.DebugParts.framegen.log {
        when {
            frameGeneration -> "chosen: ${engine.fullName}"
            FrameGeneration.isEnabled(context) -> "not chosen: ${engine.fullName} without Lossless.dll"
            else -> "not chosen: switched off"
        }
    }
    if (BuildConfig.DEV) app.gamenative.wow.debug.DevLog.launch(graphicsSummary)
    val container = containerManager.getContainerById(CONTAINER_ID)
    if (touch) {
        config.put("touchscreenMode", true)
        // Kept once set, so the player's own gesture tweaks from the in-game menu survive launches.
        // A preset variant is rewritten so the keyboard-swipe toggle takes effect; a config the player customised stays.
        if (container == null || !container.isTouchscreenMode || container.gestureConfig.isBlank() || TouchGesturePreset.isPreset(container.gestureConfig)) config.put("gestureConfig", TouchGesturePreset.json(context))
    } else if (wasTouch) config.put("touchscreenMode", false)
    TouchModes.markLaunch(context, touch)
    if (container == null) {
        onStatus(context.getString(R.string.fw_creating_prefix))
        containerManager.createContainer(CONTAINER_ID, config)
    } else {
        container.loadData(config)
        container.saveData()
    }
    check(containerManager.hasContainer(CONTAINER_ID)) { "Container creation failed. Check system storage and logs." }
    // Frame generation follows Settings; the in-game menu's other choices stay in the container.
    containerManager.getContainerById(CONTAINER_ID)?.apply {
        // Only LSFG can have its layer inside the game, and only that died in the game's device rebuild.
        FrameGeneration.setUsedLastLaunch(context, frameGeneration && engine == FrameGenEngine.LSFG)
        putExtra(LsfgVkManager.EXTRA_ARMED, frameGeneration.toString())
        putExtra(LsfgVkManager.EXTRA_ENGINE, engine.key)
        putExtra(LsfgVkManager.EXTRA_OTHER_GPU, (!gpu.isAdreno).toString())
        putExtra(LsfgVkManager.EXTRA_BACKEND, FrameGeneration.backendForStart(context, gpu, LsfgVkManager.backend(this)))
        saveData()
    }
    return CONTAINER_ID
}

/** The container's environment. Rebuilt for every launch, so a flag from an earlier driver or override can't stay behind. */
internal fun graphicsEnvironment(
    gpu: GpuProfile,
    manufacturer: String,
    options: Map<GraphicsOption, String> = emptyMap(),
    kind: DriverKind = driverKind(gpu),
): String {
    val noShaderCache = options[GraphicsOption.SHADER_CACHE] == "off"
    val common = "WRAPPER_MAX_IMAGE_COUNT=0 ZINK_DESCRIPTORS=lazy ZINK_DEBUG=compact,deck_emu " +
        "MESA_SHADER_CACHE_DISABLE=${noShaderCache && kind != DriverKind.OTHER} MESA_SHADER_CACHE_MAX_SIZE=512MB mesa_glthread=true WINEESYNC=0"
    val flags = buildString {
        if (!gpu.isMali) append(" MESA_VK_WSI_PRESENT_MODE=mailbox")
        // Proprietary/System Mali drivers lack implicit cross-process sync on AHB swapchain buffers,
        // so VulkanRenderer can sample an AHB before Mali finishes rendering it (1–2 frame rollbacks).
        if (gpu.isMali && kind == DriverKind.OTHER) append(" MESA_VK_WSI_DEBUG=forcesync")
        // GameNative's wrapper then shows DXVK Imagination's driver ID, which turns on its tiler path. Standard was never run with it.
        if (gpu.isPowerVr && resolveDxvk(gpu, options[GraphicsOption.DXVK], kind) == DXVK_PATCHED) append(" WRAPPER_DXVK_IMAGINATION_TILER=1")
        // Proprietary/System Vulkan drivers don't use Mesa's disk shader cache under Wine; persist DXVK's VkPipelineCache instead.
        if (kind == DriverKind.OTHER && !noShaderCache) append(" DXVK_VK_PIPELINE_CACHE=1")
        if (kind == DriverKind.TURNIP) {
            val render = options[GraphicsOption.RENDER]
            val debug = (TurnipCatalog.flags(gpu) ?: gpu.tuDebug).split(",").filter { it.isNotEmpty() && (render == null || (it != "sysmem" && it != "gmem")) } +
                listOfNotNull(render, "nolrz".takeIf { options[GraphicsOption.LRZ] == "off" || needsNoLrz(gpu.driver) })
            if (debug.isNotEmpty()) append(" TU_DEBUG=${debug.joinToString(",")}")
            if (manufacturer.equals("samsung", true) && options[GraphicsOption.UBWC] != "off") append(" FD_DEV_FEATURES=enable_tp_ubwc_flag_hint=1")
        }
        // Only DXVK's "compiling shaders" note. The app has its own FPS display.
        if (options[GraphicsOption.SHADER_HUD] == "on") append(" DXVK_HUD=compiler")
    }
    return "$common$flags VKD3D_SHADER_MODEL=6_0 PULSE_LATENCY_MSEC=144"
}

/** DXVK's settings. Only the patched build gets the memory cap; Standard never had one, and other GPUs keep it that way. */
internal fun dxwrapperConfig(plan: GraphicsPlan): String {
    val memory = if (plan.dxvk == DXVK_PATCHED) KeyValueSet(plan.config).get("maxDeviceMemory") else ""
    return "version=${plan.dxvk}-1" + if (memory.isEmpty()) "" else ",maxDeviceMemory=$memory"
}

internal fun containerConfig(gameRoot: File, product: WowProduct, plan: GraphicsPlan, screenSize: String, micEnabled: Boolean): JSONObject {
    val useX64 = product.usesX64Exe(gameRoot)
    val isTurtle = product.isLegacyVanilla
    // Turtle WoW 1.18.1 (32-bit DX9 Wow.exe): match the smooth Winlator-CMOD setup on Redmi K80 Pro
    // (ARM64EC Proton + FEXCore PERFORMANCE + dxvk-2.4.1-x64 syswow64/d3d9.dll + LC_ALL=zh_CN.UTF-8).
    // Capybara 1.14.2 (CLASSIC_ERA): x86_64 Proton + Box64 0.4.2 + dxvk-2.4.1-x64.
    val useBox64 = product == WowProduct.CLASSIC_ERA && useX64
    val wine = if (useBox64) "$PROTON_X64_VERSION-1" else "$PROTON_VERSION-1"
    val dxvkVersion = if (useX64) DXVK_X64 else plan.dxvk
    val dxvkCfg = if (useX64) "version=$DXVK_X64-1" else dxwrapperConfig(plan)
    val envVars = when {
        isTurtle -> "${plan.env} LC_ALL=zh_CN.UTF-8 WINEDLLOVERRIDES=mscoree,mshtml= WINEDEBUG=+err,+loaddll"
        useBox64 -> "${plan.env} BOX64_DYNAREC_STRONGMEM=1 WINEDLLOVERRIDES=mscoree,mshtml= WINEDEBUG=+err,+loaddll,+process"
        else -> plan.env
    }
    return JSONObject().apply {
        put("id", CONTAINER_ID)
        put("name", when (product) {
            WowProduct.CLASSIC_ERA -> app.gamenative.wow.product.CapybaraConfig.DISPLAY_NAME
            WowProduct.TURTLE -> product.displayName
            else -> "WoW Forever"
        })
        put("screenSize", screenSize)
        put("envVars", envVars)
        put("graphicsDriver", plan.wrapper)
        put("graphicsDriverVersion", plan.driver)
        put("graphicsDriverConfig", plan.config)
        put("displayRenderer", "vulkan")
        put("dxwrapper", "dxvk-$dxvkVersion-1")
        put("dxwrapperConfig", dxvkCfg)
        put("wineVersion", wine)
        put("containerVariant", "bionic")
        if (useBox64) {
            put("box64Version", "0.4.2")
        } else {
            if (isTurtle) {
                put("fexcoreVersion", "2612-0")
                put("fexcorePreset", com.winlator.fexcore.FEXCorePreset.PERFORMANCE)
            } else {
                put("fexcoreVersion", "2609-0")
            }
        }
        put("drives", "G:${gameRoot.path}")
        val resolvedExe = File(product.resolveDir(gameRoot), product.resolveExeName(gameRoot))
        val customExe = File(gameRoot, "${product.flavorDir}/WowClassic_ForCustomServers.exe")
        val arctiumExe = File(gameRoot, "Arctium WoW Launcher.exe")
        when {
            isTurtle -> {
                put("executablePath", "G:\\${resolvedExe.name}")
                put("execArgs", "")
            }
            // Prefer the live _classic_era_/WowClassic.exe updated by the desktop launcher / classic-exe.json.
            product == WowProduct.CLASSIC_ERA && resolvedExe.isFile -> {
                put("executablePath", "G:\\${product.flavorDir}\\${resolvedExe.name}")
                put("execArgs", "-d3d11")
            }
            product == WowProduct.CLASSIC_ERA && customExe.isFile -> {
                put("executablePath", "G:\\${product.flavorDir}\\WowClassic_ForCustomServers.exe")
                put("execArgs", "-d3d11")
            }
            product == WowProduct.CLASSIC_ERA && arctiumExe.isFile -> {
                put("executablePath", "G:\\Arctium WoW Launcher.exe")
                put("execArgs", "--version=ClassicEra")
            }
            else -> {
                put("executablePath", "G:\\${product.flavorDir}\\${product.resolveExeName(gameRoot)}")
                put("execArgs", "-d3d11")
            }
        }
        put("showFPS", true)
        // Always written, so a container that had it on is turned off.
        put("micEnabled", micEnabled)
        // Keep running in the background: a suspended client drops its Battle.net connection, e.g. while the
        // player fetches an authenticator code from another app (found by upstream).
        put("suspendPolicy", Container.SUSPEND_POLICY_NEVER)
        put("startupSelection", Container.STARTUP_SELECTION_AGGRESSIVE.toInt())
        put("wow64Mode", !useBox64)
        put("wincomponents", "direct3d=0,directsound=0,directinput8=0,directinput=0,directmusic=0,directshow=0,directplay=0,vcrun2010=0,wmdecoder=0,opengl=0")
    }
}

private const val GX_API_LINE = "SET gxApi \"D3D11\""

/**
 * Answers the game's first-start Screen Narrator prompt, which otherwise sits in front of the login
 * screen and stops login.txt auto-login (found on device by upstream). Added once; a player's own choice stays.
 */
private val NARRATOR_KEYS = setOf("showScreenNarrationDialog", "accessibilityScreenNarrationEnabled")

/**
 * A client setting Blizzard's servers started sending WoW Forever on 2026-11-11. The first time the game gets it, it
 * rebuilds its graphics device to apply it and then saves it to Config.wtf. The frame-generation layer didn't survive
 * that rebuild, so with frame generation on the game crashed at every start before it could save it (#46). Starting with
 * the current value already saved skips the rebuild. If Blizzard changes the value the game just rebuilds once more,
 * and [FrameGeneration.sitsOutAfterRebuildCrash] covers that start.
 */
private const val WORK_OPTIMS_KEY = "ClientSettings_WORK_OPTIMS_BY_API_MASK"
internal const val WORK_OPTIMS_LINE = "SET $WORK_OPTIMS_KEY \"16001,0xe,0x0,0x1ff\""

/** Retail only gets what it needs to start, fill the screen and use a controller; the rest is a Classic-era handheld preset. */
private val RETAIL_DEFAULTS = setOf("portal", "agentUID", "gxApi", "textLocale", "audioLocale", "gxMaximize", "GamePadEnable", "InputDeviceInterfaceStyle") + NARRATOR_KEYS

/**
 * The text language to give the game for [locale]. With Italian text, client 1.60.1.70862 stops at start-up with
 * ERROR #134 "Failed to download required build info asset" (issue #22), so it gets English. Italian audio works.
 */
internal fun gameTextLocale(locale: String) = if (locale.equals(BROKEN_TEXT_LOCALE, ignoreCase = true)) "enUS" else locale

private const val BROKEN_TEXT_LOCALE = "itIT"
private const val TEXT_LOCALE = "SET textLocale "
private const val AUDIO_LOCALE = "SET audioLocale "

/** The text language set in Config.wtf [lines], or null if there is none. */
internal fun configTextLocale(lines: List<String>): String? = configValue(lines, TEXT_LOCALE)

/** The login portal set in Config.wtf [lines] ("US", "EU", ...), or null if there is none. */
internal fun configPortal(lines: List<String>): String? = configValue(lines, "SET portal ")

private fun configValue(lines: List<String>, prefix: String): String? =
    lines.lastOrNull { it.trim().startsWith(prefix, ignoreCase = true) }
        ?.substringAfter('"', "")?.substringBefore('"')?.takeIf { it.isNotEmpty() }

private fun configDefaults(product: WowProduct, locale: String, portal: String) = linkedMapOf(
    "portal" to "\"$portal\"",
    "agentUID" to "\"${product.code}\"",
    "gxApi" to "\"D3D11\"",
    "textLocale" to "\"${gameTextLocale(locale)}\"",
    "audioLocale" to "\"$locale\"",
    "gxMaximize" to "\"1\"",
    // Stop WoW's first-boot AutoDetect from seeing 8–16 GB RAM and overwriting handheld defaults with Quality 3.
    "hwDetect" to "\"0\"",
    "graphicsQuality" to "\"0\"",
    "ResampleQuality" to "\"0\"",
    "RenderScale" to "\"1\"",
    "farclip" to "\"1200\"",
    "horizonClip" to "\"1200\"",
    "RAIDfarclip" to "\"1200\"",
    "RAIDhorizonClip" to "\"1200\"",
    "shadowMode" to "\"0\"",
    "RAIDshadowMode" to "\"0\"",
    "graphicsShadowQuality" to "\"0\"",
    "raidGraphicsShadowQuality" to "\"0\"",
    "worldBaseMip" to "\"0\"",
    "RAIDworldBaseMip" to "\"0\"",
    "graphicsTextureResolution" to "\"2\"",
    "raidGraphicsTextureResolution" to "\"2\"",
    "componentTextureLevel" to "\"0\"",
    "RAIDcomponentTextureLevel" to "\"0\"",
    "entityShadowFadeScale" to "\"0\"",
    "refraction" to "\"0\"",
    "groundEffectDensity" to "\"16\"",
    "GamePadEnable" to "\"1\"",
    "InputDeviceInterfaceStyle" to "\"1\"",
    "showScreenNarrationDialog" to "\"0\"",
    "accessibilityScreenNarrationEnabled" to "\"0\"",
).let { all -> if (product == WowProduct.RETAIL) all.filterKeys { it in RETAIL_DEFAULTS } else all }

internal fun flavorInfoText(product: WowProduct) = "Product Flavor!STRING:0\n${product.code}\n"

private fun ensureGameConfig(root: File, product: WowProduct, screenSize: String, gamePadEnable: String?) {
    val flavorDir = File(root, product.flavorDir)
    flavorDir.mkdirs()
    val flavorInfo = File(flavorDir, ".flavor.info")
    if (!flavorInfo.exists()) {
        flavorInfo.writeText(flavorInfoText(product))
    }
    val configWtf = File(flavorDir, "WTF/Config.wtf")
    val updated = buildConfigWtf(
        configWtf.takeIf { it.exists() }?.readLines(),
        product,
        screenSize,
        installLocale(root, product),
        installPortal(root, product),
        forcePortal = GameRegions.chosen != null && product != WowProduct.CLASSIC_ERA,
        gameAccount = app.gamenative.wow.product.GameAccounts.chosen,
        forceLocale = app.gamenative.wow.product.GameLanguages.chosen != null,
        gamePadEnable = gamePadEnable,
    ) ?: return
    configWtf.parentFile?.mkdirs()
    configWtf.writeTextSafely(updated.joinToString("\n") + "\n")
}

/**
 * 1.12 (legacy vanilla / Capybara 1.12.1 MPQ) Config.wtf lines, reapplied on every launch:
 *  - Fullscreen borderless: gxWindowed "0" + gxMaximize "1" avoids the Wine title bar and black side bars.
 *  - scriptMemory "0": unlimited UI/addon memory (0 = no 48 MB cap), so addons never hit the
 *    "AddOns are using too much memory" limit or get kicked out on reload.
 * Idempotent: strips prior managed keys (case-insensitively) before appending the canonical lines.
 */
internal fun legacyConfigLines(existing: List<String>, startRes: String): List<String> {
    if (!startRes.matches(Regex("\\d+x\\d+"))) return existing
    val kept = existing.filterNot {
        val t = it.trimStart()
        t.startsWith("SET gxResolution ", ignoreCase = true) ||
            t.startsWith("SET gxWindowedResolution ", ignoreCase = true) ||
            t.startsWith("SET gxFullscreenResolution ", ignoreCase = true) ||
            t.startsWith("SET gxMaximize ", ignoreCase = true) ||
            t.startsWith("SET gxWindowed ", ignoreCase = true) ||
            t.startsWith("SET RenderScale ", ignoreCase = true) ||
            t.startsWith("SET scriptMemory ", ignoreCase = true)
    }
    return kept + listOf(
        "SET gxResolution \"$startRes\"",
        "SET gxWindowedResolution \"$startRes\"",
        "SET gxFullscreenResolution \"$startRes\"",
        "SET gxWindowed \"0\"",
        "SET gxMaximize \"1\"",
        "SET scriptMemory \"0\"",
    )
}

/**
 * Returns the Config.wtf lines to write, or null when [existing] needs no change.
 * Handheld defaults are only written on first boot so in-game changes stick, with three exceptions.
 * gxApi is always forced: DXVK only works with D3D11, and a config copied from a Mac would otherwise
 * select Metal. Resolutions always match the container, which the launcher sizes from Settings, Resolution:
 * WoW's "auto" picks a 720p size because it sees a low-end Intel GPU via Wine, and saves that size on exit
 * as if the player chose it (found by upstream). gxMaximize is always fullscreen: once the game saves itself as a
 * window, it would stay a small one on every launch. A [gameAccount] picked in Account is marked as the one to
 * log into, for a Battle.net login with several WoW accounts.
 */
internal fun buildConfigWtf(
    existing: List<String>?,
    product: WowProduct,
    screenSize: String,
    locale: String = "enUS",
    portal: String = product.portal,
    forcePortal: Boolean = false,
    gameAccount: String? = null,
    forceLocale: Boolean = false,
    gamePadEnable: String? = null,
): List<String>? {
    if (existing == null) {
        val defaults = configDefaults(product, locale, portal).let { if (gamePadEnable == null) it else it + ("GamePadEnable" to "\"$gamePadEnable\"") } + RESOLUTION_KEYS.associateWith { "\"$screenSize\"" }
        return defaults.entries.map { "SET ${it.key} ${it.value}" } +
            listOfNotNull(gameAccount?.let { accountListLine(null, it) }, WORK_OPTIMS_LINE.takeIf { product == WowProduct.FOREVER })
    }
    // Only added when missing: a value the game saved from the server is newer than ours.
    val missingWorkOptims = product == WowProduct.FOREVER &&
        existing.none { it.trim().startsWith("SET $WORK_OPTIMS_KEY ", ignoreCase = true) }
    val accountLine = gameAccount?.let { account -> accountListLine(existing.lastOrNull { it.startsWith(ACCOUNT_LIST, ignoreCase = true) }, account) }
    val staleAccount = accountLine != null && existing.none { it == accountLine }
    // Without a pick the game's saved list goes, so it picks again: a saved list broke the next login with
    // BLZ51914400, and clearing it (by editing the username) let the same login through (#62).
    val savedAccountList = gameAccount == null && existing.any { it.startsWith(ACCOUNT_LIST, ignoreCase = true) }
    val staleResolutionKeys = RESOLUTION_KEYS.filter { key -> existing.none { it == "SET $key \"$screenSize\"" } }
    val wrongWindow = existing.filter { it.startsWith("SET gxMaximize ", ignoreCase = true) } != listOf(GX_MAXIMIZE_LINE)
    // A config carried over from another product (e.g. beta to launch) gets this product's portal and agent.
    // Once the player has picked a region ([forcePortal]) the portal follows it; before that a hand-edited one stays.
    val portalLine = "SET portal \"$portal\""
    val missingPortal = existing.none { it.startsWith("SET portal ", ignoreCase = true) }
    // A "TW" portal is a login server that doesn't exist (Taiwan uses KR), so it's replaced even if hand-edited.
    val deadPortal = existing.any { it.trim().equals(DEAD_PORTAL_LINE, ignoreCase = true) }
    // Restore official Capybara bundle's SET portal "127.0.0.1:1139" if rewritten to dead apac.capycraft.io or portless "127.0.0.1".
    val brokenCapyPortal = product == WowProduct.CLASSIC_ERA && existing.any {
        val t = it.trim()
        t.startsWith("SET portal ", ignoreCase = true) && (
            t.contains("apac.capycraft.io", ignoreCase = true) ||
                t.equals("SET portal \"127.0.0.1\"", ignoreCase = true)
            )
    }
    val newPortalLine = if (forcePortal || brokenCapyPortal) portalLine else "SET portal \"${GameRegion.TW.portal}\""
    val wrongPortal = (forcePortal || deadPortal || brokenCapyPortal) && existing.any { it.startsWith("SET portal ", ignoreCase = true) && it != newPortalLine }
    val agentLine = "SET agentUID \"${product.code}\""
    val wrongAgent = existing.any { it.startsWith("SET agentUID ", ignoreCase = true) && it != agentLine }
    val missingNarrator = NARRATOR_KEYS.filter { key -> existing.none { it.startsWith("SET $key ", ignoreCase = true) } }
    val brokenText = configTextLocale(existing)?.equals(BROKEN_TEXT_LOCALE, ignoreCase = true) == true
    // Once a language is picked in Settings, the game's text and audio follow the install's language, which a repair
    // moved to the pick (#63). Until then a language set in the game stays.
    val textLine = "$TEXT_LOCALE\"${gameTextLocale(locale)}\""
    val audioLine = "$AUDIO_LOCALE\"$locale\""
    val wrongLocale = forceLocale && (existing.none { it.trim() == textLine } || existing.none { it.trim() == audioLine })
    val gamePadLine = gamePadEnable?.let { "SET GamePadEnable \"$it\"" }
    val wrongGamePad = gamePadLine != null && existing.none { it.trim() == gamePadLine }
    if (!wrongGamePad && !wrongWindow && existing.any { it == GX_API_LINE } && staleResolutionKeys.isEmpty() && !missingPortal && !wrongPortal && !wrongAgent && missingNarrator.isEmpty() && !staleAccount && !savedAccountList && !brokenText && !wrongLocale && !missingWorkOptims) return null
    return existing.filterNot { line ->
        line.startsWith("SET gxApi ", ignoreCase = true) ||
            line.startsWith("SET gxMaximize ", ignoreCase = true) ||
            (wrongGamePad && line.startsWith("SET GamePadEnable ", ignoreCase = true)) ||
            (wrongPortal && line.startsWith("SET portal ", ignoreCase = true)) ||
            (wrongAgent && line.startsWith("SET agentUID ", ignoreCase = true)) ||
            ((staleAccount || savedAccountList) && line.startsWith(ACCOUNT_LIST, ignoreCase = true)) ||
            ((brokenText || wrongLocale) && line.trim().startsWith(TEXT_LOCALE, ignoreCase = true)) ||
            (wrongLocale && line.trim().startsWith(AUDIO_LOCALE, ignoreCase = true)) ||
            staleResolutionKeys.any { line.startsWith("SET $it ", ignoreCase = true) }
    } + listOfNotNull(
        GX_API_LINE,
        GX_MAXIMIZE_LINE,
        portalLine.takeIf { missingPortal },
        newPortalLine.takeIf { wrongPortal },
        agentLine.takeIf { wrongAgent },
        accountLine.takeIf { staleAccount },
        "$TEXT_LOCALE\"${gameTextLocale(BROKEN_TEXT_LOCALE)}\"".takeIf { brokenText && !wrongLocale },
        textLine.takeIf { wrongLocale },
        audioLine.takeIf { wrongLocale },
        WORK_OPTIMS_LINE.takeIf { missingWorkOptims },
        gamePadLine.takeIf { wrongGamePad },
    ) + staleResolutionKeys.map { "SET $it \"$screenSize\"" } + missingNarrator.map { "SET $it \"0\"" }
}

private const val ACCOUNT_LIST = app.gamenative.wow.product.GameAccounts.ACCOUNT_LIST
private const val DEAD_PORTAL_LINE = "SET portal \"TW\""

/**
 * The game's account list ([existing], e.g. `SET accountList "WoW1|!WoW2|"`) with [account] marked by `!`
 * as the one to log into. The game's other accounts are kept, and [account] is added if the game hasn't seen it.
 */
internal fun accountListLine(existing: String?, account: String): String {
    val names = app.gamenative.wow.product.GameAccounts.namesInLine(existing)
    val all = if (names.any { it.equals(account, ignoreCase = true) }) names else names + account
    return ACCOUNT_LIST + "\"" + all.joinToString("") { (if (it.equals(account, ignoreCase = true)) "!" else "") + it + "|" } + "\""
}

/** The language the install was made for, from the locale tag in `.build.info` (e.g. `deDE`); English if none. */
internal fun installLocale(root: File, product: WowProduct): String =
    app.gamenative.wow.product.BuildInfo.read(root)?.active(product)?.get("Tags")
        ?.split(" ", ":")?.firstOrNull { Regex("[a-z]{2}[A-Z]{2}").matches(it) } ?: "enUS"

/**
 * Live products use the region the player picked, else the install's own (its `.build.info` Branch:
 * us, eu, kr, tw), as the portal. The beta always uses its "test" portal.
 */
internal fun installPortal(root: File, product: WowProduct): String {
    if (product == WowProduct.BETA) return product.portal
    if (product == WowProduct.CLASSIC_ERA) return "127.0.0.1:1139"
    val branch = app.gamenative.wow.product.BuildInfo.read(root)?.active(product)?.get("Branch")
    return GameRegions.chosen?.portal ?: GameRegion.fromCode(branch)?.portal ?: branch?.takeIf { it.length == 2 }?.uppercase() ?: product.portal
}

/**
 * Refreshes `.build.info` safely without clobbering a healthy desktop-repaired install:
 * - Only updates `Build Key` / `CDN Key` when [dataSynced] is true (local `Data/` was actually synced).
 * - Only rewrites `CDN Hosts` / `CDN Servers` / `CDN Path` when `.build.info` still points to the dead
 *   local desktop relay (`127.0.0.1:8781`), leaving valid remote CDN entries untouched.
 */
internal fun ensureCapybaraBuildInfo(
    gameRoot: File,
    buildConfig: String?,
    cdnConfig: String?,
    dataSynced: Boolean = false,
) {
    val file = File(gameRoot, app.gamenative.wow.product.BuildInfo.FILE_NAME)
    if (!file.isFile) return
    val info = app.gamenative.wow.product.BuildInfo.read(gameRoot) ?: return
    val target = info.active(WowProduct.CLASSIC_ERA) ?: info.active(null) ?: return
    val columns = info.header.map { it.substringBefore("!") }
    val hasDeadLoopbackCdn = target["CDN Servers"].orEmpty().contains("127.0.0.1") ||
        target["CDN Hosts"].orEmpty().trim() == "127.0.0.1"
    val updates = buildMap {
        if (dataSynced && !buildConfig.isNullOrBlank()) put("Build Key", buildConfig.lowercase())
        if (dataSynced && !cdnConfig.isNullOrBlank()) put("CDN Key", cdnConfig.lowercase())
        if (dataSynced || hasDeadLoopbackCdn) {
            put("CDN Path", app.gamenative.wow.product.CapybaraConfig.CASC_PATH)
            put("CDN Hosts", "shuitun.huaijiufu.com")
            put("CDN Servers", "http://shuitun.huaijiufu.com/?maxhosts=4")
        }
    }.filterKeys { it in columns }
    if (updates.isEmpty() || updates.all { (k, v) -> target[k] == v }) return
    val updated = info.copy(rows = info.rows.map { if (it === target) it + updates else it })
    file.writeTextSafely(updated.serialize())
    Timber.i("Updated Capybara .build.info (dataSynced=$dataSynced, fields=${updates.keys.joinToString(",")})")
}

/**
 * Extracts `_classic_era_/WowClassic_ForCustomServers.exe` from the bundled
 * `_classic_era_/WowClassic_ForCustomServers-modified.zip` if not yet unpacked,
 * allowing direct launch without `Arctium WoW Launcher.exe` (.NET 7 CoreCLR).
 */
internal fun ensureCapybaraCustomExe(gameRoot: File, onStatus: (String) -> Unit) {
    val flavorDir = File(gameRoot, app.gamenative.wow.product.CapybaraConfig.FLAVOR_DIR)
    val customExe = File(flavorDir, "WowClassic_ForCustomServers.exe")
    if (customExe.isFile && customExe.length() > 10_000_000L) return
    val archive = File(flavorDir, "WowClassic_ForCustomServers-modified.zip")
    if (!archive.isFile) return
    onStatus("正在解压 WowClassic_ForCustomServers.exe...")
    java.util.zip.ZipFile(archive).use { zip ->
        val entry = zip.getEntry("WowClassic_ForCustomServers.exe")
            ?: zip.entries().asSequence().firstOrNull { it.name.endsWith(".exe", ignoreCase = true) }
            ?: return
        val tmp = File(flavorDir, "WowClassic_ForCustomServers.exe.part")
        zip.getInputStream(entry).use { input ->
            tmp.outputStream().use { output -> input.copyTo(output, 256 * 1024) }
        }
        if (customExe.exists()) customExe.delete()
        check(tmp.renameTo(customExe)) { "Failed to rename extracted ${customExe.name}" }
        Timber.i("Extracted ${customExe.absolutePath} (${customExe.length()} bytes)")
    }
}

private const val GX_MAXIMIZE_LINE = "SET gxMaximize \"1\""
private val RESOLUTION_KEYS = listOf("gxFullscreenResolution", "gxWindowedResolution")

private fun installBundledComponents(context: Context, gpu: GpuProfile, onStatus: (String) -> Unit) {
    if (canUseTurnip(gpu)) {
        installDriver(context, DEFAULT_DRIVER, "turnip-wow-26.3.zip", onStatus)
        installDriver(context, ADRENO_8XX_DRIVER, "turnip-gen8-kgsl.zip", onStatus)
        if (gpu.driver == ADRENO_8XX_DRIVER) installDriver(context, GraphicsDrivers.V32_FGFIX, "turnip-gen8-fgfix.zip", onStatus)
    }

    val sharedProtonDir = ImageFs.getSharedProtonDir(context)
    val protonDir = File(sharedProtonDir, PROTON_VERSION)
    if (!File(protonDir, "profile.json").exists() || !File(protonDir, "bin/wine").exists()) {
        onStatus(context.getString(R.string.fw_extracting_proton))
        check(extractBundledWcp(context, "$PROTON_VERSION.wcp", protonDir)) { "Failed to extract Proton or graphics components." }
        File(protonDir, "bin").listFiles()?.forEach {
            it.setExecutable(true, false)
            it.setReadable(true, false)
        }
        removeOldProton(sharedProtonDir)
    }
    ProtonMouseFix.apply(protonDir)

    // Bundle x86_64 Proton for x86_64 clients (e.g. Capybara Paradise 1.14.2 `WowClassic.exe`).
    val hasX64ProtonAsset = runCatching { context.assets.list("bundled_components")?.contains("$PROTON_X64_VERSION.wcp") == true }.getOrDefault(false)
    if (hasX64ProtonAsset) {
        val protonX64Dir = File(sharedProtonDir, PROTON_X64_VERSION)
        if (!File(protonX64Dir, "profile.json").exists() || !File(protonX64Dir, "bin/wine").exists()) {
            onStatus("正在解压 x86_64 Proton 运行时...")
            if (extractBundledWcp(context, "$PROTON_X64_VERSION.wcp", protonX64Dir)) {
                File(protonX64Dir, "bin").listFiles()?.forEach {
                    it.setExecutable(true, false)
                    it.setReadable(true, false)
                }
            } else {
                Timber.e("Failed to extract $PROTON_X64_VERSION.wcp")
            }
        }
    }

    if (!installDxvk(context, DXVK_STANDARD, onStatus)) Timber.e("Failed to extract DXVK")
    val hasX64DxvkAsset = runCatching { context.assets.list("bundled_components")?.contains("dxvk-$DXVK_X64.wcp") == true }.getOrDefault(false)
    if (hasX64DxvkAsset && !installDxvk(context, DXVK_X64, onStatus)) Timber.e("Failed to extract x86_64 DXVK")
    val hasFex2612Asset = runCatching { context.assets.list("bundled_components")?.contains("FEXCore-$FEXCORE_TURTLE.wcp") == true }.getOrDefault(false)
    if (hasFex2612Asset) check(installFexcore(context, FEXCORE_TURTLE, onStatus)) { "Failed to extract FEXCore $FEXCORE_TURTLE" }
    val hasFexCapyAsset = runCatching { context.assets.list("bundled_components")?.contains("FEXCore-$FEXCORE_CAPY.wcp") == true }.getOrDefault(false)
    if (hasFexCapyAsset && !installFexcore(context, FEXCORE_CAPY, onStatus)) Timber.e("Failed to extract FEXCore $FEXCORE_CAPY")

    ImageFsInstaller.ensureBionicLib(context, ImageFs.find(context).rootDir)
    ContentsManager(context).syncContents()
}

/** Extracts the bundled FEXCore [version] WCP unless it's already registered. False if that failed. */
private fun installFexcore(context: Context, version: String, onStatus: (String) -> Unit): Boolean {
    val fexDir = File(ContentsManager.getContentTypeDir(context, ContentProfile.ContentType.CONTENT_TYPE_FEXCORE), version)
    if (File(fexDir, "profile.json").exists()) return true
    onStatus("正在解压 FEXCore $version...")
    return extractBundledWcp(context, "FEXCore-$version.wcp", fexDir)
}

/** Reclaims ~150 MB from previous bundled Proton builds after upgrading. Their Wine bases hold drive links that lead out of the folder. */
internal fun removeOldProton(sharedProtonDir: File) {
    sharedProtonDir.listFiles()?.forEach {
        if (it.isDirectory && it.name != PROTON_VERSION && it.name != PROTON_X64_VERSION && it.name.startsWith("proton-")) FileUtils.delete(it)
    }
}

/** Extracts the bundled DXVK [version] unless it's there already. False if that failed. */
private fun installDxvk(context: Context, version: String, onStatus: (String) -> Unit): Boolean {
    val dxvkDir = File(ContentsManager.getContentTypeDir(context, ContentProfile.ContentType.CONTENT_TYPE_DXVK), version)
    if (File(dxvkDir, "profile.json").exists()) return true
    onStatus(context.getString(R.string.fw_extracting_dxvk))
    return extractBundledWcp(context, "dxvk-$version.wcp", dxvkDir)
}

private fun installDriver(context: Context, driverName: String, assetZip: String, onStatus: (String) -> Unit) {
    val driverDir = File(context.filesDir, "contents/adrenotools/$driverName")
    if (File(driverDir, "meta.json").exists()) return
    onStatus(context.getString(R.string.fw_installing_driver, driverName))
    driverDir.mkdirs()
    if (!FileUtils.extractZipFromAssets(context, "bundled_components/$assetZip", driverDir)) {
        Timber.e("Error extracting driver $driverName from $assetZip")
    }
}

private fun extractBundledWcp(context: Context, assetName: String, destination: File): Boolean {
    destination.mkdirs()
    return TarCompressorUtils.extract(TarCompressorUtils.Type.ZSTD, context, "bundled_components/$assetName", destination)
}
