-- Pure-Lua 5.0.3 behavioral regression test for Compat1120.lua.
-- Runs ONLY in GitHub Actions: lua5.0 tools/tests/test_compat_1120.lua <repo_root> pure|capi
-- Never executed on the NAS.

string.match = string.match or function(s, p, init)
	local res = { string.find(s, p, init) }
	if not res[1] then return nil end
	if res[3] ~= nil then
		local out, n = {}, 0
		for i = 3, table.getn(res) do n = n + 1; out[n] = res[i] end
		return unpack(out)
	end
	return res[2]
end
string.gmatch = string.gmatch or string.gfind

local MODE = arg and arg[2] or "pure"
local ROOT = (arg and arg[1]) or "."
local CAPI = (MODE == "capi")

local passed, failed = 0, 0
local function out(s) io.write(s, "\n"); io.flush() end
local function check(cond, label)
	if cond then
		passed = passed + 1
		out("  PASS: " .. label)
	else
		failed = failed + 1
		out("  FAIL: " .. label)
	end
end

_G._G = _G
function getglobal(k) return _G[k] end
function setglobal(k, v) _G[k] = v end

local NOW = 10.0
function GetTime() return NOW end
function advance(dt) NOW = NOW + dt end
function GetLocale() return "zhCN" end
function InCombatLockdown() return false end
BOOKTYPE_SPELL = "spell"
BOOKTYPE_PET = "pet"
NUM_BAG_SLOTS = 4
MAX_ACCOUNT_MACROS = 36
SOUNDKIT = {}

local noop = function() end
local function makeMethods(tbl)
	local mt = {
		__index = function(self, k)
			if type(k) ~= "string" then return nil end
			local c = string.sub(k, 1, 1)
			if c >= "A" and c <= "Z" then return function() end end
			return nil
		end,
	}
	setmetatable(tbl, mt)
	return tbl
end

local allCreated = {}
local currentTipLines = {}
local MOCK_TOOLTIPS = {}
local _setTipLine, _fillTip -- forward declarations so makeFrame closures capture locals as upvalues

local function makeRegion(name)
	return makeMethods({
		_text = nil, _tex = nil,
		GetText = function(self) return self._text end,
		SetText = function(self, t) self._text = t end,
		SetTexture = function(self, t) self._tex = t end,
		GetTexture = function(self) return self._tex end,
	})
end

local function makeFrame(ftype, name, parent, template)
	local f = {
		_type = ftype, _name = name, _parent = parent, _tpl = template,
		_scripts = {}, _attrs = {}, _events = {}, _shown = true, _native = {},
	}
	if name then _G[name] = f end
	function f:GetName() return self._name end
	function f:SetScript(kind, fn) self._scripts[kind] = fn; self._native[kind] = fn end
	function f:GetScript(kind) return self._scripts[kind] end
	function f:RegisterEvent(ev) self._events[ev] = true end
	function f:UnregisterEvent(ev) self._events[ev] = nil end
	function f:SetAttribute(k, v) self._attrs[k] = v end
	function f:GetAttribute(k) return self._attrs[k] end
	function f:Show() self._shown = true end
	function f:Hide() self._shown = false end
	function f:IsShown() return self._shown end
	function f:IsVisible() return self._shown end
	function f:SetSize(w, h) self._w, self._h = w, h end
	function f:SetWidth(w) self._w = w end
	function f:SetHeight(h) self._h = h end
	function f:GetSize() return self._w or 100, self._h or 100 end
	function f:GetWidth() return self._w or 100 end
	function f:GetHeight() return self._h or 100 end
	function f:SetPoint() end
	function f:ClearAllPoints() end
	function f:SetAllPoints() end
	function f:SetParent(p) self._parent = p end
	function f:GetParent() return self._parent end
	function f:SetAlpha() end
	function f:GetAlpha() return 1 end
	function f:EnableMouse() end
	function f:EnableMouseWheel() end
	function f:RegisterForClicks() end
	function f:SetFrameStrata() end
	function f:SetFrameLevel() end
	function f:CreateTexture(n) return makeRegion(n) end
	function f:CreateFontString(n) return makeRegion(n) end
	function f:NumLines() return self._numLines or 0 end
	function f:SetOwner() end
	function f:ClearLines() self._numLines = 0 end
	function f:SetText(text)
		self._numLines = 1
		_setTipLine(self._name or "GameTooltip", 1, text)
	end
	function f:AddLine(text)
		local i = (self._numLines or 0) + 1
		self._numLines = i
		_setTipLine(self._name or "GameTooltip", i, text)
	end
	function f:SetHyperlink(link) _fillTip(self, tostring(link)) end
	function f:SetBagItem(bag, slot) _fillTip(self, "bag:" .. bag .. ":" .. slot) end
	function f:SetInventoryItem(unit, slot) _fillTip(self, "inv:" .. tostring(unit) .. ":" .. slot) end
	function f:Click() self:FireClick("LeftButton") end
	function f:FireClick(mouse)
		local fn = self._native["OnClick"]
		if fn then
			local prevThis, prevArg1, prevArg2 = _G.this, _G.arg1, _G.arg2
			_G.this, _G.arg1, _G.arg2 = self, mouse or "LeftButton", nil
			fn()
			_G.this, _G.arg1, _G.arg2 = prevThis, prevArg1, prevArg2
		end
	end
	table.insert(allCreated, f)
	return f
