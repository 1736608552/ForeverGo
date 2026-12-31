-- Compatibility shim for WoW Classic Era 1.14.2 (Interface 11402).
-- Loaded after Core.lua. Remains completely inert unless the ForeverGo app heartbeat activated ns.app.
-- Every helper only fills missing table entries, so native 16001 APIs are never replaced or wrapped.
local _, ns = ...
if not (ns and ns.app) then return end

local function ensure(name)
	local t = _G[name]
	if type(t) ~= "table" then
		t = {}
		_G[name] = t
	end
	return t
end

local function fill(t, key, fn)
	if t[key] == nil and fn ~= nil then t[key] = fn end
end

local function noop() end

-- C_AddOns (global in 1.14.2)
local addons = ensure("C_AddOns")
fill(addons, "IsAddOnLoaded", _G.IsAddOnLoaded or function() return false end)
fill(addons, "LoadAddOn", _G.LoadAddOn or noop)
fill(addons, "GetAddOnMetadata", _G.GetAddOnMetadata or noop)

-- C_Item (global in 1.14.2)
local item = ensure("C_Item")
fill(item, "GetItemCount", _G.GetItemCount or function() return 0 end)
fill(item, "GetItemIconByID", _G.GetItemIcon or noop)
fill(item, "GetItemInfo", _G.GetItemInfo or noop)
fill(item, "GetItemInfoInstant", _G.GetItemInfoInstant or noop)
fill(item, "GetItemNameByID", _G.GetItemNameByID or function(id)
	return _G.GetItemInfo and (_G.GetItemInfo(id)) or nil
end)
fill(item, "GetItemSpell", _G.GetItemSpell or noop)
fill(item, "IsEquippableItem", _G.IsEquippableItem or function() return false end)
fill(item, "IsHarmfulItem", _G.IsHarmfulItem or function() return false end)
fill(item, "IsUsableItem", _G.IsUsableItem or function() return false end)
fill(item, "PickupItem", _G.PickupItem or noop)
fill(item, "RequestLoadItemDataByID", noop)

-- C_Spell (global in 1.14.2; GetSpellInfo returns multi-values instead of a table)
local spell = ensure("C_Spell")
fill(spell, "GetSpellInfo", function(id)
	if not _G.GetSpellInfo then return nil end
	local name, _, icon, castTime, minRange, maxRange, spellID, originalIcon = _G.GetSpellInfo(id)
	if not name then return nil end
	return {
		name = name,
		iconID = icon,
		castTime = castTime,
		minRange = minRange,
		maxRange = maxRange,
		spellID = spellID or id,
		originalIconID = originalIcon or icon,
	}
end)
fill(spell, "GetSpellName", function(id)
	return _G.GetSpellInfo and (_G.GetSpellInfo(id)) or nil
end)
fill(spell, "GetSpellTexture", _G.GetSpellTexture or function(id)
	if not _G.GetSpellInfo then return nil end
	return select(3, _G.GetSpellInfo(id))
end)
fill(spell, "GetSpellSubtext", _G.GetSpellSubtext or noop)
fill(spell, "GetSpellDescription", _G.GetSpellDescription or noop)
fill(spell, "GetSpellPowerCost", _G.GetSpellPowerCost or noop)
fill(spell, "PickupSpell", _G.PickupSpell or noop)
fill(spell, "IsCurrentSpell", _G.IsCurrentSpell or function() return false end)
fill(spell, "IsAutoRepeatSpell", _G.IsAutoRepeatSpell or function() return false end)
fill(spell, "IsSpellHarmful", _G.IsHarmfulSpell or function() return false end)
fill(spell, "IsSpellUsable", _G.IsUsableSpell or function() return false end)
fill(spell, "RequestLoadSpellData", noop)
fill(spell, "IsSpellDataCached", function() return true end)
fill(spell, "GetBaseSpell", function(id) return id end)
fill(spell, "GetOverrideSpell", function(id) return id end)
fill(spell, "TargetSpellIsEnchanting", function() return false end)
fill(spell, "GetTargetSpellID", noop)

-- C_Container (global in 1.14.2; GetContainerItemInfo returns multi-values instead of a table)
local container = ensure("C_Container")
fill(container, "GetContainerNumSlots", _G.GetContainerNumSlots or function() return 0 end)
fill(container, "GetContainerNumFreeSlots", _G.GetContainerNumFreeSlots or function() return 0, 0 end)
fill(container, "GetContainerItemLink", _G.GetContainerItemLink or noop)
fill(container, "GetContainerItemQuestInfo", _G.GetContainerItemQuestInfo or function() return false end)
fill(container, "PickupContainerItem", _G.PickupContainerItem or noop)
fill(container, "ContainerIDToInventoryID", _G.ContainerIDToInventoryID or noop)
fill(container, "SortBags", _G.SortBags or noop)
fill(container, "GetContainerItemInfo", function(bag, slot)
	if not _G.GetContainerItemInfo then return nil end
	local icon, count, locked, quality, readable, lootable, link, filtered, noValue, itemID, isBound = _G.GetContainerItemInfo(bag, slot)
	if not icon and not link and not itemID then return nil end
	return {
		iconFileID = icon,
		stackCount = count,
		isLocked = locked,
		quality = quality,
		isReadable = readable,
		hasLoot = lootable,
		hyperlink = link,
		isFiltered = filtered,
		hasNoValue = noValue,
		itemID = itemID,
		isBound = isBound,
	}
end)

