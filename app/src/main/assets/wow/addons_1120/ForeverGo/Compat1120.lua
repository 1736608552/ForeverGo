-- Compat1120.lua: Runtime compatibility shim for running ForeverGo's 4 bundled addons
-- (ForeverGo, ForeverGo_Touch, ForeverGo_Controller, ForeverGo_Fishing) on WoW 1.12.1 / 1.18.1 (Lua 5.0, Interface 11200).
-- Loaded right after Settings.lua and before Core.lua. Zero side effects on modern clients (16001 / 11402).

if not (type(table) == "table" and type(table.getn) == "function") then
	-- Even on newer runtimes during tests, provide helper globals below.
end

local _orig_CreateFrame = CreateFrame
local _orig_getglobal = getglobal or function(name) return _G and _G[name] end
if not _G then _G = getfenv and getfenv(0) or {} end
if not getglobal then getglobal = function(name) return _G[name] end end
if not setglobal then setglobal = function(name, value) _G[name] = value end end

-- Global length helper emitted by port_addons_1120.py for `#expr`.
function _fg_len(x)
	local t = type(x)
	if t == "string" then return string.len(x) end
	if t == "table" then return table.getn(x) end
	return 0
end

-- Safe string method helpers emitted by port_addons_1120.py when needed.
if not string.match then
	string.match = function(s, pattern, init)
		if s == nil then return nil end
		local res = { string.find(tostring(s), pattern, init) }
		if res[1] == nil then return nil end
		if table.getn(res) > 2 then
			return unpack(res, 3)
		end
		return string.sub(tostring(s), res[1], res[2])
	end
end
if not string.gmatch then
	string.gmatch = string.gfind
end
if not string.trim then
	string.trim = function(s)
		return (string.gsub(tostring(s or ""), "^%s*(.-)%s*$", "%1"))
	end
end
if not string.split then
	string.split = function(sep, str, pieces)
		local out = {}
		local s = tostring(str or "")
		local p = tostring(sep or ",")
		local pos = 1
		local count = 0
		while true do
			if pieces and count >= pieces - 1 then
				table.insert(out, string.sub(s, pos))
				break
			end
			local i, j = string.find(s, p, pos, 1)
			if not i then
				table.insert(out, string.sub(s, pos))
				break
			end
			table.insert(out, string.sub(s, pos, i - 1))
			pos = j + 1
			count = count + 1
		end
		return unpack(out)
	end
end

-- Attach string methods metatable if allowed (WoW 1.12.1 allows or silently ignores via pcall).
pcall(function()
	if type(debug) == "table" and debug.setmetatable then
		local smt = getmetatable("")
		if not smt then
			debug.setmetatable("", { __index = string })
		elseif type(smt.__index) == "table" then
			if not smt.__index.match then smt.__index.match = string.match end
			if not smt.__index.gmatch then smt.__index.gmatch = string.gmatch end
			if not smt.__index.trim then smt.__index.trim = string.trim end
			if not smt.__index.split then smt.__index.split = string.split end
		end
	end
end)

-- Lua 5.1 globals missing in Lua 5.0
if not print then
	print = function()
		local parts = {}
		local i
		local n = table.getn(arg or {})
		for i = 1, n do
			table.insert(parts, tostring(arg[i]))
		end
		local msg = table.concat(parts, " ")
		if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
			DEFAULT_CHAT_FRAME:AddMessage(msg)
		end
	end
end

if not select then
	select = function(index)
		local n = table.getn(arg or {})
		if index == "#" then return n end
		local idx = tonumber(index) or 1
		if idx < 0 then idx = n + idx + 1 end
		if idx < 1 or idx > n then return nil end
		return unpack(arg, idx, n)
	end
end

if not wipe then
	wipe = function(t)
		if type(t) ~= "table" then return t end
		local k
		for k in pairs(t) do t[k] = nil end
		return t
	end