end

_setTipLine = function(tipName, idx, txt)
	if not tipName then return end
	local fsName = tipName .. "TextLeft" .. idx
	local fs = _G[fsName]
	if not fs then fs = makeRegion(fsName); _G[fsName] = fs end
	fs._text = txt
end

_fillTip = function(tip, key)
	local lines = MOCK_TOOLTIPS[key] or { key }
	tip._numLines = table.getn(lines)
	local tname = tip._name or "ForeverGoCompatScanTip"
	for i = 1, 40 do
		local fs = _G[tname .. "TextLeft" .. i]
		if fs then fs._text = nil end
	end
	for i = 1, table.getn(lines) do
		_setTipLine(tname, i, lines[i])
	end
end

function CreateFrame(ftype, name, parent, template)
	if ftype == "GameTooltip" and not name then name = "GameTooltip" .. tostring(table.getn(allCreated) + 1) end
	return makeFrame(ftype, name, parent, template)
end
UIParent = makeFrame("Frame", "UIParent")
GameTooltip = makeFrame("GameTooltip", "GameTooltip", UIParent, "GameTooltipTemplate")
DEFAULT_CHAT_FRAME = { AddMessage = noop }
UIErrorsFrame = { AddMessage = noop }
SlashCmdList = {}

local cvars = { autoLootDefault = "0", SoftTargetInteract = "1", SoftTargetInteractArc = "0" }
function GetCVar(k) return cvars[k] end
function SetCVar(k, v) cvars[k] = tostring(v) end
C_CVar = { GetCVar = GetCVar, SetCVar = SetCVar, SetTempCVar = function(k, v) cvars[k] = tostring(v) end, RemoveTempCVar = noop }

local savedBind, overBind = {}, {}
function SetBinding(key, cmd) savedBind[key] = cmd end
function GetBindingAction(key, checkOverride)
	if checkOverride and overBind[key] then return overBind[key] end
	return savedBind[key] or ""
end
function ClearOverrideBindings(owner) overBind = {} end
SetOverrideBinding = nil

