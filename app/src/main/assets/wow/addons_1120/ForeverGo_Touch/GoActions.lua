local ns = ForeverGoUI
if not (ns and ns.app) then return end
-- The Go actions: Forever Controller Tweaks' picker actions (its Actions.lua GAME list), same names, icons and behaviour
-- (the camera zooms are ours: a tap is one step, where FCT's keep moving while held), each behind a per-character macro "FG:<short>" so it can sit on the Spellwheel or a quick button like any
-- macro. The macro is made when the action is placed (EnsureMacro), never all up front: the character cap is 30.
-- Macros only use secure slash commands or /click of the game's own buttons or ours, never /run (taint). Our buttons
-- below: a button a macro clicks never runs macro text itself (the game drops that /click). Left out: every press-and-hold
-- action (Jump, Interact, Back, Inspect, Look behind); Auto-run (a key binding only); Buy a full stack
-- (the merchant item under the gamepad cursor: touch has none); Peek map (FCT is removing it). CreateMacro, EditMacro and PickupMacro, and our buttons' attributes, run out of combat only.

local PREFIX, ICONS = "FG:", [[Interface\Icons\]]
local POLL = 0.2
local CLICK = { up = "/click %s", both = "/click %s LeftButton 1\n/click %s LeftButton" }

-- FCT's order. { group, short (FG:<short> stays <= 16 chars), label, icon, text = macro body | button = what it clicks
-- (offered only when that button exists), press = "both" (an action button: down and up) }.
local CATALOG = {
	{ "移动动作", "Sit", "坐下", "Spell_Nature_Sleep", text = "/sit" },
	{ "移动动作", "Stand", "站起", "Ability_Warrior_Charge", text = "/stand" },

	{ "目标选择", "Enemy", "选中最近敌人", "Ability_Hunter_SniperShot", text = "/targetenemy" },
	{ "目标选择", "Friend", "选中最近友方", "Spell_Holy_FlashHeal", text = "/targetfriend" },
	{ "目标选择", "Self", "选中自己", "Spell_Holy_InnerFire", text = "/target player" },
	{ "目标选择", "Party1", "选中小队成员 1", "Spell_Holy_PrayerOfHealing02", text = "/target party1" },
	{ "目标选择", "Party2", "选中小队成员 2", "Spell_Holy_PrayerOfHealing02", text = "/target party2" },
	{ "目标选择", "Party3", "选中小队成员 3", "Spell_Holy_PrayerOfHealing02", text = "/target party3" },
	{ "目标选择", "Party4", "选中小队成员 4", "Spell_Holy_PrayerOfHealing02", text = "/target party4" },
	{ "目标选择", "Focus", "设为焦点", "Ability_Hunter_SniperShot", text = "/focus" },
	{ "目标选择", "TargetFocus", "选中焦点", "Ability_Hunter_SniperShot", text = "/target focus" },
	{ "目标选择", "Assist", "协助攻击目标", "Ability_Warrior_BattleShout", text = "/assist" },
	{ "目标选择", "ClearTarget", "清除目标", "Spell_ChargeNegative", text = "/cleartarget" },
	{ "目标选择", "Ping", "Ping 标记", "Ability_Hunter_Pathfinding", text = "/ping" },
	{ "目标选择", "MarkNext", "依次换标记（骷髅、叉、方块…清除）", "INV_Misc_Gem_Variety_01", button = "ForeverGoMarkNext" },

	{ "战斗动作", "Attack", "开始攻击", "Ability_SteelMelee", text = "/startattack" },
	{ "战斗动作", "StopAttack", "停止攻击", "Spell_ChargeNegative", text = "/stopattack" },
	{ "战斗动作", "StopCast", "打断施法", "Spell_Frost_Stun", text = "/stopcasting" },
	{ "战斗动作", "Cancel", "取消（打断施法/地面目标/当前目标）", "Spell_Frost_Stun", text = "/stopcasting\n/stopspelltarget\n/cleartarget" },
	{ "战斗动作", "HealPotion", "最佳治疗药水", "INV_Potion_54", button = "ForeverGoHealPotion" },
	{ "战斗动作", "ManaPotion", "最佳法力药水", "INV_Potion_76", button = "ForeverGoManaPotion" },
	{ "战斗动作", "Bandage", "最佳绷带", "INV_Misc_Bandage_15", button = "ForeverGoBandage" },
	{ "战斗动作", "Grenade", "最佳手雷/炸弹", "INV_Misc_Bomb_08", button = "ForeverGoGrenade" },
	{ "战斗动作", "PetAttack", "宠物攻击", "Ability_GhoulFrenzy", text = "/petattack" },
	{ "战斗动作", "PetFollow", "宠物跟随", "Ability_Tracking", text = "/petfollow" },
	{ "战斗动作", "PetStay", "宠物停留", "Spell_Nature_TimeStop", text = "/petstay" },
	{ "战斗动作", "PetPassive", "宠物被动", "Ability_Seal", text = "/petpassive" },
	{ "战斗动作", "PetDefend", "宠物防御", "Ability_Defend", text = "/petdefensive" },
	{ "战斗动作", "PetAggro", "宠物主动", "Ability_Racial_BloodRage", text = "/petaggressive" },
	{ "战斗动作", "PetAssist", "宠物协助", "Ability_Hunter_Pet_Assist", text = "/petassist" },
	{ "战斗动作", "ExtraAction", "额外动作按钮", "Spell_Nature_WispSplode", button = "ExtraActionButton1", press = "both" },

	{ "窗口", "Bags", "背包", "INV_Misc_Bag_08", button = "MainMenuBarBackpackButton" },
	{ "窗口", "Character", "角色", "INV_Chest_Cloth_17", button = "CharacterMicroButton" },
	{ "窗口", "Spellbook", "法术书", "INV_Misc_Book_09", button = "SpellbookMicroButton" },
	{ "窗口", "Talents", "天赋", "Ability_Marksmanship", button = "TalentMicroButton" },
	{ "窗口", "Professions", "专业技能", "Trade_Engineering", button = "ProfessionMicroButton" },
	{ "窗口", "QuestLog", "地图与任务日志", "INV_Misc_Map_01", button = "QuestLogMicroButton" },
	{ "窗口", "GroupFinder", "组队查找", "INV_Misc_GroupNeedMore", button = "LFDMicroButton" },
	{ "窗口", "Collections", "收藏", "Ability_Mount_RidingHorse", button = "CollectionsMicroButton" },
	{ "窗口", "Guild", "公会与社区", "INV_Shirt_GuildTabard_01", button = "GuildMicroButton" },
	{ "窗口", "Journal", "冒险指南", "INV_Misc_Book_11", button = "EJMicroButton" },
	{ "窗口", "Calendar", "日历", "INV_Misc_Note_01", button = "GameTimeFrame" },
	{ "窗口", "Shop", "商城", "INV_Misc_Coin_01", button = "StoreMicroButton" },
	{ "窗口", "GameMenu", "游戏菜单", "INV_Misc_Gear_01", button = "ForeverGoGameMenu" },

	{ "杂项", "RandomMount", "随机偏好坐骑", "Ability_Mount_WhiteTiger", button = "ForeverGoRandomMount" },
	{ "杂项", "Dismount", "下坐骑", "Ability_Mount_RidingHorse", text = "/dismount" },
	{ "杂项", "LeaveVehicle", "离开载具", "Spell_ChargeNegative", text = "/leavevehicle" },
	{ "杂项", "Wave", "挥手", "Spell_Holy_Heal", text = "/wave" },
	{ "杂项", "Thank", "感谢", "Spell_Holy_Heal", text = "/thank" },
	{ "杂项", "Cheer", "欢呼", "Spell_Holy_Heal", text = "/cheer" },
	{ "杂项", "Dance", "跳舞", "Spell_Holy_Heal", text = "/dance" },
	{ "杂项", "Bow", "鞠躬", "Spell_Holy_Heal", text = "/bow" },
	{ "杂项", "Hello", "打招呼", "Spell_Holy_Heal", text = "/hello" },
	{ "杂项", "FPS", "显示/隐藏帧数", "INV_Misc_PocketWatch_01", button = "ForeverGoToggleFPS" },
	{ "杂项", "SortBags", "整理背包", "INV_Misc_Bag_10", button = "ForeverGoSortBags" },
	{ "杂项", "EatDrink", "进食与饮水", "INV_Misc_Food_15", button = "ForeverGoEatDrink", text = "/click ForeverGoEatDrink\n/click ForeverGoEatDrink2" },
	{ "杂项", "QuestItem", "任务物品", "INV_Misc_Bag_07", button = "ForeverGoQuestItem" },
	{ "杂项", "TrackQuest", "追踪最近任务", "INV_Misc_Map_01", button = "ForeverGoTrackQuest" },
	{ "杂项", "ReadyCheck", "团队就位确认", "INV_Misc_Note_01", text = "/readycheck" },
	{ "杂项", "Pull", "开怪倒计时（5 秒）", "INV_Misc_PocketWatch_02", text = "/countdown 5" },
	{ "杂项", "MinimapZoom", "小地图缩放", "INV_Misc_Spyglass_03", button = "ForeverGoMinimapZoom" },
	{ "杂项", "ZoomIn", "镜头拉近", "Ability_Hunter_EagleEye", button = "ForeverGoZoomIn" },
	{ "杂项", "ZoomOut", "镜头拉远", "INV_Misc_Spyglass_02", button = "ForeverGoZoomOut" },
}
for i = 0, 8 do
	CATALOG[_fg_len(CATALOG) + 1] = { "目标选择", i == 0 and "MarkClear" or "Mark" .. i, i == 0 and "清除团队标记" or "团队标记 " .. i, "INV_Misc_Gem_Variety_01", text = "/tm " .. i }