end
if not table.wipe then table.wipe = wipe end
if not tinsert then tinsert = table.insert end
if not tremove then tremove = table.remove end
if not strtrim then strtrim = string.trim end
if not strsplit then strsplit = string.split end
if not strfind then strfind = string.find end
if not strsub then strsub = string.sub end
if not strlen then strlen = string.len end
if not strlower then strlower = string.lower end
if not strupper then strupper = string.upper end
if not strgsub then strgsub = string.gsub end
if not strmatch then strmatch = string.match end
if not format then format = string.format end
if not mod then mod = math.mod end
if not fmod then fmod = math.mod end
if not math.fmod then math.fmod = math.mod end
if not math.huge then math.huge = 1e308 end
if not CopyTable then
	CopyTable = function(src)
		if type(src) ~= "table" then return src end
		local out = {}
		local k, v
		for k, v in pairs(src) do
			out[k] = CopyTable(v)
		end
		return out
	end
end

-- No combat lockdown in WoW 1.12.1 / 1.18.1!
if not InCombatLockdown then InCombatLockdown = function() return false end end
if not issecurevalue then issecurevalue = function() return false end end
if not securecall then
	securecall = function(fn)
		if type(fn) == "string" then fn = getglobal(fn) end
		if type(fn) ~= "function" then return nil end
		local rest = {}
		local i
		for i = 2, table.getn(arg or {}) do table.insert(rest, arg[i]) end
		local res = { pcall(fn, unpack(rest)) }
		if res[1] then
			table.remove(res, 1)
			return unpack(res)
		end
		return nil
	end
end
if not securecallfunction then securecallfunction = securecall end
if not GetServerTime then
	GetServerTime = function()
		if type(time) == "function" then return time() end
		return 0
	end
end
if not time then
	time = function() return 0 end
end
if not GetBuildInfo then
	GetBuildInfo = function() return "1.12.1", "5875", "Oct 2006", 11200 end
end
if not hooksecurefunc then
	hooksecurefunc = function(tbl, name, fn)
		if type(tbl) == "string" then
			fn = name
			name = tbl
			tbl = _G
		end
		if type(tbl) ~= "table" or type(name) ~= "string" or type(fn) ~= "function" then return end
		local orig = tbl[name]
		if type(orig) ~= "function" then return end
		tbl[name] = function()
			local a = arg or {}
			local ret = { orig(unpack(a)) }
			pcall(fn, unpack(a))
			return unpack(ret)
		end
	end
end

-- Override binding shims (1.12.1 lacks SetOverrideBinding)
if not SetOverrideBinding then
	SetOverrideBinding = function(owner, isPriority, key, command)
		if SetBinding and key and command then
			pcall(SetBinding, key, command)
		end
	end
end
if not ClearOverrideBindings then ClearOverrideBindings = function() end end
if not SetOverrideBindingClick then SetOverrideBindingClick = function() end end
if not SetOverrideBindingSpell then SetOverrideBindingSpell = function() end end
if not SetOverrideBindingItem then SetOverrideBindingItem = function() end end
if not SetOverrideBindingMacro then SetOverrideBindingMacro = function() end end
if not GetPhysicalScreenSize then
	GetPhysicalScreenSize = function()
		local w = GetScreenWidth and GetScreenWidth() or 1280
		local h = GetScreenHeight and GetScreenHeight() or 720
		return w, h
	end
end
if not IsLoggedIn then
	IsLoggedIn = function() return UnitName and UnitName("player") ~= nil end
end
if not LoadAddOn then
	LoadAddOn = function() return nil, "MISSING" end
end
if not IsAddOnLoaded then
	IsAddOnLoaded = function() return nil end
end

-- C_Timer implemented on one lightweight OnUpdate frame.
if not C_Timer then
	local timers = {}
	local timerFrame = _orig_CreateFrame and _orig_CreateFrame("Frame", "ForeverGoTimerFrame", UIParent)
	if timerFrame then
		timerFrame:SetScript("OnUpdate", function()
			local dt = arg1 or 0
			local i = 1
			while i <= table.getn(timers) do
				local t = timers[i]
				if t.cancelled then
					table.remove(timers, i)
				else
					t.left = t.left - dt
					if t.left <= 0 then
						if t.interval then
							t.left = t.interval
							if t.iterations then
								t.iterations = t.iterations - 1
								if t.iterations <= 0 then table.remove(timers, i) else i = i + 1 end
							else
								i = i + 1
							end
						else
							table.remove(timers, i)
						end
						local ok, err = pcall(t.fn)
						if not ok and DEFAULT_CHAT_FRAME then
							DEFAULT_CHAT_FRAME:AddMessage("|cffff6666ForeverGo timer|r: " .. tostring(err))
						end
					else
						i = i + 1
					end
				end
			end
		end)
	end
	local function addTimer(delay, fn, interval, iterations)
		local handle = {
			left = tonumber(delay) or 0,
			fn = fn,
			interval = interval,
			iterations = iterations,
			cancelled = nil,
		}
		function handle:Cancel() self.cancelled = 1 end
		function handle:IsCancelled() return self.cancelled == 1 end
		if type(fn) == "function" then table.insert(timers, handle) end
		return handle
	end
	C_Timer = {
		After = function(delay, fn) addTimer(delay, fn, nil, nil) end,
		NewTimer = function(delay, fn) return addTimer(delay, fn, nil, nil) end,
		NewTicker = function(interval, fn, iterations) return addTimer(interval, fn, tonumber(interval) or 0.1, iterations) end,
	}