-- Bag items -------------------------------------------------------
local bags = {
	[0] = {
		[1] = { id = 11952, tex = "INV_Potion_51", count = 3, link = "|cffffffff|Hitem:11952:0|h[大水]|h|r", use = "使用：恢复1500点生命值。" },
		[2] = { id = 13446, tex = "INV_Potion_41", count = 5, link = "|cffffffff|Hitem:13446:0|h[超级治疗药水]|h|r", use = "使用：恢复1000点生命值。" },
		[3] = { id = 17344, tex = "INV_Potion_76", count = 2, link = "|cffffffff|Hitem:17344:0|h[法力药水]|h|r", use = "使用：恢复1000点法力值。" },
		[4] = { id = 25985, tex = "INV_Misc_Food_15", count = 4, link = "|cffffffff|Hitem:25985:0|h[食物]|h|r", use = "使用：在30秒内恢复4320点生命值。" },
		[5] = { id = 10586, tex = "INV_Misc_Bomb_02", count = 1, link = "|cffffffff|Hitem:10586:0|h[铁制炸弹]|h|r", use = "使用：对半径5码范围内的敌人造成150点伤害。" },
		[6] = { id = 19970, tex = "INV_Fishingpole_02", count = 1, link = "|cffffffff|Hitem:19970:0|h[鱼竿]|h|r", pole = true },
	},
}
local ITEM_INFO = {
	[11952] = { "大水", "q", 1, 55, 45, "消耗品", "药水", 20, "", "INV_Potion_51" },
	[13446] = { "超级治疗药水", "q", 1, 55, 45, "消耗品", "药水", 20, "", "INV_Potion_41" },
	[17344] = { "法力药水", "q", 1, 50, 41, "消耗品", "药水", 20, "", "INV_Potion_76" },
	[25985] = { "食物", "q", 1, 55, 45, "消耗品", "食物和饮料", 20, "", "INV_Misc_Food_15" },
	[10586] = { "铁制炸弹", "q", 1, 30, 20, "消耗品", "通用", 20, "", "INV_Misc_Bomb_02" },
	[19970] = { "奥金鱼竿", "q", 1, 40, 35, "武器", "鱼竿", 1, "INVTYPE_WEAPON", "INV_Fishingpole_02" },
}

for bag, list in pairs(bags) do
	for slot, it in pairs(list) do
		local info = ITEM_INFO[it.id]
		local tip = { info[1], "物品等级 " .. tostring(info[4]), it.use or "普通物品描述" }
		MOCK_TOOLTIPS["item:" .. it.id] = tip
		MOCK_TOOLTIPS["bag:" .. bag .. ":" .. slot] = tip
	end
end

function GetContainerNumSlots(bag) return bag == 0 and 6 or 0 end
function GetContainerItemInfo(bag, slot)
	local it = bags[bag] and bags[bag][slot]
	if not it then return nil end
	return it.tex, it.count, false, 1, false, false
end
function GetContainerItemLink(bag, slot)
	local it = bags[bag] and bags[bag][slot]
	return it and it.link or nil
end
function UseContainerItem(bag, slot) _G.__lastUsedItemBag, _G.__lastUsedItemSlot = bag, slot end
function UseInventoryItem(slot) _G.__lastInvSlot = slot end
function PickupContainerItem(bag, slot) _G.__lastPickupBag = bag end
function GetBagName(bag) return "背包" .. bag end

function GetItemInfo(x)
	local id = type(x) == "number" and x or tonumber(string.match(tostring(x), "item:(%d+)"))
	local row = id and ITEM_INFO[id]
	if not row then return nil end
	return row[1], "|Hitem:" .. id .. "|h[" .. row[1] .. "]|h", row[3], row[4], row[5], row[6], row[7], row[8], row[9], row[10]
end
function GetInventoryItemLink() return nil end
function GetInventoryItemID() return nil end
function GetWeaponEnchantInfo() return true, 120000, 1800, 2 end

-- Spellbook mock ---------------------------------------------------------
local bookSpells = {
	[1] = { name = "火球术", rank = "等级 2", tex = "Spell_Fire_Fireball02" },
	[2] = { name = "火球术", rank = "等级 1", tex = "Spell_Fire_Fireball02" },
	[3] = { name = "钓鱼", rank = "", tex = "Trade_Fishing" },
	[4] = { name = "自动射击", rank = "", tex = "Ability_Whirlwind" },
	[5] = { name = "白虎坐骑", rank = "", tex = "Interface\\Icons\\Ability_Mount_WhiteTiger.blp", spellID = 458 },
	[6] = { name = "迅捷霜刃豹", rank = "", tex = "Interface\\Icons\\Ability_Mount_JungleTiger.blp", spellID = 23219 },
}
local spellIDBySlot = { [1] = 133, [2] = 143, [3] = 7620, [4] = 75, [5] = 458, [6] = 23219 }
local slotBySpellID = { [133] = 1, [143] = 2, [7620] = 3, [75] = 4, [458] = 5, [23219] = 6 }

function GetNumSpellTabs() return 2 end
function GetSpellTabInfo(t)
	if t == 1 then return "通用", "icon1", 0, 6 end
	return nil
