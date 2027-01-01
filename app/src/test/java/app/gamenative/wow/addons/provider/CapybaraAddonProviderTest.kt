package app.gamenative.wow.addons.provider

import app.gamenative.wow.addons.AddonCategory
import app.gamenative.wow.addons.AddonFlavor
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CapybaraAddonProviderTest {

    @Test
    fun parsesOfficialAddonsAndRewritesCosMirror() {
        val sample = """
            [
              {
                "name": "Accountant",
                "git": "https://github.com/The-Kludge-Bureau/Accountant.git",
                "owner": "The-Kludge-Bureau",
                "title": "Accountant",
                "description": "tracks your incoming / outgoing cash",
                "descriptionZh": "记录你的金币收入和支出。",
                "category": "Economy",
                "recommended": false,
                "mirror": {
                  "url": "https://shuitun-1358354172.cos.ap-shanghai.myqcloud.com/launcher/addons/vanilla/github.com/The-Kludge-Bureau/Accountant/9078a7cd.zip",
                  "commit": "9078a7cd0f30b328aa939cb63c636c818c4af204",
                  "branch": "main",
                  "sha256": "5650dcccc1a1be9e37c420db0a3d6bfdc699e12b979882e0795d29812af7ba36",
                  "size": 86477
                }
              },
              {
                "name": "_LazyPig",
                "git": "https://github.com/thezephyrsong/_LazyPig.git",
                "owner": "thezephyrsong",
                "title": "_LazyPig",
                "description": "Auto dismount",
                "descriptionZh": "自动下坐骑",
                "category": "UI",
                "recommended": true,
                "mirror": {
                  "url": "https://shuitun-1358354172.cos.ap-shanghai.myqcloud.com/launcher/addons/vanilla/github.com/thezephyrsong/_LazyPig/ee15ba71.zip",
                  "commit": "ee15ba71a9afdf5c8c74904ec07778b9f03d2a7a",
                  "branch": "master",
                  "sha256": "26efc63e3c66e2746af9f01f09b5363fc627b5ce16f8d658a7cb5edb0b0ed443",
                  "size": 28860
                }
              }
            ]
        """.trimIndent()

        val entries = CapybaraAddonProvider.parseCatalog(sample)
        assertEquals(2, entries.size)
        // Recommended addon sorts first
        val first = entries[0].remote
        assertEquals("_LazyPig", first.name)
        assertEquals("thezephyrsong/_LazyPig", first.projectId)
        assertEquals("自动下坐骑", first.summary)
        assertTrue(first.categories.contains(AddonCategory.INTERFACE))
        val dl = first.latest[AddonFlavor.MAIN]!!.downloadUrl
        assertEquals(
            "https://shuitun.huaijiufu.com/launcher/addons/vanilla/github.com/thezephyrsong/_LazyPig/ee15ba71.zip",
            dl,
        )
        assertEquals(AddonCategory.AUCTION, entries[1].remote.categories.single())
        assertEquals("ee15ba7", first.latest[AddonFlavor.MAIN]!!.version)
    }

    @Test
    fun extractsOwnerRepoAndMapsCategories() {
        assertEquals("shagu/pfQuest", CapybaraAddonProvider.extractOwnerRepo("https://github.com/shagu/pfQuest.git"))
        assertEquals("shagu/pfUI", CapybaraAddonProvider.extractOwnerRepo("https://github.com/shagu/pfUI/"))
        assertEquals(AddonCategory.QUESTS, CapybaraAddonProvider.mapCategory("Questing"))
        assertEquals(AddonCategory.RAIDS, CapybaraAddonProvider.mapCategory("Raiding"))
        assertEquals(AddonCategory.BAGS, CapybaraAddonProvider.mapCategory("Bags"))
        assertEquals(AddonCategory.LIBRARIES, CapybaraAddonProvider.mapCategory("SuperWoW"))
    }
}