end

-- C_AddOns shim
if not C_AddOns then
	C_AddOns = {
		LoadAddOn = function(name) if LoadAddOn then return LoadAddOn(name) end return nil, "MISSING" end,
		IsAddOnLoaded = function(name) if IsAddOnLoaded then return IsAddOnLoaded(name) end return nil end,
		EnableAddOn = function(name) if EnableAddOn then return EnableAddOn(name) end end,
		DisableAddOn = function(name) if DisableAddOn then return DisableAddOn(name) end end,
		GetAddOnMetadata = function(name, key) if GetAddOnMetadata then return GetAddOnMetadata(name, key) end return nil end,
		GetNumAddOns = function() if GetNumAddOns then return GetNumAddOns() end return 0 end,
		GetAddOnInfo = function(idx) if GetAddOnInfo then return GetAddOnInfo(idx) end return nil end,
		GetAddOnEnableState = function(name) return 2 end,
	}
end

-- C_CVar shim
if not C_CVar then
	C_CVar = {
		GetCVar = function(k) if GetCVar then return GetCVar(k) end return nil end,
		SetCVar = function(k, v) if SetCVar then return pcall(SetCVar, k, v) end end,
		GetCVarBool = function(k) local v = GetCVar and GetCVar(k); return v == "1" or v == 1 or v == true end,
		GetCVarDefault = function() return "0" end,
	}
end

-- C_Item / C_Spell / C_Container / C_UnitAuras / C_GossipInfo / C_QuestLog / C_Map / C_GamePad / Enum shims
if not C_Item then
	C_Item = {
		GetItemInfo = function(x) if GetItemInfo then return GetItemInfo(x) end end,
		GetItemIconByID = function(x) if GetItemInfo then local _, _, _, _, _, _, _, _, _, tex = GetItemInfo(x); return tex end end,
		GetItemCount = function() return 0 end,
		GetItemCooldown = function() return 0, 0, 0 end,
		IsEquippableItem = function() return false end,
		IsEquippedItem = function() return false end,
		IsUsableItem = function() return false, false end,
		DoesItemExistByID = function() return false end,
		RequestLoadItemDataByID = function() end,
	}
end
if not C_Spell then
	C_Spell = {
		GetSpellInfo = function(id)
			if not GetSpellName then return nil end
			if type(id) == "string" then
				local i = 1
				while true do
					local name, rank = GetSpellName(i, BOOKTYPE_SPELL or "spell")
					if not name then break end
					if name == id then
						return { name = name, iconID = GetSpellTexture and GetSpellTexture(i, BOOKTYPE_SPELL or "spell"), castTime = 0, minRange = 0, maxRange = 0, spellID = i }
					end
					i = i + 1
				end
			end
			return nil
		end,
		GetSpellTexture = function(id)
			if type(id) == "number" and GetSpellTexture then return GetSpellTexture(id, BOOKTYPE_SPELL or "spell") end
			return nil
		end,
		GetSpellCooldown = function(id)
			if type(id) == "number" and GetSpellCooldown then
				local start, dur, en = GetSpellCooldown(id, BOOKTYPE_SPELL or "spell")
				return { startTime = start or 0, duration = dur or 0, isEnabled = en or 1, modRate = 1 }
			end
			return { startTime = 0, duration = 0, isEnabled = 1, modRate = 1 }
		end,
		IsSpellUsable = function() return true, false end,
		IsSpellInRange = function() return nil end,
		IsCurrentSpell = function() return false end,
		IsAutoAttackSpell = function() return false end,
		GetSpellName = function(id)
			if type(id) == "number" and GetSpellName then return GetSpellName(id, BOOKTYPE_SPELL or "spell") end
			return tostring(id or "")
		end,
		GetSpellSubtext = function() return "" end,
		IsSpellPassive = function() return false end,
		PickupSpell = function(id) if PickupSpell then return PickupSpell(id, BOOKTYPE_SPELL or "spell") end end,
	}