end
function GetSpellName(slot, bank)
	local row = bookSpells[slot]
	return row and row.name or nil, row and row.rank or ""
end
function GetSpellTexture(slot, bank) return bookSpells[slot] and bookSpells[slot].tex or nil end
function IsSpellPassive() return false end
function GetNumSpellBookSkillLines() return 1 end

local castSlots, castNames = {}, {}
function CastSpell(slot, bank) table.insert(castSlots, slot) end
function CastSpellByName(name, unit) table.insert(castNames, tostring(name) .. "@" .. tostring(unit)) end
function SpellIsTargeting() return false end
function IsUsableSpell(name) return true, false end
function AttackTarget() end
function TargetUnit(u) _G.__lastTargetUnit = u end
function TargetByName(n) _G.__lastTargetName = n end

-- Quest mock ------------------------------------------------------------
local qTitles = {
	[1] = { title = "东部王国", isHeader = true, level = 0 },
	[2] = { title = "寻找矿石", questID = 1001, level = 20, isComplete = 1 },
	[3] = { title = "清理狼群", questID = 1002, level = 15, isComplete = 0 },
}
local watchedLogIdx = { [1] = 2 }
function GetNumQuestLogEntries() return 3, 2 end
function GetQuestLogTitle(i)
	local q = qTitles[i]
	if not q then return nil end
	if q.isHeader then return q.title, 0, "", true, false, nil, 0, 0 end
	return q.title, q.level, "", false, false, q.isComplete, 0, q.questID
end
function GetNumQuestWatches() return table.getn(watchedLogIdx) end
function GetQuestIndexForWatch(w) return watchedLogIdx[w] end
function AddQuestWatch(idx) watchedLogIdx[table.getn(watchedLogIdx) + 1] = idx end
function RemoveQuestWatch(idx) end
function IsQuestWatched(idx) return idx == 2 and true or nil end
function SelectQuestLogEntry(idx) _G.__selectedQuestIdx = idx end
function GetQuestLogIndexByID(qid)
	for i, q in pairs(qTitles) do if q.questID == qid then return i end end
	return nil
end
function GetNumQuestLeaderBoards(idx) return 1 end
function GetQuestLogLeaderBoard(i, idx)
	return idx == 2 and "矿石 10/10" or "狼 0/5", "monster", idx == 2
end
C_QuestLog = nil

-- Unit / buff / raid mock ------------------------------------------------
local playerBuffs = {}
function UnitBuff(unit, i)
	local b = playerBuffs[i]
	if not b then return nil end
	return b.tex, 1
end
function CancelPlayerBuff(i) table.remove(playerBuffs, i) end
function UnitExists(u) return u == "target" and true or false end
function UnitName(u) return u == "target" and "森林灰狼" or "玩家" end
function UnitIsDead() return false end
local raidMarks = {}
function SetRaidTarget(unit, idx) raidMarks[unit] = idx end
function GetRaidTargetIndex(unit) return raidMarks[unit] end

