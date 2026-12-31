-- Run from the repo root: lua app/src/test/lua/compat1142_spec.lua
dofile("app/src/test/lua/guard.lua")
local FILE = "app/src/main/assets/wow/addons/ForeverGo/Compat1142.lua"

-- 1. Inert when ns.app is unset: touches no globals at all.
do
	local touched = {}
	local env = setmetatable({}, {
		__index = function(_, k) touched[#touched + 1] = "read " .. tostring(k) end,
		__newindex = function(_, k) touched[#touched + 1] = "wrote " .. tostring(k) end,
	})
	local ns = {}
	assert(loadfile(FILE, "t", env))("ForeverGo", ns)
	assert(#touched == 0, "inert Compat1142 touched: " .. table.concat(touched, ", "))
end

-- 2. Classic Era 1.14.2 environment: missing C_* namespaces fall back to classic globals.
do
	local env
	local globals = {
		type = type,
		select = select,
		pairs = pairs,
		IsAddOnLoaded = function(n) return n == "Foo" end,
		GetItemCount = function(id) return id == 123 and 5 or 0 end,
		GetItemIcon = function(id) return 900 + id end,
		GetSpellInfo = function(id)
			if id == 133 then return "Fireball", "Rank 1", 135812, 1500, 0, 35, 133, 135812 end
		end,
		IsUsableSpell = function(id) return id == 133 end,
		GetContainerItemInfo = function(bag, slot)
			if bag == 0 and slot == 1 then return 134400, 3, false, 2, false, false, "|Hitem:123|h", false, false, 123, true end
		end,
		GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
		UnitBuff = function(_, i)
			if i == 1 then return "Well Fed", 136000, 1, nil, 900, 1000, "player", false, false, 19705 end
		end,
		ReloadUI = function() return "reloaded" end,
		IsSpellKnown = function(id) return id == 133 end,
		GetGossipAvailableQuests = function() return "Wolf Hunt", 5, false, 1, false, false, false end,
		GetGossipActiveQuests = function() return "Lost Crate", 4, false, true, false, false end,
	}
	env = setmetatable(globals, { __index = function() return nil end })
	env._G = env
	assert(loadfile(FILE, "t", env))("ForeverGo", { app = { v = 4 } })

	assert(env.C_AddOns.IsAddOnLoaded("Foo") == true)
	assert(env.C_Item.GetItemCount(123) == 5)
	assert(env.C_Item.GetItemIconByID(7) == 907)
	assert(env.C_Spell.GetSpellName(133) == "Fireball")
	local si = env.C_Spell.GetSpellInfo(133)
	assert(si.name == "Fireball" and si.iconID == 135812 and si.spellID == 133)
	assert(env.C_Spell.IsSpellUsable(133) == true)
	local ci = env.C_Container.GetContainerItemInfo(0, 1)
	assert(ci.iconFileID == 134400 and ci.stackCount == 3 and ci.itemID == 123 and ci.isBound == true)
	assert(env.C_Container.GetContainerNumSlots(0) == 16)
	local aura = env.C_UnitAuras.GetPlayerAuraBySpellID(19705)
	assert(aura and aura.name == "Well Fed" and aura.spellId == 19705)
	assert(env.C_UnitAuras.GetPlayerAuraBySpellID(99999) == nil)
	assert(env.C_UI.Reload() == "reloaded")
	assert(env.C_SpellBook.IsSpellInSpellBook(133) == true)
	assert(env.C_SuperTrack.GetSuperTrackedQuestID() == 0)
	assert(env.C_TooltipInfo.GetBagItem(0, 1) == nil)
	local avail = env.C_GossipInfo.GetAvailableQuests()
	assert(#avail == 1 and avail[1].title == "Wolf Hunt" and avail[1].questLevel == 5)
	local active = env.C_GossipInfo.GetActiveQuests()
	assert(#active == 1 and active[1].title == "Lost Crate" and active[1].isComplete == true)
	assert(env.Enum.SpellBookSpellBank.Player == 0)
	assert(env.Enum.SpellBookItemType.Spell == 1)
	assert(env.Enum.TradeskillRecipeType.Enchant == 2)
	assert(env.C_Sound.GetSoundScaledVolume(1) == 0)
	assert(env.C_Texture.GetAtlasInfo("foo") == nil)
end

-- 3. Native 16001 environment: existing functions are never overwritten.
do
	local nativeGetItemCount = function() return 42 end
	local env = {
		type = type,
		select = select,
		pairs = pairs,
		C_Item = { GetItemCount = nativeGetItemCount },
	}
	env._G = env
	assert(loadfile(FILE, "t", env))("ForeverGo", { app = { v = 4 } })
	assert(env.C_Item.GetItemCount == nativeGetItemCount, "native C_Item.GetItemCount must stay untouched")
	assert(env.C_Item.GetItemCount(1) == 42)
end

print("compat1142_spec ok")