end
if not C_SpellBook then
	C_SpellBook = {
		IsSpellInSpellBook = function() return false end,
		FindSpellOverrideByID = function(id) return id end,
		GetNumSpellBookSkillLines = function() return GetNumSpellTabs and GetNumSpellTabs() or 0 end,
		GetSpellBookSkillLineInfo = function(i)
			if not GetSpellTabInfo then return nil end
			local name, icon, off, num = GetSpellTabInfo(i)
			if not name then return nil end
			return { name = name, iconID = icon, itemIndexOffset = off, numSpellBookItems = num, isGuild = false, shouldHide = false }
		end,
		GetSpellBookItemInfo = function(slot, bank)
			if not GetSpellName then return nil end
			local name, rank = GetSpellName(slot, BOOKTYPE_SPELL or "spell")
			if not name then return nil end
			return { itemType = 1, name = name, subName = rank, iconID = GetSpellTexture and GetSpellTexture(slot, BOOKTYPE_SPELL or "spell"), spellID = slot, actionID = slot, isPassive = false, isOffSpec = false }
		end,
		GetSpellBookItemName = function(slot) if GetSpellName then return GetSpellName(slot, BOOKTYPE_SPELL or "spell") end end,
		GetSpellBookItemTexture = function(slot) if GetSpellTexture then return GetSpellTexture(slot, BOOKTYPE_SPELL or "spell") end end,
		PickupSpellBookItem = function(slot) if PickupSpell then return PickupSpell(slot, BOOKTYPE_SPELL or "spell") end end,
	}
end
if not C_Container then
	C_Container = {
		GetContainerNumSlots = function(bag) return GetContainerNumSlots and GetContainerNumSlots(bag) or 0 end,
		GetContainerItemInfo = function(bag, slot)
			if not GetContainerItemInfo then return nil end
			local tex, count, locked, quality, readable, lootable = GetContainerItemInfo(bag, slot)
			local link = GetContainerItemLink and GetContainerItemLink(bag, slot)
			if not tex then return nil end
			return { iconFileID = tex, stackCount = count or 1, isLocked = locked, quality = quality or 1, isReadable = readable, hasLoot = lootable, hyperlink = link, isBound = false }
		end,
		GetContainerItemLink = function(bag, slot) return GetContainerItemLink and GetContainerItemLink(bag, slot) end,
		GetContainerItemCooldown = function(bag, slot)
			if GetContainerItemCooldown then return GetContainerItemCooldown(bag, slot) end
			return 0, 0, 0
		end,
		GetContainerNumFreeSlots = function(bag)
			local slots = GetContainerNumSlots and GetContainerNumSlots(bag) or 0
			local free = 0
			local i
			for i = 1, slots do
				if not (GetContainerItemLink and GetContainerItemLink(bag, i)) then free = free + 1 end
			end
			return free, 0
		end,
		UseContainerItem = function(bag, slot) if UseContainerItem then return UseContainerItem(bag, slot) end end,
		PickupContainerItem = function(bag, slot) if PickupContainerItem then return PickupContainerItem(bag, slot) end end,
		GetBagName = function(bag) return GetBagName and GetBagName(bag) end,
		GetBagSlotFlag = function() return false end,
		GetContainerItemID = function(bag, slot)
			local link = GetContainerItemLink and GetContainerItemLink(bag, slot)
			if not link then return nil end
			local _, _, id = string.find(link, "item:(%d+)")
			return tonumber(id)
		end,
		SortBags = function() end,
	}