-- ClassicAPI native overrides -------------------------------------------
local nativeInteractUnits = {}
local nativeSortCalled = 0
if CAPI then
	CLASSIC_API_VERSION = 12709
	C_PlayerInteractionManager = {
		InteractUnit = function(u) table.insert(nativeInteractUnits, u); return true end,
	}
	InteractUnit = function(u) table.insert(nativeInteractUnits, u); return 1 end
	UnitHasLootInteraction = function() return 1 end
	UnitIsInteractable = function() return true end
	UnitIsInInteractRange = function() return true end

	FindSpellBookSlotByID = function(spellID)
		if slotBySpellID[spellID] then return slotBySpellID[spellID], "spell" end
		return nil
	end
	GetSpellInfo = function(a, b)
		if type(a) == "number" and b == "spell" then
			local r = bookSpells[a]
			return r and r.name, r and r.rank, r and r.tex, 0, 0, 0, a, 0, 0, spellIDBySlot[a]
		end
		local slot = slotBySpellID[a]
		if slot then local r = bookSpells[slot]; return r.name, r.rank, r.tex, 0, 0, 0, 0, 0, 0, a end
		return nil
	end
	C_SpellBook = {
		GetNumSpellBookSkillLines = function() return 1 end,
		GetSpellBookSkillLineInfo = function() return { name = "通用", iconID = "x", itemIndexOffset = 0, numSpellBookItems = 4 } end,
		GetSpellBookItemInfo = function(slot)
			local r = bookSpells[slot]
			if not r then return nil end
			return { itemType = 1, spellID = spellIDBySlot[slot], actionID = spellIDBySlot[slot], name = r.name, subName = r.rank, iconID = r.tex, isPassive = false, isOffSpec = false }
		end,
		IsSpellKnown = function(id) return slotBySpellID[id] ~= nil end,
	}
	C_Spell = {
		GetSpellName = function(id)
			local slot = type(id) == "number" and slotBySpellID[id] or nil
			return slot and bookSpells[slot] and bookSpells[slot].name or (type(id) == "string" and id or nil)
		end,
		GetSpellTexture = function(id) local slot = slotBySpellID[id]; return slot and bookSpells[slot].tex or nil end,
		GetSpellDescription = function() return "恢复生命值" end,
		IsSpellHarmful = function() return false end,
	}
	C_Item = {
		GetItemInfo = function(x) return GetItemInfo(x) end,
		GetItemSpell = function(x) return "使用法术", 777 end,
	}
	C_Container = {
		SortBags = function() nativeSortCalled = nativeSortCalled + 1 end,
		GetContainerNumSlots = function(b) return GetContainerNumSlots(b) end,
		GetContainerItemInfo = function(b, s)
			local it = bags[b] and bags[b][s]
			if not it then return nil end
			return { itemID = it.id, iconFileID = it.tex, stackCount = it.count, hyperlink = it.link }
		end,
		GetContainerItemQuestInfo = function(b, s)
			if b == 0 and s == 1 then return { isQuestItem = true, questID = 1001, isActive = true } end
			return { isQuestItem = false, isActive = false }
		end,
	}
	C_MountJournal = {
		GetMountFromSpell = function(id) if id == 458 or id == 23219 then return id end return nil end,
		GetMountFromItem = function() return nil end,
	}
	C_QuestLog = {
		GetInfo = function(idx)
			local q = qTitles[idx]
			if not q then return nil end
			return { title = q.title, questID = q.questID or 0, isHeader = q.isHeader and true or false, level = q.level }
		end,
		GetLogIndexForQuestID = function(qid) return GetQuestLogIndexByID(qid) end,
		IsOnQuest = function(qid) return true end,
	}
	local nativeOverrideFn = function(owner, prio, key, cmd) overBind[key] = cmd end
	SetOverrideBinding = nativeOverrideFn
	_G.__nativeOverrideRef = nativeOverrideFn
end

-- Load Compat1120.lua ----------------------------------------------------
dofile(ROOT .. "/app/src/main/assets/wow/addons_1120/ForeverGo/Compat1120.lua")

out("=== Running Compat1120 behavioral tests (" .. MODE .. ") ===")
check(type(CreateFrame) == "function", "CreateFrame wrapped")
check(_fg_isClassicAPI() == CAPI, "_fg_isClassicAPI matches environment (" .. tostring(CAPI) .. ")")

if CAPI then
	check(SetOverrideBinding == _G.__nativeOverrideRef, "native SetOverrideBinding not overwritten by shim")
	C_Container.SortBags()
	check(nativeSortCalled == 1, "native C_Container.SortBags called (not replaced by Lua sorter)")
	check(C_MountJournal.GetMountFromSpell(458) == 458, "native C_MountJournal.GetMountFromSpell preserved")
	check(type(C_MountJournal.GetMountIDs) == "function", "C_MountJournal.GetMountIDs field-filled")
	check(type(C_MountJournal.GetMountInfoByID) == "function", "C_MountJournal.GetMountInfoByID field-filled")
	check(type(C_MountJournal.SummonByID) == "function", "C_MountJournal.SummonByID field-filled")
	check(type(C_MountJournal.Dismiss) == "function", "C_MountJournal.Dismiss field-filled")
	check(type(C_SpellBook.GetSpellBookItemName) == "function", "C_SpellBook.GetSpellBookItemName filled")
	check(type(C_Item.IsHarmfulItem) == "function", "C_Item.IsHarmfulItem field-filled without clobbering C_Item")
	check(type(C_Container.GetContainerItemLink) == "function", "C_Container.GetContainerItemLink field-filled")
	check(C_Container.ContainerIDToInventoryID(1) ~= nil, "ContainerIDToInventoryID filled")
	check(GetCVar("SoftTargetInteract") == "3", "SoftTargetInteract set to 3 on ClassicAPI for touch soft-targeting")
