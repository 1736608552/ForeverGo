package app.gamenative.wow.addons.provider

import app.gamenative.utils.Net
import app.gamenative.wow.addons.AddonCategory
import app.gamenative.wow.addons.AddonFlavor
import app.gamenative.wow.addons.ProviderIds
import app.gamenative.wow.product.TurtleConfig
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import okhttp3.OkHttpClient
import okhttp3.Request
import timber.log.Timber

/**
 * Water-Capybara (`capycraft.io`) official 1.18.1 addon repository backed by the launcher's
 * public API (`https://launcher.capycraft.io/api/addons`, 541 addons with `descriptionZh` and
 * SHA-256 mirrored zips).
 *
 * Tencent COS mirror URLs return HTTP 403 directly, so every mirrored zip URL is rewritten onto
 * [TurtleConfig.PRIMARY_CDN] (`https://shuitun.huaijiufu.com`, verified HTTP 200).
 */
class CapybaraAddonProvider(
    private val http: OkHttpClient = Net.http,
    private val catalogUrl: String = OFFICIAL_ADDONS_URL,
    private val mirrorCdn: String = TurtleConfig.PRIMARY_CDN,
    private val clock: () -> Long = System::currentTimeMillis,
) : AddonProvider {
    override val id: String = ProviderIds.GITHUB
    override val enabled: Boolean = true

    private val lock = Mutex()
    private var cached: List<Entry>? = null
    private var cachedAt = 0L

    override suspend fun search(query: String, page: Int): List<RemoteAddon> {
        if (page > 0) return emptyList()
        val needle = query.trim().lowercase()
        return load().filter { e ->
            needle.isEmpty() ||
                needle in e.remote.name.lowercase() ||
                needle in e.remote.projectId.lowercase() ||
                needle in e.remote.summary.lowercase() ||
                needle in e.searchText
        }.map { it.remote }
    }

    override suspend fun popular(page: Int): List<RemoteAddon> =
        if (page > 0) emptyList() else load().map { it.remote }

    override suspend fun popular(page: Int, category: AddonCategory?): List<RemoteAddon> =
        popular(page).filter { category == null || category in it.categories }

    override suspend fun get(projectId: String): RemoteAddon? =
        load().firstOrNull {
            it.remote.projectId.equals(projectId, ignoreCase = true) ||
                it.remote.name.equals(projectId, ignoreCase = true)
        }?.remote

    override suspend fun getMany(ids: List<String>): List<RemoteAddon> = ids.mapNotNull { get(it) }

    override suspend fun description(projectId: String): String? =
        load().firstOrNull {
            it.remote.projectId.equals(projectId, ignoreCase = true) ||
                it.remote.name.equals(projectId, ignoreCase = true)
        }?.fullDescription?.takeIf { it.isNotBlank() }

    private suspend fun load(): List<Entry> = lock.withLock {
        val now = clock()
        cached?.takeIf { now - cachedAt < TTL_MS }?.let { return@withLock it }
        val text = runCatching {
            http.newCall(Request.Builder().url(catalogUrl).build()).execute().use { resp ->
                if (!resp.isSuccessful) error("HTTP ${resp.code} from $catalogUrl")
                resp.body?.string()
            }
        }.onFailure { Timber.w(it, "Failed to load Capybara official addon catalog") }.getOrNull()
            ?: return@withLock cached.orEmpty()
        parseCatalog(text, mirrorCdn).also {
            cached = it
            cachedAt = now
        }
    }

    internal data class Entry(
        val remote: RemoteAddon,
        val fullDescription: String,
        val searchText: String,
    )

    @Serializable
    internal data class CapyAddonJson(
        val name: String = "",
        val git: String = "",
        val gitRef: String? = null,
        val owner: String = "",
        val title: String = "",
        val description: String? = null,
        val descriptionZh: String? = null,
        val category: String? = null,
        val recommended: Boolean = false,
        val mirror: CapyMirrorJson? = null,
    )

    @Serializable
    internal data class CapyMirrorJson(
        val url: String = "",
        val commit: String = "",
        val branch: String = "",
        val sha256: String = "",
        val size: Long = 0L,
    )

    companion object {
        const val OFFICIAL_ADDONS_URL = "https://launcher.capycraft.io/api/addons"
        private const val TTL_MS = 6 * 60 * 60 * 1000L

        internal fun parseCatalog(jsonText: String, mirrorCdn: String = TurtleConfig.PRIMARY_CDN): List<Entry> {
            val raw = ProviderJson.decodeFromString<List<CapyAddonJson>>(jsonText)
            val entries = raw.mapNotNull { item -> item.toEntry(mirrorCdn) }
            // Keep official recommended addons first, then mirrored ones, then alphabetical.
            return entries.sortedWith(
                compareByDescending<Entry> { it.remote.downloads >= 10_000L }
                    .thenByDescending { it.remote.downloads }
                    .thenBy { it.remote.name.lowercase() },
            )
        }

        private fun CapyAddonJson.toEntry(mirrorCdn: String): Entry? {
            val displayName = title.ifBlank { name }.trim()
            if (displayName.isEmpty()) return null
            val projectId = extractOwnerRepo(git) ?: if (owner.isNotBlank() && name.isNotBlank()) "$owner/$name" else return null
            val mirrorUrl = mirror?.url?.takeIf { it.isNotBlank() }?.let { TurtleConfig.rewriteCosToCdn(it, mirrorCdn) }
            val fallbackZip = buildGitHubFallbackZip(projectId, gitRef ?: mirror?.branch)
            val downloadUrl = mirrorUrl ?: fallbackZip ?: return null
            val version = mirror?.commit?.takeIf { it.isNotBlank() }?.take(7) ?: gitRef?.takeIf { it.isNotBlank() } ?: "latest"
            val fileId = mirror?.commit?.takeIf { it.isNotBlank() } ?: "${name.ifBlank { projectId }}-$version"
            val zh = descriptionZh?.trim().orEmpty()
            val en = description?.trim().orEmpty()
            val summary = zh.ifBlank { en.lineSequence().firstOrNull { it.isNotBlank() }?.trim().orEmpty() }
            val fullDesc = listOfNotNull(zh.takeIf { it.isNotBlank() }, en.takeIf { it.isNotBlank() }).joinToString("\n\n")
            val cat = mapCategory(category)
            val website = git.trim().removeSuffix(".git").takeIf { it.startsWith("https://") } ?: "https://github.com/$projectId"
            val rankScore = when {
                recommended && mirrorUrl != null -> 10_000L
                recommended -> 9_000L
                mirrorUrl != null -> 5_000L
                else -> 1_000L
            }
            val remote = RemoteAddon(
                provider = ProviderIds.GITHUB,
                projectId = projectId,
                name = displayName,
                summary = summary.take(180),
                author = owner.ifBlank { projectId.substringBefore('/') },
                iconUrl = "https://github.com/${projectId.substringBefore('/')}.png",
                downloads = rankScore,
                latest = mapOf(
                    AddonFlavor.MAIN to RemoteFile(
                        fileId = fileId,
                        version = version,
                        downloadUrl = downloadUrl,
                        dependencies = emptyList(),
                    ),
                ),
                websiteUrl = website,
                categories = setOf(cat),
            )
            val searchText = "${name.lowercase()} ${en.lowercase()} ${zh.lowercase()} ${category?.lowercase().orEmpty()}"
            return Entry(remote = remote, fullDescription = fullDesc, searchText = searchText)
        }

        internal fun extractOwnerRepo(gitUrl: String): String? {
            val clean = gitUrl.trim().removeSuffix("/").removeSuffix(".git")
            val prefix = "https://github.com/"
            if (!clean.startsWith(prefix, ignoreCase = true)) return null
            val parts = clean.substring(prefix.length).split('/').filter { it.isNotBlank() }
            return if (parts.size >= 2) "${parts[0]}/${parts[1]}" else null
        }

        private fun buildGitHubFallbackZip(projectId: String, ref: String?): String? {
            if (!projectId.contains('/')) return null
            val branch = ref?.trim().takeIf { !it.isNullOrBlank() }
            return if (branch != null) {
                "https://codeload.github.com/$projectId/zip/refs/heads/$branch"
            } else {
                "https://codeload.github.com/$projectId/zip/HEAD"
            }
        }

        internal fun mapCategory(raw: String?): AddonCategory = when (raw?.trim()?.lowercase()) {
            "bags" -> AddonCategory.BAGS
            "combat" -> AddonCategory.COMBAT
            "economy" -> AddonCategory.AUCTION
            "maps" -> AddonCategory.MAP
            "professions" -> AddonCategory.PROFESSIONS
            "pvp" -> AddonCategory.PVP
            "questing" -> AddonCategory.QUESTS
            "raiding" -> AddonCategory.RAIDS
            "social" -> AddonCategory.CHAT
            "ui" -> AddonCategory.INTERFACE
            "superwow", "client" -> AddonCategory.LIBRARIES
            else -> AddonCategory.OTHER
        }
    }
}