end
if not C_UnitAuras then
	C_UnitAuras = {
		GetAuraDataByIndex = function(unit, idx, filter)
			local isHarmful = filter and string.find(filter, "HARMFUL", 1, 1)
			local tex, apps
			if isHarmful and UnitDebuff then
				tex, apps = UnitDebuff(unit, idx)
			elseif UnitBuff then
				tex, apps = UnitBuff(unit, idx)
			end
			if not tex then return nil end
			return { name = "", icon = tex, applications = apps or 0, duration = 0, expirationTime = 0, isHarmful = isHarmful and true or false, isHelpful = not isHarmful }
		end,
		GetBuffDataByIndex = function(unit, idx) return C_UnitAuras.GetAuraDataByIndex(unit, idx, "HELPFUL") end,
		GetDebuffDataByIndex = function(unit, idx) return C_UnitAuras.GetAuraDataByIndex(unit, idx, "HARMFUL") end,
	}
end
if not C_GossipInfo then
	C_GossipInfo = {
		GetOptions = function() return {} end,
		GetAvailableQuests = function() return {} end,
		GetActiveQuests = function() return {} end,
		SelectOption = function(id) if SelectGossipOption then return SelectGossipOption(id) end end,
		SelectAvailableQuest = function(id) if SelectGossipAvailableQuest then return SelectGossipAvailableQuest(id) end end,
		SelectActiveQuest = function(id) if SelectGossipActiveQuest then return SelectGossipActiveQuest(id) end end,
		CloseGossip = function() if CloseGossip then return CloseGossip() end end,
		GetText = function() return GetGossipText and GetGossipText() or "" end,
	}
end
if not C_QuestLog then
	C_QuestLog = {
		GetNumQuestLogEntries = function() return GetNumQuestLogEntries and GetNumQuestLogEntries() or 0, 0 end,
		GetInfo = function() return nil end,
		GetTitleForQuestID = function() return nil end,
		GetQuestTagInfo = function() return nil end,
		GetSelectedQuest = function() return 0 end,
		SetSelectedQuest = function() end,
		GetNumQuestWatches = function() return 0 end,
		AddQuestWatch = function() end,
		RemoveQuestWatch = function() end,
		IsComplete = function() return false end,
		IsOnQuest = function() return false end,
		GetQuestObjectives = function() return {} end,
	}
end
if not C_Map then
	C_Map = {
		GetBestMapForUnit = function() return nil end,
		GetMapInfo = function() return nil end,
		GetPlayerMapPosition = function() return nil end,
	}
end
if not C_GamePad then
	C_GamePad = {
		IsEnabled = function() return false end,
		GetAllDeviceIDs = function() return {} end,
		GetDeviceMappedState = function() return nil end,
		GetDeviceRawState = function() return nil end,
		SetVibration = function() end,
		StopVibration = function() end,
	}
end
if not C_NamePlate then
	C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() return nil end }
end
if not C_ActionBar then
	C_ActionBar = { HasSpellActionButtons = function() return false end, FindSpellActionButtons = function() return {} end }
end
if not C_Macro then C_Macro = {} end
if not C_PetJournal then C_PetJournal = { GetNumPets = function() return 0, 0 end } end
if not C_MountJournal then C_MountJournal = { GetMountIDs = function() return {} end } end
if not C_EditMode then C_EditMode = {} end
if not Enum then
	Enum = {
		ItemQuality = { Poor = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Artifact = 6, Heirloom = 7 },
		SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 3, Flyout = 4 },
		SpellBookSpellBank = { Player = 0, Pet = 1 },
		BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, Bank = -1 },
		PowerType = { Mana = 0, Rage = 1, Focus = 2, Energy = 3, Happiness = 4 },
	}
end