else
	check(GetCVar("SoftTargetInteract") == "1", "pure 1.12 leaves SoftTargetInteract CVar untouched")
end

-- Item APIs ----------------------------------------------------------------
local id, itype, isub, eloc, icon, cid, csub = C_Item.GetItemInfoInstant(19970)
check(id == 19970 and cid == 2 and csub == 20, "GetItemInfoInstant 7-tuple pole class=2 sub=20 (got " .. tostring(cid) .. "," .. tostring(csub) .. ")")
if not CAPI then
	local _, _, _, eloc2, _, cid2, csub2 = C_Item.GetItemInfoInstant(13446)
	check(cid2 == 0 and csub2 == 1, "GetItemInfoInstant potion class=0 sub=1")
	local cInfo = C_Container.GetContainerItemInfo(0, 2)
	check(cInfo and cInfo.itemID == 13446, "C_Container.GetContainerItemInfo returns itemID")
	local useName = C_Item.GetItemSpell(13446)
	check(type(useName) == "string" and string.find(useName, "恢复") ~= nil, "GetItemSpell extracts Use spell line (got " .. tostring(useName) .. ")")
	local nonUse = C_Item.GetItemSpell(19970)
	check(nonUse == nil, "GetItemSpell returns nil for non-use item (fishing pole)")
	check(C_Item.IsEquippableItem(19970) == true, "IsEquippableItem true for pole")
	local td = C_TooltipInfo.GetBagItem(0, 1)
	check(td and type(td.lines) == "table" and type(td.lines[1].leftText) == "string", "C_TooltipInfo.GetBagItem returns lines with leftText")
end

-- Secure action button execution via native OnClick -------------------------
local function newSecureBtn(name)
	local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	b:SetScript("OnClick", function() end)
	return b
end

if not CAPI then
	castSlots = {}
	local b = newSecureBtn("TestSlotCast")
	b:SetAttribute("type", "spell")
	b:SetAttribute("spell", 1)
	b:FireClick("LeftButton")
	check(table.getn(castSlots) == 1 and castSlots[1] == 1, "pure 1.12 secure spell button casts slot 1")
else
	castSlots = {}
	local b = newSecureBtn("TestRealIDCast")
	b:SetAttribute("type", "spell")
	b:SetAttribute("spell", 143) -- real spellID 143 -> exact book slot 2, not slot 143
	b:FireClick("LeftButton")
	check(table.getn(castSlots) == 1 and castSlots[1] == 2, "ClassicAPI real spellID 143 resolves exact slot 2, not slot 143")
end

-- Item secure button --------------------------------------------------------
_G.__lastUsedItemBag = nil
local ib = newSecureBtn("TestItemBtn")
ib:SetAttribute("type", "item")
ib:SetAttribute("item", "item:13446")
ib:FireClick("LeftButton")
check(_G.__lastUsedItemBag == 0 and _G.__lastUsedItemSlot == 2, "item button uses item 13446 from bag 0 slot 2")

-- Macro-based GoActions: /tm, /target party1, /dismount ----------------------
local function fireMacro(mname, body)
	_G["TestMacroButton"] = newSecureBtn("TestMacroButton")
	local mb = _G["TestMacroButton"]
	mb:SetAttribute("type", "macro")
	mb:SetAttribute("macrotext", body)
	mb:FireClick("LeftButton")
end
raidMarks.target = nil
fireMacro("TmSkull", "/tm 8")
check(raidMarks.target == 8, "GoActions macro /tm 8 sets skull raid target mark via SetRaidTarget")
raidMarks.target = nil
fireMacro("TmClear", "/tm 0")
check(raidMarks.target == 0, "GoActions macro /tm 0 clears raid target mark")