-- C_PaperDollInfo
local paper = ensure("C_PaperDollInfo")
fill(paper, "GetInventorySlotInfo", _G.GetInventorySlotInfo or noop)
fill(paper, "GetTemporaryEnchantmentInfo", function(slot)
	if not _G.GetWeaponEnchantInfo then return nil end
	local hasMain, mainExp, mainCharges, mainID, hasOff, offExp, offCharges, offID = _G.GetWeaponEnchantInfo()
	if slot == 16 and hasMain then return { expirationTime = mainExp, charges = mainCharges, id = mainID } end
	if slot == 17 and hasOff then return { expirationTime = offExp, charges = offCharges, id = offID } end
	return nil
end)

-- C_QuestLog (watch helpers)
local questLog = ensure("C_QuestLog")
fill(questLog, "AddQuestWatch", _G.AddQuestWatch or noop)
fill(questLog, "RemoveQuestWatch", _G.RemoveQuestWatch or noop)
fill(questLog, "GetNumQuestWatches", _G.GetNumQuestWatches or function() return 0 end)
fill(questLog, "GetQuestWatchType", noop)

-- C_GossipInfo (1.14.2 returns flat multi-values from GetGossipAvailableQuests / GetGossipActiveQuests)
local gossip = ensure("C_GossipInfo")
fill(gossip, "GetAvailableQuests", function()
	if not _G.GetGossipAvailableQuests then return {} end
	local raw = { _G.GetGossipAvailableQuests() }
	local out = {}
	-- Classic 1.14.2 stride: title, level, isTrivial, frequency, isRepeatable, isLegendary, isIgnored
	local i = 1
	while raw[i] ~= nil do
		out[#out + 1] = {
			title = raw[i],
			questLevel = raw[i + 1],
			isTrivial = raw[i + 2],
			frequency = raw[i + 3],
			repeatable = raw[i + 4],
			isLegendary = raw[i + 5],
			isIgnored = raw[i + 6],
			questID = i,
		}
		i = i + 7
	end
	return out
end)
fill(gossip, "GetActiveQuests", function()
	if not _G.GetGossipActiveQuests then return {} end
	local raw = { _G.GetGossipActiveQuests() }
	local out = {}
	-- Classic 1.14.2 stride: title, level, isTrivial, isComplete, isLegendary, isIgnored
	local i = 1
	while raw[i] ~= nil do
		out[#out + 1] = {
			title = raw[i],
			questLevel = raw[i + 1],
			isTrivial = raw[i + 2],
			isComplete = raw[i + 3],
			isLegendary = raw[i + 4],
			isIgnored = raw[i + 5],
			questID = i,
		}
		i = i + 6
	end
	return out
end)
fill(gossip, "SelectAvailableQuest", _G.SelectGossipAvailableQuest or noop)
fill(gossip, "SelectActiveQuest", _G.SelectGossipActiveQuest or noop)

-- C_UnitAuras
local auras = ensure("C_UnitAuras")
fill(auras, "GetPlayerAuraBySpellID", function(targetSpellID)
	if not _G.UnitBuff then return nil end
	for i = 1, 40 do
		local name, icon, count, dispelType, duration, expirationTime, source, isStealable, nameplateShowPersonal, spellId = _G.UnitBuff("player", i)
		if not name then break end
		if spellId == targetSpellID then
			return {
				name = name,
				icon = icon,
				applications = count,
				dispelName = dispelType,
				duration = duration,
				expirationTime = expirationTime,
				sourceUnit = source,
				isStealable = isStealable,
				nameplateShowPersonal = nameplateShowPersonal,
				spellId = spellId,
			}
		end
	end
	return nil
end)

-- C_ActionBar
local actionBar = ensure("C_ActionBar")
fill(actionBar, "PickupAction", _G.PickupAction or noop)
fill(actionBar, "GetMultiCastBarIndex", function() return 1 end)

-- C_UI
local ui = ensure("C_UI")
fill(ui, "Reload", _G.ReloadUI or noop)

-- C_SpellBook
local spellBook = ensure("C_SpellBook")
fill(spellBook, "IsSpellInSpellBook", function(id)
	return _G.IsSpellKnown and _G.IsSpellKnown(id) or false
end)
fill(spellBook, "IsSpellKnownOrInSpellBook", function(id)
	return _G.IsSpellKnown and _G.IsSpellKnown(id) or false
end)

-- Optional 10.0+ namespaces absent in 1.14.2: safe no-op fallbacks prevent runtime errors.
local tooltip = ensure("C_TooltipInfo")
fill(tooltip, "GetBagItem", noop)
fill(tooltip, "GetInventoryItem", noop)

local superTrack = ensure("C_SuperTrack")
fill(superTrack, "GetSuperTrackedQuestID", function() return 0 end)
fill(superTrack, "SetSuperTrackedQuestID", noop)

local tradeSkill = ensure("C_TradeSkillUI")
fill(tradeSkill, "GetBaseProfessionInfo", noop)

local sound = ensure("C_Sound")
fill(sound, "GetSoundScaledVolume", function() return 0 end)

local texture = ensure("C_Texture")
fill(texture, "GetAtlasInfo", noop)

-- Minimal Enum fallbacks missing in 1.14.2 (never overwrites native Enum entries).
local enum = ensure("Enum")
local function ensureEnum(name, values)
	local sub = enum[name]
	if type(sub) ~= "table" then
		sub = {}
		enum[name] = sub
	end
	for k, v in pairs(values) do
		if sub[k] == nil then sub[k] = v end
	end
end
ensureEnum("SpellBookSpellBank", { Player = 0 })
ensureEnum("SpellBookItemType", { Spell = 1 })
ensureEnum("TradeskillRecipeType", { Enchant = 2 })
ensureEnum("PowerType", { Mana = 0 })