-- Helper to run a "secure" action attribute directly on WoW 1.12.1 (no combat lockdown!).
local function _fg_exec_secure(btn)
	local attrs = btn.__fg_attrs
	if not attrs then return end
	local t = attrs["type"] or attrs["type1"]
	if t == "spell" then
		local sp = attrs["spell"] or attrs["spell1"]
		if sp and CastSpellByName then CastSpellByName(tostring(sp)) end
	elseif t == "item" then
		local it = attrs["item"] or attrs["item1"]
		if it and UseContainerItem then
			local _, _, bag, slot = string.find(tostring(it), "^(%d+)%s+(%d+)$")
			if bag and slot then
				UseContainerItem(tonumber(bag), tonumber(slot))
			end
		end
	elseif t == "macro" then
		local txt = attrs["macrotext"] or attrs["macrotext1"]
		if txt and RunMacroText then
			pcall(RunMacroText, tostring(txt))
		elseif txt and DEFAULT_CHAT_FRAME then
			local line
			for line in string.gfind(tostring(txt), "[^\r\n]+") do
				if string.find(line, "^/cast%s+") and CastSpellByName then
					CastSpellByName(string.gsub(line, "^/cast%s+", ""))
				elseif string.find(line, "^/target%s+") and TargetByName then
					TargetByName(string.gsub(line, "^/target%s+", ""))
				elseif string.find(line, "^/startattack") and AttackTarget then
					AttackTarget()
				elseif string.find(line, "^/stopcasting") and SpellStopCasting then
					SpellStopCasting()
				end
			end
		end
	elseif t == "action" then
		local slot = tonumber(attrs["action"] or attrs["action1"])
		if slot and UseAction then UseAction(slot) end
	elseif t == "target" then
		local unit = attrs["unit"] or attrs["unit1"]
		if unit and TargetUnit then TargetUnit(tostring(unit)) end
	end
end

-- Strip modern templates unsupported by WoW 1.12.1 CreateFrame.
local function _fg_clean_template(tpl)
	if not tpl or tpl == "" then return nil end
	local keep = {}
	local part
	for part in string.gfind(tostring(tpl), "[^,%s]+") do
		if part ~= "BackdropTemplate"
			and part ~= "SecureActionButtonTemplate"
			and part ~= "SecureHandlerStateTemplate"
			and part ~= "SecureHandlerClickTemplate"
			and part ~= "SecureUnitButtonTemplate"
			and part ~= "SecureHandlerBaseTemplate"
			and part ~= "UIPanelButtonNoTooltipTemplate"
		then
			table.insert(keep, part)
		end
	end
	if table.getn(keep) == 0 then return nil end
	return table.concat(keep, ", ")
end

local function _fg_wrap_region(obj)
	if not obj or type(obj) ~= "table" then return obj end
	if obj.__fg_wrapped_region then return obj end
	obj.__fg_wrapped_region = 1
	if not obj.SetShown then
		obj.SetShown = function(self, on)
			if on then if self.Show then self:Show() end else if self.Hide then self:Hide() end end
		end
	end
	if not obj.SetColorTexture and obj.SetTexture then
		obj.SetColorTexture = function(self, r, g, b, a)
			self:SetTexture(r or 1, g or 1, b or 1, a or 1)
		end
	end
	return obj
end

local function _fg_wrap_script(kind, fn)
	if type(fn) ~= "function" then return fn end
	if kind == "OnEvent" then
		return function() fn(this, event, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9) end
	elseif kind == "OnUpdate" then
		return function() fn(this, arg1 or 0) end
	elseif kind == "OnClick" or kind == "OnMouseDown" or kind == "OnMouseUp" or kind == "OnDragStart" or kind == "OnDragStop" or kind == "OnKeyDown" or kind == "OnKeyUp" or kind == "OnChar" or kind == "OnValueChanged" then
		return function() fn(this, arg1, arg2) end
	end
	return function() fn(this, arg1, arg2, arg3, arg4) end
end