-- Mount APIs -----------------------------------------------------------------
local mIDs = C_MountJournal.GetMountIDs()
check(type(mIDs) == "table" and table.getn(mIDs) == 2, "C_MountJournal.GetMountIDs returns the 2 mounts from book (got " .. table.getn(mIDs) .. ")")
local n, sid, icon, isA, usable, st, fav, fs, fa, hid, col, mid = C_MountJournal.GetMountInfoByID(mIDs[1])
check(n ~= nil and sid ~= nil and col == true and type(hid) == "boolean", "GetMountInfoByID 12-value layout valid")
local nCastBefore = table.getn(castSlots) + table.getn(castNames)
C_MountJournal.SummonByID(mIDs[1])
check(table.getn(castSlots) + table.getn(castNames) > nCastBefore, "SummonByID casts the mount spell")
playerBuffs = { { tex = "Interface\\Icons\\Ability_Mount_WhiteTiger.blp" } }
check(type(IsMounted) == "function" and IsMounted() == true, "IsMounted() true when player has mount aura icon")
playerBuffs = { { tex = "Spell_Holy_SealOfWisdom" }, { tex = "Interface\\Icons\\Ability_Mount_WhiteTiger.blp" } }
fireMacro("Dismount", "/dismount")
check(IsMounted() == false and table.getn(playerBuffs) == 1 and playerBuffs[1].tex == "Spell_Holy_SealOfWisdom", "dismount cancels mount buff by icon and leaves other buff intact")

-- Quest APIs -----------------------------------------------------------------
check(C_QuestLog.GetNumQuestLogEntries() == 3, "C_QuestLog.GetNumQuestLogEntries works")
if not CAPI then
	local info = C_QuestLog.GetInfo(2)
	check(type(info) == "table" and info.questID == 1001 and info.isHeader == false, "pure 1.12 C_QuestLog.GetInfo returns questID/title/isHeader")
	check(C_QuestLog.GetLogIndexForQuestID(1002) == 3, "GetLogIndexForQuestID finds index 3")
	check(C_QuestLog.IsComplete(1001) == true and C_QuestLog.IsComplete(1002) == false, "C_QuestLog.IsComplete matches quest state")
end
local obj = C_QuestLog.GetQuestObjectives(1001)
check(type(obj) == "table" and obj[1] and obj[1].text == "矿石 10/10" and obj[1].finished == true, "GetQuestObjectives returns objective tables")

if CAPI then
	local link, tex, cnt, showC = GetQuestLogSpecialItemInfo(2)
	check(type(link) == "string", "GetQuestLogSpecialItemInfo resolves quest item link via bag quest info")
end

-- Interact perform -----------------------------------------------------------
_fg_performInteract(true)
if CAPI then
	check(table.getn(nativeInteractUnits) >= 1 and nativeInteractUnits[1] == "anyinteract", "_fg_performInteract uses anyinteract on ClassicAPI")
end

-- Interact binding -----------------------------------------------------------
if _fg_setInteractBindingKey then _fg_setInteractBindingKey("CTRL-SHIFT-F8") end
if CAPI then
	check(savedBind["CTRL-SHIFT-F8"] == "INTERACTTARGET", "fishing reel binding INTERACTTARGET under ClassicAPI")
else
	check(savedBind["CTRL-SHIFT-F8"] == "FOREVERGO_INTERACT", "fishing reel binding FOREVERGO_INTERACT on pure 1.12")
end

-- Bag tooltip / lure enchant shims -------------------------------------------
check(type(C_PaperDollInfo.GetTemporaryEnchantmentInfo) == "function", "GetTemporaryEnchantmentInfo exists")
local te = C_PaperDollInfo.GetTemporaryEnchantmentInfo(16)
check(te and te.hasExpirationTime == true, "GetTemporaryEnchantmentInfo parses GetWeaponEnchantInfo")

-- NineSlice safety guard ------------------------------------------------------
if type(_G._fg_protectNineSlice) == "function" then
	NineSliceUtil = { ApplyLayoutByName = function() error("simulated ClassicAPI NineSlice container error") end }
	_G._fg_protectNineSlice()
	local okNine = pcall(NineSliceUtil.ApplyLayoutByName, nil, "PortraitFrameTemplate")
	check(okNine == true, "NineSliceUtil broken global calls are pcall-guarded without throwing")
end