end

local api = {}
ns.GoActions = api
api.CATALOG, api.PREFIX = CATALOG, PREFIX

function api.MacroName(short) return string.sub((PREFIX .. short), 1, 16) end

-- CreateMacro takes a file ID or a bare icon name, not a texture path: the path's file ID, else the name after Icons\.
local function macroIcon(icon)
	if type(icon) ~= "string" then return icon end

	local id = GetFileIDFromPath and GetFileIDFromPath(icon)
	return id or (string.gsub(icon, "^[Ii]nterface\\[Ii]cons\\", ""))
end

-- Creates or refreshes the macro behind an entry: a character macro, or an account one when the character slots are full
-- (the FG: prefix keeps either out of the book's Macros tab). Out of combat only; nil when both are full, with the engine's
-- reason in chat.
function api.EnsureMacro(entry, icon)
	if InCombatLockdown() or not (GetMacroIndexByName and CreateMacro) then
		if ns.debugOn then ns.Debug("button", "macro " .. entry[1] .. " not made: in combat or no macro API", "W", true) end
		return nil
	end

	local name, body, tex = api.MacroName(entry[1]), entry[3], macroIcon(icon)
	local index = GetMacroIndexByName(name)
	if index and index > 0 then
		if EditMacro then pcall(EditMacro, index, name, tex, body) end
		return name
	end

	local ok, made = pcall(CreateMacro, name, tex, body, true)
	if not (ok and made) then ok, made = pcall(CreateMacro, name, tex, body, false) end
	if ok and made then return name end

	if ns.debugOn then ns.Debug("button", "macro " .. entry[1] .. " not made: " .. ns.DiagText(made), "W") end
	ns.Print("No free character macro slot for " .. entry[2] .. "." .. (ok and "" or " (" .. tostring(made) .. ")"))
	return nil
end

function api.Pickup(entry, icon)
	local name = api.EnsureMacro(entry, icon)
	if name and PickupMacro then PickupMacro(name) end

	return name
end

-- A Game menu macro made by 0.5.2 or earlier clicks MainMenuMicroButton, which ignores it (Buttons.lua, ForeverGoGameMenu).
-- Only that exact body: one the player edited is theirs.
local function mendGameMenu()
	local index = GetMacroIndexByName and GetMacroIndexByName(api.MacroName("GameMenu")) or 0
	if index == 0 or string.match((select(3, GetMacroInfo(index)) or ""), "^(.-)%s*$") ~= "/click MainMenuMicroButton" then return end

	EditMacro(index, nil, nil, "/click ForeverGoGameMenu")
end
for _, event in ipairs({ "UPDATE_MACROS", "PLAYER_ENTERING_WORLD" }) do local _, event = _, event;
	ns.Listen(event, function() ns.AfterCombat("goactions:gamemenu", mendGameMenu) end)
end

-- The macro body: its text, else a /click of its button while that button exists (nil: not offered).
local function bodyOf(row)
	if row.text then return row.text end

	local name = row.button
	return name and _G[name] and string.format(CLICK[row.press or "up"], name, name)
end

-- Every offered entry flattened for a list: { name = label, icon = file path, entry = { short, label, body }, group }.
function api.List()
	local list = {}
	for _, row in ipairs(CATALOG) do
		local body = bodyOf(row)
		if body then list[_fg_len(list) + 1] = { name = row[3], icon = ICONS .. row[4], entry = { row[2], row[3], body }, group = row[1] } end
	end

	return list
end

-- Our buttons --------------------------------------------------------------------------------------------------------------
-- Ported from FCT (TweaksActions.lua, TweaksGear.lua), renamed ForeverGo*. Plain buttons touch nothing protected; the secure
-- ones get their attributes out of combat only.

local T = {
	NO_HEAL = "Best healing potion: no healing potion in your bags for your level.",
	NO_MANA = "Best mana potion: no mana potion in your bags for your level.",
	NO_GRENADE = "Best grenade: no grenade in your bags for your level.",
	NO_BANDAGE = "Best bandage: no bandage in your bags for your level.",
	NO_FOOD = "Eat & drink: no food or drink in your bags.", NO_QUEST_ITEM = "Quest item: none of your quests has an item to use.",
	NO_QUEST = "Track nearest quest: no quest with a place on the map.", TRACKING = "Tracking: %s",
	NO_MOUNT = "Random favorite mount: you have no mounts.",
}
api.T = T

local function call(fn, ...)
	if not fn then return end

	local ok, a, b, c, d, e, f, g = pcall(fn, unpack(arg or {}))
	if ok then return a, b, c, d, e, f, g end
end
local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function shown(v)
	if secret(v) or type(v) ~= "string" or v == "" then return nil end
	return v
end
local function plain(name, onClick)
	local button = CreateFrame("Button", name, UIParent)
	button:RegisterForClicks("AnyUp")
	button:SetScript("OnClick", onClick)
	return button
end

-- Toggle FPS (a display only) and Sort bags.
plain("ForeverGoToggleFPS", function()
	if FramerateFrame and FramerateFrame.Toggle then return FramerateFrame:Toggle() end
	if ToggleFramerate then ToggleFramerate() end
end)
plain("ForeverGoSortBags", function()
	if InCombatLockdown() or not (C_Container and C_Container.SortBags) then return end
	if PlaySound and SOUNDKIT and SOUNDKIT.UI_BAG_SORTING_01 then PlaySound(SOUNDKIT.UI_BAG_SORTING_01) end
	C_Container.SortBags()
end)

-- Camera zoom: a fifth of the farthest distance the player's game allows, so five taps go all the way at any setting. That
-- distance is the setting times 15 yards. The game stops at both ends itself, as for the mouse wheel. Not protected: in combat too.
local FARTHEST, YARDS_PER_FACTOR, ZOOM_TAPS = "cameraDistanceMaxZoomFactor", 15, 5
local function zoomStep() return (tonumber(call(GetCVar, FARTHEST)) or 2) * YARDS_PER_FACTOR / ZOOM_TAPS end
plain("ForeverGoZoomIn", function() call(CameraZoomIn, zoomStep()) end)
plain("ForeverGoZoomOut", function() call(CameraZoomOut, zoomStep()) end)

-- Random favorite mount; while mounted it dismounts, as the journal's own. A usable favorite, else any usable mount, else one that
-- isn't usable, so the game says why. Our own pick: the journal's (SummonByID(0)) is hidden on WoW Forever and unproven there.
if C_MountJournal and C_MountJournal.SummonByID then
	plain("ForeverGoRandomMount", function()
		local journal, best, pool = C_MountJournal, 0, {}
		if IsMounted() then return journal.Dismiss() end

		for _, id in ipairs(journal.GetMountIDs() or {}) do
			local _, _, _, _, usable, _, favorite, _, _, hidden, collected = journal.GetMountInfoByID(id)
			local rank = (usable and 2 or 0) + (favorite and 1 or 0)
			if collected and not hidden then
				if rank > best then best, pool = rank, {} end
				if rank == best then pool[_fg_len(pool) + 1] = id end
			end
		end
		if _fg_len(pool) == 0 then return ns.Print(T.NO_MOUNT) end

		journal.SummonByID(pool[math.random(_fg_len(pool))])
	end)
end

-- Track nearest quest: the nearest by distance, again for the next nearest.
local function nearest()
	local Q, list = C_QuestLog, {}
	if not Q then return list end

	for i = 1, call(Q.GetNumQuestLogEntries) or 0 do
		local info = call(Q.GetInfo, i)
		local distance = info and not info.isHeader and info.questID and call(Q.GetDistanceSqToQuest, info.questID)
		if distance and not secret(distance) then list[_fg_len(list) + 1] = { id = info.questID, title = info.title, distance = distance } end
	end
	table.sort(list, function(a, b) return a.distance < b.distance end)
	return list
end
api.Nearest = nearest
plain("ForeverGoTrackQuest", function()
	local list = nearest()
	if not (list[1] and C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID) then return ns.Print(T.NO_QUEST) end

	local current, pick = call(C_SuperTrack.GetSuperTrackedQuestID), list[1]
	for i, quest in ipairs(list) do
		if quest.id == current then pick = list[math.mod(i, _fg_len(list)) + 1] end
	end
	C_SuperTrack.SetSuperTrackedQuestID(pick.id)
	ns.Print(string.format(T.TRACKING, tostring(pick.title)))
end)

-- A secure button the macro's /click (a release) presses: it acts on the release whatever ActionButtonUseKeyDown says.
local function secureButton(name, kind)
	local button = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	button:SetAttribute("type", kind)
	button:SetAttribute("useOnKeyDown", false)
	button:RegisterForClicks("AnyUp", "AnyDown")
	return button
end

-- Mark next: the snippet steps the mark on each release before the button sets it, skull down to star, then 0 (cleared);
-- in combat too. Back to skull after combat and when the group changes.
local MARK_SNIPPET = [[
	if down then return end
	local i = self:GetAttribute("fg-next") or 1
	self:SetAttribute("marker", (9 - i) % 9)
	self:SetAttribute("fg-next", i % 9 + 1)
]]
local mark = secureButton("ForeverGoMarkNext", "raidtarget")
mark:SetAttribute("action", "set")
mark:SetAttribute("unit", "target")
mark:SetAttribute("fg-next", 1)
mark:SetAttribute("marker", 8)
CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate"):WrapScript(mark, "OnClick", MARK_SNIPPET)
local function markFromSkull() if not InCombatLockdown() then mark:SetAttribute("fg-next", 1) end end
ns.Listen("PLAYER_REGEN_ENABLED", markFromSkull)
ns.Listen("GROUP_ROSTER_UPDATE", markFromSkull)

-- Minimap zoom: the minimap's own zoom-in button until fully in, then zoom-out, and back (read out of combat).
local zoom = secureButton("ForeverGoMinimapZoom", "click")
local zoomingIn = true
-- _fg_112_minimap_zoom
zoom:SetScript("PreClick", function(self, _, down)
	if down or InCombatLockdown() then return end
	local zIn = (Minimap and Minimap.ZoomIn) or _G.MinimapZoomIn
	local zOut = (Minimap and Minimap.ZoomOut) or _G.MinimapZoomOut
	if not zIn or not zOut then return end
	local level, levels = call(Minimap.GetZoom, Minimap), call(Minimap.GetZoomLevels, Minimap)
	if level and levels then
		if level >= levels - 1 then zoomingIn = false elseif level <= 0 then zoomingIn = true end
	else
		zoomingIn = not zoomingIn
	end
	self:SetAttribute("clickbutton", zoomingIn and zIn or zOut)
end)
ns.Listen("PLAYER_ENTERING_WORLD", function()
	if not InCombatLockdown() then local zIn = (Minimap and Minimap.ZoomIn) or _G.MinimapZoomIn; if zIn and not zoom:GetAttribute("clickbutton") then zoom:SetAttribute("clickbutton", zIn) end end
end)

-- Best items: secure item buttons holding the best bag item of each kind, written out of combat (usable in combat with
-- what was written before it). Best: the highest required level the character meets, then the higher item level.
-- A potion or food kind is which pool the use spell restores (aura stats, else the description's HEALTH / MANA words).
-- A grenade is a harmful item in an explosive subclass. Names are never read: they are localised.
local ITEM_CLASS = Enum and Enum.ItemClass or {}
local SUB = Enum and Enum.ItemConsumableSubclass or {}
local CONSUMABLE, TRADE_GOODS = ITEM_CLASS.Consumable or 0, ITEM_CLASS.Tradegoods or 7
local POTION, BANDAGE, FOOD_DRINK = SUB.Potion or 1, SUB.Bandage or 7, SUB.Fooddrink or 5
local MANA = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
local EXPLOSIVE = { [CONSUMABLE] = { [SUB.Generic or 0] = true, [SUB.Device or 14] = true }, [TRADE_GOODS] = { [2] = true } }

local function nudge(spellID)
	local fn = C_Spell and C_Spell.IsSpellDataCached
	if not (spellID and fn) then return end

	local ready = call(fn, spellID)
	if secret(ready) or ready ~= false then return end

	call(C_Spell.RequestLoadSpellData, spellID)
end

-- ponytail: a direct heal or energize reports no aura, so the description is matched to the client's HEALTH and MANA.
-- A locale that inflects those words ("здоровья" vs "Здоровье") misses until the aura reports the pool.
local function described(spellID)
	local get = C_Spell and C_Spell.GetSpellDescription
	local text = get and call(get, spellID)
	text = shown(text)
	if not text then return false, false end

	text = string.lower(text)
	local health, mana = shown(_G.HEALTH), shown(_G.MANA)
	local heals = health and string.find(text, string.lower(health), 1, true) ~= nil
	local restores = mana and string.find(text, string.lower(mana), 1, true) ~= nil
	return heals == true, restores == true
end

local function pools(spellID)
	if not spellID then return false, false end

	nudge(spellID)
	local health, powers
	local get = C_Spell and C_Spell.GetAuraStatChanges
	if get then health, powers = call(get, spellID) end

	local heal = type(health) == "number" and not secret(health) and health > 0
	local mana = false
	if type(powers) == "table" and not secret(powers) then
		for _, change in ipairs(powers) do
			local powerType, amount
			if not secret(change) then powerType, amount = change.powerType, change.amount end
			if not secret(powerType) and not secret(amount) and powerType == MANA and type(amount) == "number" and amount > 0 then mana = true end
		end
	end
	if heal or mana then return heal == true, mana end

	return described(spellID)
end

local function harmful(id, spellID)
	local itemFn = C_Item and C_Item.IsHarmfulItem
	if itemFn and id then
		local flag = call(itemFn, id)
		if not secret(flag) and flag ~= nil then return flag == true end
	end
	local spellFn = C_Spell and C_Spell.IsSpellHarmful
	if not (spellFn and spellID) then return false end

	local flag = call(spellFn, spellID)
	return not secret(flag) and flag == true
end

local function ofSubclass(item, sub) return item.classID == CONSUMABLE and item.subClassID == sub end
local KINDS = {
	heal = function(item) return ofSubclass(item, POTION) and item.heal end,
	mana = function(item) return ofSubclass(item, POTION) and item.mana end,
	food = function(item) return ofSubclass(item, FOOD_DRINK) and item.heal end,
	drink = function(item) return ofSubclass(item, FOOD_DRINK) and item.mana end,
	bandage = function(item) return ofSubclass(item, BANDAGE) end,
	grenade = function(item)
		local filed = EXPLOSIVE[item.classID]
		return filed and filed[item.subClassID] and item.harm or false
	end,
}
api.KINDS = KINDS

-- The best bag item of each kind: { kind = { id, min, ilvl } }. An item not loaded yet (no name) is asked for; its arrival
-- rescans (GET_ITEM_INFO_RECEIVED).
local loading = {}
function api.Best()
	local best, level = {}, call(UnitLevel, "player") or 0
	loading = {}
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, call(C_Container.GetContainerNumSlots, bag) or 0 do
			local info = call(C_Container.GetContainerItemInfo, bag, slot)
			local id = info and info.itemID
			local _, _, _, _, _, classID, subClassID = call(C_Item.GetItemInfoInstant, id)
			local name, _, _, ilvl, minLevel = call(C_Item.GetItemInfo, id)
			local _, spellID = call(C_Item.GetItemSpell, id)
			if secret(spellID) then spellID = nil end
			if id and not secret(name) and name == nil then
				loading[id] = true
				call(C_Item.RequestLoadItemDataByID, id)
			end
			local heal, mana = pools(spellID)
			if not heal and not mana and _G._fg_itemPools then local fh, fm = _G._fg_itemPools(id); heal, mana = fh, fm end
			local item = { id = id, classID = classID, subClassID = subClassID, heal = heal, mana = mana, harm = harmful(id, spellID) }
			minLevel, ilvl = minLevel or 0, ilvl or 0
			for kind, fits in pairs(KINDS) do
				local held = best[kind]
				if id and fits(item) and minLevel <= level and (not held or minLevel > held.min or minLevel == held.min and ilvl > held.ilvl) then
					best[kind] = { id = id, min = minLevel, ilvl = ilvl }
				end
			end
		end
	end

	return best
end

-- button.item: "item:<id>", "" for none. Written only out of combat and only when it changes.
local function setItem(button, id)
	local item = id and "item:" .. id or ""
	if InCombatLockdown() or button.item == item then return end

	button.item = item
	button:SetAttribute("item", id and item or nil)
end

local items = {
	heal = secureButton("ForeverGoHealPotion", "item"), mana = secureButton("ForeverGoManaPotion", "item"),
	grenade = secureButton("ForeverGoGrenade", "item"), bandage = secureButton("ForeverGoBandage", "item"),
}
local eat, drink = secureButton("ForeverGoEatDrink", "item"), secureButton("ForeverGoEatDrink2", "item")
local questItem = secureButton("ForeverGoQuestItem", "item")
api.items, api.eat, api.drink, api.questItem = items, eat, drink, questItem
-- A bandage goes on a friendly target, else on yourself.
if RegisterAttributeDriver then RegisterAttributeDriver(items.bandage, "unit", "[help]target;player") end

local function usesMana()
	local kind = call(UnitPowerType, "player")
	return not secret(kind) and kind == MANA or select(2, UnitClass("player")) == "DRUID"
end

function api.RefreshItems()
	local best = api.Best()
	for kind, button in pairs(items) do setItem(button, best[kind] and best[kind].id) end
	local food, water = best.food, best.drink
	setItem(eat, food and food.id)
	setItem(drink, water and usesMana() and not (food and food.id == water.id) and water.id or nil)
end

-- Quest item: the super-tracked quest's item, else the nearest quest's that has one.
local function itemOf(logIndex)
	local link = logIndex and call(GetQuestLogSpecialItemInfo, logIndex)
	return type(link) == "string" and not secret(link) and tonumber(string.match(link, "item:(%d+)")) or nil
end

function api.QuestItemID()
	local Q = C_QuestLog
	if not Q then return nil end

	local tracked = C_SuperTrack and call(C_SuperTrack.GetSuperTrackedQuestID)
	local id = tracked and itemOf(call(Q.GetLogIndexForQuestID, tracked))
	if id then return id end

	local best, bestDistance
	for i = 1, call(Q.GetNumQuestLogEntries) or 0 do
		local info = call(Q.GetInfo, i)
		local item = info and not info.isHeader and itemOf(i)
		if item then
			local distance = call(Q.GetDistanceSqToQuest, info.questID) or math.huge
			if secret(distance) then distance = math.huge end
			if not bestDistance or distance < bestDistance then best, bestDistance = item, distance end
		end
	end

	return best
end

function api.RefreshQuestItem() setItem(questItem, api.QuestItemID()) end

-- A press out of combat rescans first (the PreClick runs before the item is used), then says so when there is none.
local NONE = { heal = T.NO_HEAL, mana = T.NO_MANA, grenade = T.NO_GRENADE, bandage = T.NO_BANDAGE }
for kind, button in pairs(items) do local kind, button = kind, button;
	button:SetScript("PreClick", function(self, _, down)
		if down or InCombatLockdown() then return end

		api.RefreshItems()
		if self.item == "" then ns.Print(NONE[kind]) end
	end)
end
eat:SetScript("PreClick", function(_, _, down)
	if down or InCombatLockdown() then return end

	api.RefreshItems()
	if eat.item == "" and drink.item == "" then ns.Print(T.NO_FOOD) end
end)
questItem:SetScript("PreClick", function(self, _, down)
	if down or InCombatLockdown() then return end

	api.RefreshQuestItem()
	if self.item == "" then ns.Print(T.NO_QUEST_ITEM) end
end)

-- Bags are scanned only while one of these actions has its macro (it was placed somewhere); a burst of events runs once,
-- on the next frame, and a change in combat waits for its end.
local CONSUMABLES = { "HealPotion", "ManaPotion", "Bandage", "Grenade", "EatDrink" }
local function consumablePlaced()
	if not GetMacroIndexByName then return false end

	for _, short in ipairs(CONSUMABLES) do
		if (GetMacroIndexByName(api.MacroName(short)) or 0) > 0 then return true end
	end
	return false
end

local dirty, queued = {}, false
function api.Flush()
	queued = false
	if InCombatLockdown() then return end

	if dirty.bags and consumablePlaced() then api.RefreshItems() end
	if dirty.quest and (GetMacroIndexByName and (GetMacroIndexByName(api.MacroName("QuestItem")) or 0) > 0) then api.RefreshQuestItem() end
	dirty = {}
end

local function dirtier(part)
	return function()
		dirty[part] = true
		if queued or InCombatLockdown() or not (C_Timer and C_Timer.After) then return end

		queued = true
		C_Timer.After(0, api.Flush)
	end
end
local bagsDirty, questDirty = dirtier("bags"), dirtier("quest")
ns.Listen("GET_ITEM_INFO_RECEIVED", function(id, ok) if ok ~= false and loading[id] then loading = {} bagsDirty() end end)
ns.Listen("PLAYER_REGEN_ENABLED", api.Flush)
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD", "UPDATE_MACROS" }) do ns.Listen(event, bagsDirty) end
for _, event in ipairs({ "QUEST_LOG_UPDATE", "SUPER_TRACKING_CHANGED", "BAG_UPDATE_DELAYED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "UPDATE_MACROS" }) do ns.Listen(event, questDirty) end

-- The wheel opens whole while the Spellbook shows (Wheel.lua syncGrid listens for this edge).
local lastBook
local poller = CreateFrame("Frame")
local elapsed = 0
poller:SetScript("OnUpdate", function(_, dt)
	elapsed = elapsed + dt
	if elapsed < POLL then return end

	elapsed = 0
	local book = ns.Session() and ns.Spellbook and ns.Spellbook() or nil
	if (book ~= nil) ~= (lastBook ~= nil) then ns.Fire("FWT_SPELLBOOK", book ~= nil) end
	lastBook = book
end)