local function _fg_wrap_frame(frame, isSecureBtn)
	if not frame or type(frame) ~= "table" then return frame end
	if frame.__fg_wrapped then return frame end
	frame.__fg_wrapped = 1
	frame.__fg_attrs = {}

	if not frame.SetShown then
		frame.SetShown = function(self, on)
			if on then if self.Show then self:Show() end else if self.Hide then self:Hide() end end
		end
	end
	if not frame.SetIgnoreParentAlpha then frame.SetIgnoreParentAlpha = function() end end
	if not frame.SetIgnoreParentScale then frame.SetIgnoreParentScale = function() end end
	if not frame.RegisterForClicks then frame.RegisterForClicks = function() end end
	if not frame.SetAttribute then
		frame.SetAttribute = function(self, k, v)
			if not self.__fg_attrs then self.__fg_attrs = {} end
			self.__fg_attrs[k] = v
		end
	end
	if not frame.GetAttribute then
		frame.GetAttribute = function(self, k)
			return self.__fg_attrs and self.__fg_attrs[k] or nil
		end
	end
	if not frame.Execute then frame.Execute = function() end end
	if not frame.SetFrameRef then frame.SetFrameRef = function() end end
	if not frame.WrapScript then frame.WrapScript = function() end end
	if not frame.SetPropagateKeyboardInput then frame.SetPropagateKeyboardInput = function() end end
	if not frame.IsProtected then frame.IsProtected = function() return false end end
	if not frame.IsForbidden then frame.IsForbidden = function() return false end end
	if not frame.RegisterEvent and type(frame.RegisterEvent) ~= "function" then frame.RegisterEvent = function() end end
	if not frame.UnregisterEvent and type(frame.UnregisterEvent) ~= "function" then frame.UnregisterEvent = function() end end
	if not frame.RegisterUnitEvent then
		frame.RegisterUnitEvent = function(self, ev)
			if self.RegisterEvent and ev then self:RegisterEvent(ev) end
		end
	end
	if not frame.GetSize then
		frame.GetSize = function(self)
			return (self.GetWidth and self:GetWidth() or 0), (self.GetHeight and self:GetHeight() or 0)
		end
	end
	if not frame.SetSize then
		frame.SetSize = function(self, w, h)
			if self.SetWidth and w then self:SetWidth(w) end
			if self.SetHeight and h then self:SetHeight(h) end
		end
	end
	if not frame.SetPoint then frame.SetPoint = function() end end
	if not frame.SetScale then frame.SetScale = function() end end
	if not frame.SetClipsChildren then frame.SetClipsChildren = function() end end
	if not frame.SetUsingParentLevel then frame.SetUsingParentLevel = function() end end
	if not frame.SetFixedFrameLevel then frame.SetFixedFrameLevel = function() end end
	if not frame.SetFixedFrameStrata then frame.SetFixedFrameStrata = function() end end

	-- Wrap SetScript so modern (self, event, ...) / (self, elapsed) / (self, button) handlers receive Lua 5.0 globals.
	local origSetScript = frame.SetScript
	local origGetScript = frame.GetScript
	if origSetScript then
		frame.__fg_scripts = {}
		frame.SetScript = function(self, kind, fn)
			self.__fg_scripts[kind] = fn
			if isSecureBtn and kind == "OnClick" then
				local userFn = fn
				return origSetScript(self, kind, function()
					_fg_exec_secure(self)
					if userFn then userFn(this, arg1, arg2) end
				end)
			end
			if fn == nil then return origSetScript(self, kind, nil) end
			return origSetScript(self, kind, _fg_wrap_script(kind, fn))
		end
		frame.HookScript = function(self, kind, fn)
			if type(fn) ~= "function" then return end
			local prev = self.__fg_scripts and self.__fg_scripts[kind] or (origGetScript and origGetScript(self, kind))
			if prev then
				return self:SetScript(kind, function()
					local a = arg or {}
					prev(unpack(a))
					fn(unpack(a))
				end)
			end
			return self:SetScript(kind, fn)
		end
		if isSecureBtn then
			origSetScript(frame, "OnClick", function() _fg_exec_secure(this) end)
		end
	end

	-- Wrap CreateTexture / CreateFontString to attach SetColorTexture & SetShown.
	local origCreateTex = frame.CreateTexture
	if origCreateTex then
		frame.CreateTexture = function(self, name, layer, inherits, sublevel)
			return _fg_wrap_region(origCreateTex(self, name, layer, inherits))
		end
	end
	local origCreateFS = frame.CreateFontString
	if origCreateFS then
		frame.CreateFontString = function(self, name, layer, inherits)
			return _fg_wrap_region(origCreateFS(self, name, layer, inherits))
		end
	end
	return frame
end

if _orig_CreateFrame then
	CreateFrame = function(frameType, name, parent, template, id)
		local isSecure = template and (string.find(tostring(template), "SecureActionButtonTemplate", 1, 1) ~= nil)
		local cleanTpl = _fg_clean_template(template)
		local f
		local ok, res = pcall(_orig_CreateFrame, frameType, name, parent, cleanTpl, id)
		if ok and res then
			f = res
		else
			-- Fallback without template if a modern Blizzard template doesn't exist in 1.12.1.
			ok, res = pcall(_orig_CreateFrame, frameType, name, parent)
			f = ok and res or _orig_CreateFrame("Frame", name, parent)
		end
		return _fg_wrap_frame(f, isSecure)
	end
end