-- TargetBar quick-action strip (ForeverGo_Touch/TargetBar.lua) ------------------
local tbMode = "none"
local tbCalled = {}
function UnitExists(u) return tbMode ~= "none" end
function UnitIsPlayer(u) return tbMode == "player" end
function UnitIsUnit(u, v) return tbMode == "self" end
function UnitName(u) if tbMode == "player" then return "张三" elseif tbMode == "npc" then return "杂货商" end return nil end
function InspectUnit(u) table.insert(tbCalled, { "inspect", u }); return true end
function InviteUnit(n) table.insert(tbCalled, { "invite", n }); return true end
function InitiateTrade(u) table.insert(tbCalled, { "trade", u }); return true end
_G._fg_performInteract = function(force) table.insert(tbCalled, { "interact", force }); return true end

local tbOk, tbErr = pcall(dofile, ROOT .. "/app/src/main/assets/wow/addons_1120/ForeverGo_Touch/TargetBar.lua")
check(tbOk, "TargetBar.lua loads cleanly" .. (tbOk and "" or (": " .. tostring(tbErr))))
if tbOk then
	tbMode = "player"
	_G._fgTargetBarRefresh()
	local bar = _G.ForeverGoTargetBar
	check(bar and bar:IsShown() == true, "TargetBar shows when a player target is selected")
	check(_G.ForeverGoTargetBarBtn1._slotKey == "inspect" and _G.ForeverGoTargetBarBtn2._slotKey == "invite" and _G.ForeverGoTargetBarBtn4._slotKey == "menu", "TargetBar player buttons are Inspect/Invite/Trade/Menu")
	check(_G.ForeverGoTargetBarBtn4:IsShown() == true, "TargetBar shows all 4 buttons for player")
	_G.ForeverGoTargetBarBtn1:FireClick("LeftButton")
	check(tbCalled[1] and tbCalled[1][1] == "inspect" and tbCalled[1][2] == "target", "TargetBar Inspect button calls InspectUnit(target)")
	_G.ForeverGoTargetBarBtn2:FireClick("LeftButton")
	check(tbCalled[2] and tbCalled[2][1] == "invite" and tbCalled[2][2] == "张三", "TargetBar Invite button invites target player by name")
	_G.ForeverGoTargetBarBtn3:FireClick("LeftButton")
	check(tbCalled[3] and tbCalled[3][1] == "trade", "TargetBar Trade button calls InitiateTrade")

	tbMode = "npc"
	_G._fgTargetBarRefresh()
	check(_G.ForeverGoTargetBarBtn1._slotKey == "talk" and _G.ForeverGoTargetBarBtn2._slotKey == "menu" and _G.ForeverGoTargetBarBtn3:IsShown() == false, "TargetBar NPC target shows Talk/Loot + Menu and hides extra buttons")
	_G.ForeverGoTargetBarBtn1:FireClick("LeftButton")
	check(tbCalled[4] and tbCalled[4][1] == "interact" and tbCalled[4][2] == true, "TargetBar Talk/Loot button runs forced interact")

	tbMode = "self"
	_G._fgTargetBarRefresh()
	check(bar:IsShown() == false, "TargetBar hides when targeting self")
end

-- Secure type="pet" attribute executes pet slot cast on left click and autocast toggle on right click
do
	local petCalls = {}
	function CastPetAction(i) table.insert(petCalls, { "cast", i }); return true end
	function TogglePetAutocast(i) table.insert(petCalls, { "ac", i }); return true end
	local pb = CreateFrame("Button", "TestSecurePetBtn", nil, "SecureActionButtonTemplate")
	pb:SetAttribute("type", "pet")
	pb:SetAttribute("action", 3)
	pb:FireClick("LeftButton")
	pb:FireClick("RightButton")
	check(petCalls[1] and petCalls[1][1] == "cast" and petCalls[1][2] == 3, 'Secure type="pet" left click calls CastPetAction(3)')
	check(petCalls[2] and petCalls[2][1] == "ac" and petCalls[2][2] == 3, 'Secure type="pet" right click calls TogglePetAutocast(3)')
end

out(string.format("=== %s finished: %d passed, %d failed ===", MODE, passed, failed))
if failed > 0 then os.exit(1) end
