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

-- Global unpack helper supporting (t, i, j) in pure Lua 5.0 (1.12.1's unpack ignores i, j).
function _fg_unpack(t, i, j)
	if type(t) ~= "table" then return end
	if i == nil and j == nil then return unpack(t) end
	local start = i or 1
	local finish = j or t.n or table.getn(t)
	if start > finish then return end
	if start == finish then return t[start] end
	return t[start], _fg_unpack(t, start + 1, finish)
end

-- Capture a vararg call's results (Lua 5.0 populates `arg` with `arg.n`).
function _fg_args(...)
	return arg or {}
end

-- Safe string method helpers emitted by port_addons_1120.py when needed.
if not string.match then
	string.match = function(s, pattern, init)
		if s == nil then return nil end
		local res = { string.find(tostring(s), pattern, init) }
		if res[1] == nil then return nil end
		if table.getn(res) > 2 then
			return _fg_unpack(res, 3)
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

-- Lua 5.1 globals missing in Lua 5.0 (keep `...` so Lua 5.0 creates the implicit `arg` table!)
if not print then
	print = function(...)
		local parts = {}
		local i
		local a = arg or {}
		local n = a.n or table.getn(a)
		for i = 1, n do
			table.insert(parts, tostring(a[i]))
		end
		local msg = table.concat(parts, " ")
		if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
			DEFAULT_CHAT_FRAME:AddMessage(msg)
		end
	end
end

if not select then
	select = function(index, ...)
		local a = arg or {}
		local n = a.n or table.getn(a)
		if index == "#" then return n end
		local idx = tonumber(index) or 1
		if idx < 0 then idx = n + idx + 1 end
		if idx < 1 or idx > n then return nil end
		return _fg_unpack(a, idx, n)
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
if not issecretvalue then issecretvalue = function() return false end end
if not GetMouseFoci then
	GetMouseFoci = function()
		local f = GetMouseFocus and GetMouseFocus()
		if f then return { f } end
		return {}
	end
end
if not GetCursorInfo then
	-- WoW 1.12.1 lacks GetCursorInfo(); track real native pickups/drops so Spellbook/Bag/ActionBar drags onto the Wheel work.
	local _fg_cursor = nil
	local function _fg_item_id(link)
		if type(link) ~= "string" then return nil end
		local _, _, id = string.find(link, "item:(%d+)")
		return id and tonumber(id) or nil
	end
	if type(PickupSpell) == "function" then
		local _orig = PickupSpell
		PickupSpell = function(slot, bookType)
			local r = { _orig(slot, bookType) }
			if slot and (not CursorHasSpell or CursorHasSpell()) then
				_fg_cursor = { "spell", slot, bookType or (BOOKTYPE_SPELL or "spell"), slot }
			end
			return _fg_unpack(r)
		end
	end
	if type(PickupContainerItem) == "function" then
		local _orig = PickupContainerItem
		PickupContainerItem = function(bag, slot)
			local link = GetContainerItemLink and GetContainerItemLink(bag, slot)
			local r = { _orig(bag, slot) }
			if bag and slot and (not CursorHasItem or CursorHasItem()) then
				_fg_cursor = { "item", _fg_item_id(link) or 0, link, bag, slot }
			end
			return _fg_unpack(r)
		end
	end
	if type(PickupInventoryItem) == "function" then
		local _orig = PickupInventoryItem
		PickupInventoryItem = function(slot)
			local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
			local r = { _orig(slot) }
			if slot and (not CursorHasItem or CursorHasItem()) then
				_fg_cursor = { "item", _fg_item_id(link) or 0, link }
			end
			return _fg_unpack(r)
		end
	end
	if type(PickupMacro) == "function" then
		local _orig = PickupMacro
		PickupMacro = function(idx)
			local r = { _orig(idx) }
			if idx then _fg_cursor = { "macro", idx } end
			return _fg_unpack(r)
		end
	end
	if type(PickupAction) == "function" then
		local _orig = PickupAction
		PickupAction = function(slot)
			local r = { _orig(slot) }
			if slot then _fg_cursor = { "action", slot } end
			return _fg_unpack(r)
		end
	end
	if type(ClearCursor) == "function" then
		local _orig = ClearCursor
		ClearCursor = function()
			_fg_cursor = nil
			return _orig()
		end
	end
	if type(PlaceAction) == "function" then
		local _orig = PlaceAction
		PlaceAction = function(slot)
			local r = { _orig(slot) }
			if not (CursorHasSpell and CursorHasSpell()) and not (CursorHasItem and CursorHasItem()) and not (CursorHasMacro and CursorHasMacro()) then
				_fg_cursor = nil
			end
			return _fg_unpack(r)
		end
	end
	if type(DropItemOnUnit) == "function" then
		local _orig = DropItemOnUnit
		DropItemOnUnit = function(unit)
			_fg_cursor = nil
			return _orig(unit)
		end
	end
	GetCursorInfo = function()
		if not _fg_cursor then return nil end
		local kind = _fg_cursor[1]
		if kind == "spell" and CursorHasSpell and not CursorHasSpell() then
			_fg_cursor = nil
			return nil
		elseif kind == "item" and CursorHasItem and not CursorHasItem() then
			_fg_cursor = nil
			return nil
		elseif kind == "macro" and CursorHasMacro and not CursorHasMacro() then
			_fg_cursor = nil
			return nil
		elseif kind == "action" and CursorHasSpell and CursorHasItem and CursorHasMacro then
			if not CursorHasSpell() and not CursorHasItem() and not CursorHasMacro() then
				_fg_cursor = nil
				return nil
			end
		end
		return _fg_cursor[1], _fg_cursor[2], _fg_cursor[3], _fg_cursor[4]
	end
end
if not GetCurrentKeyBoardFocus then
	GetCurrentKeyBoardFocus = function()
		if ChatEdit_GetActiveWindow then
			local ok, w = pcall(ChatEdit_GetActiveWindow)
			if ok and w then return w end
		end
		return nil
	end
end
if not GetCVarBool then
	GetCVarBool = function(k)
		if not GetCVar then return false end
		local ok, v = pcall(GetCVar, k)
		return ok and (v == "1" or v == 1 or v == true)
	end
end
if not GetCVarDefault then GetCVarDefault = function() return "0" end end
if not GetActiveQuestID then GetActiveQuestID = function() return 0 end end
if not GetAvailableQuestInfo then GetAvailableQuestInfo = function() return nil end end
if not GetActionBarPage then GetActionBarPage = function() return CURRENT_ACTIONBAR_PAGE or 1 end end
if not GetBonusBarIndex then
	GetBonusBarIndex = function()
		return 6 + (GetBonusBarOffset and GetBonusBarOffset() or 0)
	end
end
if not HasBonusActionBar then
	HasBonusActionBar = function()
		return (GetBonusBarOffset and GetBonusBarOffset() > 0) or false
	end
end
if not GetMultiCastTotemSpells then GetMultiCastTotemSpells = function() return nil end end
if not GetUIPanel then GetUIPanel = function() return nil end end
if not IsMouseButtonDown then IsMouseButtonDown = function() return false end end
if not IsFishingLoot then IsFishingLoot = function() return false end end
if not RegisterAttributeDriver then RegisterAttributeDriver = function() end end
if not SecureHandlerSetFrameRef then SecureHandlerSetFrameRef = function() end end
if not SecureHandlerWrapScript then SecureHandlerWrapScript = function() end end
if not ToggleProfessionsBook then ToggleProfessionsBook = function() end end
if not UpdateWindow then UpdateWindow = function() end end
if not GetBuybackItemLink then GetBuybackItemLink = function() return nil end end
if not ActionButton_UpdateRangeIndicator then ActionButton_UpdateRangeIndicator = function() end end
if not GameTooltip_ShowCompareItem then GameTooltip_ShowCompareItem = function() end end
if not IsInGroup then
	IsInGroup = function()
		return (GetNumPartyMembers and GetNumPartyMembers() > 0) or (GetNumRaidMembers and GetNumRaidMembers() > 0) or false
	end
end
if not IsInRaid then
	IsInRaid = function()
		return (GetNumRaidMembers and GetNumRaidMembers() > 0) or false
	end
end
if not GetNumGroupMembers then
	GetNumGroupMembers = function()
		if GetNumRaidMembers and GetNumRaidMembers() > 0 then return GetNumRaidMembers() end
		if GetNumPartyMembers and GetNumPartyMembers() > 0 then return GetNumPartyMembers() + 1 end
		return 0
	end
end
if not GetActionInfo then
	GetActionInfo = function(slot)
		if slot and HasAction and HasAction(slot) then
			return "action", slot
		end
		return nil
	end
end
if not GetInventoryItemCooldown then GetInventoryItemCooldown = function() return 0, 0, 0 end end
if not GetInventoryItemID then
	GetInventoryItemID = function(unit, slot)
		local link = GetInventoryItemLink and GetInventoryItemLink(unit or "player", slot)
		if not link then return nil end
		local _, _, id = string.find(link, "item:(%d+)")
		return tonumber(id)
	end
end
if not GetItemIcon then
	GetItemIcon = function(id)
		if GetItemInfo then
			local _, _, _, _, _, _, _, _, _, tex = GetItemInfo(id)
			return tex
		end
		return nil
	end
end
if not GetQuestDifficultyColor then
	GetQuestDifficultyColor = function(level)
		if GetDifficultyColor then return GetDifficultyColor(level) end
		return { r = 1, g = 0.82, b = 0 }
	end
end
if not IsMounted then IsMounted = function() return false end end
if not SpellCanTargetItem then SpellCanTargetItem = function() return false end end
if not UnitCastingInfo then UnitCastingInfo = function() return nil end end
if not UnitGUID then UnitGUID = function() return nil end end
if not UnitIsGameObject then UnitIsGameObject = function() return false end end

-- WoW 1.12.1 has none of the modern interaction queries Context.lua uses; approximate them from what 1.12.1 has.
-- Interact/loot reach: CheckInteractDistance(unit, 2) is the 11.11 yard trade/inspect ring, the closest check 1.12.1 offers.
if not UnitIsInInteractRange then
	UnitIsInInteractRange = function(unit)
		if not unit or not UnitExists or not UnitExists(unit) then return false end
		if CheckInteractDistance then
			local ok, yes = pcall(CheckInteractDistance, unit, 2)
			if ok then return yes and true or false end
		end
		return false
	end
end
-- A dead, non-player, non-friendly unit is a corpse worth a LootAll icon (the client refuses if it was already looted).
if not UnitHasLootInteraction then
	UnitHasLootInteraction = function(unit)
		if not unit or not UnitExists or not UnitExists(unit) then return false end
		if not (UnitIsDead and UnitIsDead(unit)) then return false end
		if UnitIsPlayer and UnitIsPlayer(unit) then return false end
		if UnitIsFriend and UnitIsFriend("player", unit) then return false end
		return true
	end
end
-- A living non-player NPC: friendly, or neutral (reaction 4, merchants and quest givers).
if not UnitIsInteractable then
	UnitIsInteractable = function(unit)
		if not unit or not UnitExists or not UnitExists(unit) then return false end
		if UnitIsDead and UnitIsDead(unit) then return false end
		if UnitIsPlayer and UnitIsPlayer(unit) then return false end
		if UnitIsFriend and UnitIsFriend("player", unit) then return true end
		if UnitReaction and UnitReaction(unit, "player") == 4 then return true end
		return false
	end
end

-- WoW 1.12.1 has no secure state drivers, so evaluate the macro conditionals ourselves (polled at 5 Hz).
-- Supported: combat/nocombat, pet/nopet, group/solo, and @unit with exists/noexists/harm/help/dead/alive.
-- Unknown conditions (vehicleui, petbattle, overridebar, channeling, ...) read false, so the next clause is used.
if not RegisterStateDriver then
	local fgDrivers = {}
	local fgDriverFrame
	local function fgInCombat()
		if UnitAffectingCombat then return not not UnitAffectingCombat("player") end
		if InCombatLockdown then return not not InCombatLockdown() end
		return false
	end
	local function fgPetAlive() return (UnitExists and UnitExists("pet")) and true or false end
	local function fgGrouped()
		local p = GetNumPartyMembers and GetNumPartyMembers() or 0
		local r = GetNumRaidMembers and GetNumRaidMembers() or 0
		return p > 0 or r > 0
	end
	local function fgCondToken(token, unit)
		if token == "combat" then return fgInCombat()
		elseif token == "nocombat" then return not fgInCombat()
		elseif token == "pet" then return fgPetAlive()
		elseif token == "nopet" then return not fgPetAlive()
		elseif token == "group" or token == "party" then return fgGrouped()
		elseif token == "solo" then return not fgGrouped()
		elseif token == "exists" then return (UnitExists and UnitExists(unit)) and true or false
		elseif token == "noexists" then return not (UnitExists and UnitExists(unit))
		elseif token == "harm" then return (UnitExists and UnitExists(unit) and UnitCanAttack and UnitCanAttack("player", unit)) and true or false
		elseif token == "help" then return (UnitExists and UnitExists(unit) and UnitIsFriend and UnitIsFriend("player", unit)) and true or false
		elseif token == "dead" then return (UnitExists and UnitExists(unit) and UnitIsDead and UnitIsDead(unit)) and true or false
		elseif token == "alive" then return (UnitExists and UnitExists(unit) and not (UnitIsDead and UnitIsDead(unit))) and true or false
		elseif string.find(token, "^channeling:") then
			local name = string.sub(token, 12)
			if name == "" or not IsAutoRepeatSpell then return false end
			local ok, r = pcall(IsAutoRepeatSpell, name)
			return (ok and r) and true or false
		elseif string.find(token, "^bar:") then
			local n = tonumber(string.sub(token, 5))
			return (n ~= nil and GetActionBarPage and GetActionBarPage() == n) and true or false
		elseif token == "shapeshift" then
			local f = GetShapeshiftForm and GetShapeshiftForm()
			return (f and f > 0) and true or false
		end
		return false
	end
	local function fgCondGroup(group, unit)
		if group == "" then return true, unit end
		local ok, u = true, unit
		local tok
		for tok in string.gfind(group, "[^,]+") do
			tok = string.gsub(tok, "^%s*(.-)%s*$", "%1")
			if string.sub(tok, 1, 1) == "@" then
				u = string.sub(tok, 2)
			elseif tok ~= "" then
				if not fgCondToken(tok, u or "target") then ok = false end
			end
		end
		return ok, u
	end
	local function fgEvalDriver(values)
		local raw = tostring(values or "")
		if raw == "show" or raw == "hide" then return raw end
		local clause
		for clause in string.gfind(raw, "[^;]+") do
			local rest = clause
			local ok, unit = true, "target"
			while ok do
				local s, e = string.find(rest, "^%s*%[([^%]]*)%]")
				if not s then break end
				local group = string.sub(rest, s, e)
				group = string.gsub(group, "^%s*%[", "")
				group = string.gsub(group, "%]%s*$", "")
				local pass
				pass, unit = fgCondGroup(group, unit)
				if not pass then ok = false end
				rest = string.sub(rest, e + 1)
			end
			if ok then
				local value = string.gsub(rest, "^%s*(.-)%s*$", "%1")
				if value ~= "" then return value end
			end
		end
		return nil
	end
	local function fgApplyDriver(entry)
		local value = fgEvalDriver(entry.values)
		if value == nil or value == entry.last then return end
		entry.last = value
		local frame, state = entry.frame, entry.state
		if state == "visibility" then
			if frame.SetShown then frame:SetShown(value == "show")
			elseif value == "show" and frame.Show then frame:Show()
			elseif value == "hide" and frame.Hide then frame:Hide() end
		elseif frame.SetAttribute then
			local key = "state-" .. state
			frame:SetAttribute(key, value)
			local hook = frame.__fg_scripts and frame.__fg_scripts["OnAttributeChanged"]
			if hook then pcall(hook, frame, key, value) end
		end
	end
	local function fgDriverTick()
		local i
		for i = 1, table.getn(fgDrivers) do
			local entry = fgDrivers[i]
			if entry.frame then pcall(fgApplyDriver, entry) end
		end
	end
	RegisterStateDriver = function(frame, state, values)
		if not (frame and state) then return end
		local i
		for i = 1, table.getn(fgDrivers) do
			if fgDrivers[i].frame == frame and fgDrivers[i].state == state then
				fgDrivers[i].values, fgDrivers[i].last = values, nil
				fgApplyDriver(fgDrivers[i])
				return
			end
		end
		local entry = { frame = frame, state = state, values = values }
		-- Lua 5.0: table.remove sets t.n and caches sizes; raw index appends do not update them.
		-- Mixing them strands entries and makes table.remove a no-op inside `while fgDrivers[i]` (infinite loop on login).
		table.insert(fgDrivers, entry)
		fgApplyDriver(entry)
		if not fgDriverFrame then
			fgDriverFrame = CreateFrame("Frame")
			local acc = 0
			fgDriverFrame:SetScript("OnUpdate", function(_, elapsed)
				acc = acc + (elapsed or 0)
				if acc < 0.2 then return end
				acc = 0
				fgDriverTick()
			end)
		end
	end
	if not UnregisterStateDriver then
		UnregisterStateDriver = function(frame, state)
			local i = 1
			while fgDrivers[i] do
				if fgDrivers[i].frame == frame and (not state or fgDrivers[i].state == state) then
					table.remove(fgDrivers, i)
				else
					i = i + 1
				end
			end
		end
	end
end
if not UnregisterStateDriver then UnregisterStateDriver = function() end end
if not CreateColor then
	CreateColor = function(r, g, b, a)
		return {
			r = r or 1, g = g or 1, b = b or 1, a = a or 1,
			GetRGBA = function(self) return self.r, self.g, self.b, self.a end,
			GetRGB = function(self) return self.r, self.g, self.b end,
		}
	end
end
-- NOTE: WoW 1.12.1 does not implement the "scriptMemory" CVar; calling SetCVar("scriptMemory", "0")
-- silently fails (pcall swallows it) and does not raise the 48 MB add-on memory cap.
-- pfQuest / pfQuest-turtle have been removed from the FULL-UI bundle in addon-v22 to avoid
-- AddOn-loading stalls and OOM on 1.12.1.

if not SOUNDKIT then SOUNDKIT = {} end
-- Populate common Retail SOUNDKIT constants with WoW 1.12.1 sound strings (fixes ModernSpellBook PlaySound(nil) abort).
do
	local _sk = {
		IG_SPELLBOOK_OPEN = "igSpellBookOpen",
		IG_SPELLBOOK_CLOSE = "igSpellBookClose",
		IG_ABILITY_PAGE_TURN = "igAbilityPageTurn",
		IG_MAINMENU_OPEN = "igMainMenuOpen",
		IG_MAINMENU_CLOSE = "igMainMenuClose",
		IG_MAINMENU_OPTION = "igMainMenuOption",
		IG_MAINMENU_OPTION_CHECKBOX_ON = "igMainMenuOptionCheckBoxOn",
		IG_MAINMENU_OPTION_CHECKBOX_OFF = "igMainMenuOptionCheckBoxOff",
		IG_CHARACTER_INFO_OPEN = "igCharacterInfoOpen",
		IG_CHARACTER_INFO_CLOSE = "igCharacterInfoClose",
		IG_CHARACTER_INFO_TAB = "igCharacterInfoTab",
		IG_QUEST_LIST_OPEN = "igQuestListOpen",
		IG_QUEST_LIST_CLOSE = "igQuestListClose",
		IG_MINIMAP_OPEN = "igMiniMapOpen",
		IG_MINIMAP_CLOSE = "igMiniMapClose",
		IG_MINIMAP_ZOOM_IN = "igMiniMapZoomIn",
		IG_MINIMAP_ZOOM_OUT = "igMiniMapZoomOut",
		U_CHAT_SCROLL_BUTTON = "uChatScrollButton",
		GS_TITLE_OPTION_OK = "gsTitleOptionOK",
	}
	for k, v in pairs(_sk) do
		if SOUNDKIT[k] == nil then SOUNDKIT[k] = v end
	end
end
if type(PlaySound) == "function" then
	local _origPlaySound = PlaySound
	PlaySound = function(sound, ...)
		if sound == nil or sound == "" or type(sound) == "number" then return end
		return pcall(_origPlaySound, sound, _fg_unpack(arg or {}))
	end
end
if not securecall then
	securecall = function(fn, ...)
		if type(fn) == "string" then fn = getglobal(fn) end
		if type(fn) ~= "function" then return nil end
		local res = { pcall(fn, _fg_unpack(arg or {})) }
		if res[1] then
			local out = {}
			for i = 2, table.getn(res) do table.insert(out, res[i]) end
			return _fg_unpack(out, 1, table.getn(out))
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
		tbl[name] = function(...)
			local a = arg or {}
			local ret = { orig(_fg_unpack(a)) }
			pcall(fn, _fg_unpack(a))
			return _fg_unpack(ret)
		end
	end
end

-- Override binding shims (1.12.1 lacks SetOverrideBinding; map them onto SetBinding + proxy buttons).
-- Original SetOverrideBindingClick(owner, prio, key, buttonName, arg) passes arg as the click's button
-- (e.g. ForeverGo Control.lua passes the command name); vanilla CLICK bindings cannot carry it, so a
-- hidden proxy button forwards arg to the target's OnClick.
local _fg_bindings, _fg_bindSeq = {}, 0
local function _fg_getBindingAction(key)
	if GetBindingAction then
		local ok, action = pcall(GetBindingAction, key)
		if ok then return action end
	end
	return nil
end
local function _fg_setBinding(owner, key, action)
	if not (SetBinding and key) then return end
	if _fg_bindings[key] == nil then
		_fg_bindings[key] = { owner = owner, prev = _fg_getBindingAction(key) }
	elseif owner ~= nil then
		_fg_bindings[key].owner = owner
	end
	pcall(SetBinding, key, action)
end
local function _fg_clearBindings(owner)
	local key
	for key, rec in pairs(_fg_bindings) do
		if rec.owner == owner or owner == nil then
			local prev = rec.prev
			if prev and prev ~= "" then pcall(SetBinding, key, prev) else pcall(SetBinding, key, nil) end
			_fg_bindings[key] = nil
		end
	end
end
local function _fg_bindProxy(buttonName, arg)
	if arg == nil then return buttonName end
	_fg_bindSeq = _fg_bindSeq + 1
	local pid = "ForeverGoBindProxy" .. tostring(_fg_bindSeq)
	local creator = _orig_CreateFrame or CreateFrame
	local ok, proxy = pcall(creator, "Button", pid, UIParent)
	if not (ok and proxy) then return buttonName end
	proxy:SetScript("OnClick", function()
		local target = type(buttonName) == "string" and getglobal(buttonName) or buttonName
		if not target then return end
		if target.__fg_scripts and target.__fg_scripts["OnClick"] then
			pcall(target.__fg_scripts["OnClick"], target, arg)
		elseif target.Click then
			pcall(target.Click, target, arg)
		elseif target.OnClick then
			pcall(target.OnClick, target, arg)
		end
	end)
	return pid
end
if not SetOverrideBinding then
	SetOverrideBinding = function(owner, isPriority, key, command)
		if key and command then _fg_setBinding(owner, key, command) end
	end
end
if not ClearOverrideBindings then
	ClearOverrideBindings = function(owner) _fg_clearBindings(owner) end
end
if not SetOverrideBindingClick then
	SetOverrideBindingClick = function(owner, isPriority, key, buttonName, mouseButton)
		if not (key and buttonName) then return end
		_fg_setBinding(owner, key, "CLICK " .. tostring(_fg_bindProxy(buttonName, mouseButton)))
	end
end
if not SetOverrideBindingSpell then SetOverrideBindingSpell = function() end end
if not SetOverrideBindingItem then SetOverrideBindingItem = function() end end
if not SetOverrideBindingMacro then SetOverrideBindingMacro = function() end end
if not GetPhysicalScreenSize then
	GetPhysicalScreenSize = function()
		if GetCVar then
			local ok, res = pcall(GetCVar, "gxResolution")
			if ok and type(res) == "string" then
				local _, _, rw, rh = string.find(res, "(%d+)x(%d+)")
				rw, rh = tonumber(rw), tonumber(rh)
				if rw and rh and rw > 0 and rh > 0 then return rw, rh end
			end
		end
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
		LoadAddOn = function(name)
			if EnableAddOn then pcall(EnableAddOn, name) end
			if LoadAddOn then return LoadAddOn(name) end
			return nil, "MISSING"
		end,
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
		SetTempCVar = function(k, v) if SetCVar then return pcall(SetCVar, k, v) end end,
		RemoveTempCVar = function() end,
	}
end

-- C_Item / C_Spell / C_Container / C_UnitAuras / C_GossipInfo / C_QuestLog / C_Map / C_GamePad / Enum shims
-- Item lookups on 1.12.1: C_Item.GetItemCount / GetItemCooldown have no classic API, so scan the bags (cached 0.5 s).
local _fg_itemScanCache, _fg_itemScanAt = {}, {}
local function _fg_itemID(x)
	if type(x) == "number" then return x end
	if type(x) == "string" then
		local _, _, id = string.find(x, "item:(%d+)")
		if id then return tonumber(id) end
		return tonumber(x)
	end
	return nil
end
local function _fg_scanItem(itemId)
	if type(itemId) ~= "number" then return nil end
	local now = GetTime and GetTime() or 0
	local cached = _fg_itemScanCache[itemId]
	if cached and (now - (_fg_itemScanAt[itemId] or 0)) < 0.5 then return cached end
	local total, bag, slot = 0, nil, nil
	local b
	for b = 0, 4 do
		local n = GetContainerNumSlots and GetContainerNumSlots(b) or 0
		local i
		for i = 1, n do
			local link = GetContainerItemLink and GetContainerItemLink(b, i)
			if link then
				local _, _, id = string.find(link, "item:(%d+)")
				if tonumber(id) == itemId then
					if not bag then bag, slot = b, i end
					local _, count = GetContainerItemInfo(b, i)
					total = total + (tonumber(count) or 1)
				end
			end
		end
	end
	local res = { count = total, bag = bag, slot = slot }
	_fg_itemScanCache[itemId] = res
	_fg_itemScanAt[itemId] = now
	return res
end
-- Spell lookups on 1.12.1: GetSpellName/GetSpellTexture take spellbook slot indexes, so resolve IDs through GetSpellInfo
-- (which accepts a spell ID for a spell in the book) and cache the answer.
local _fg_spellCache, _fg_slotCache = {}, {}
local function _fg_spellLookup(id)
	if type(id) ~= "number" then return nil end
	local c = _fg_spellCache[id]
	if c then return c end
	if GetSpellInfo then
		local ok, n, rank, icon = pcall(GetSpellInfo, id)
		if ok and n and type(n) == "string" and not string.find(n, "^%d+$") then
			c = { name = n, tex = icon }
			_fg_spellCache[id] = c
			return c
		end
	end
	return nil
end
local function _fg_spellName(id)
	if type(id) == "string" then return id end
	local c = _fg_spellLookup(id)
	return c and c.name or nil
end
local function _fg_spellTex(id)
	if type(id) == "string" then
		if GetSpellInfo then
			local ok, n, rank, icon = pcall(GetSpellInfo, id)
			if ok and icon then return icon end
		end
		return nil
	end
	local c = _fg_spellLookup(id)
	return c and c.tex or nil
end
local function _fg_attackSlot()
	if not IsAttackAction then return nil end
	local i
	for i = 1, 120 do
		if HasAction and HasAction(i) then
			local ok, atk = pcall(IsAttackAction, i)
			if ok and atk then return i end
		end
	end
	return nil
end
-- The action slot holding this spell (matched by icon; 1.12.1 has no action-slot spell ID API).
local function _fg_findActionSlot(spell)
	if type(spell) ~= "number" and type(spell) ~= "string" then return nil end
	if spell == 6603 or spell == "Attack" then return _fg_attackSlot() end
	local now = GetTime and GetTime() or 0
	local cached = _fg_slotCache[spell]
	if cached and (now - (cached.at or 0)) < 1 then return cached.slot end
	local tex = _fg_spellTex(spell)
	local slot
	if tex and GetActionTexture then
		local i
		for i = 1, 120 do
			if HasAction and HasAction(i) and GetActionTexture(i) == tex then
				slot = i
				break
			end
		end
	end
	_fg_slotCache[spell] = { slot = slot, at = now }
	return slot
end
if not C_Item then
	C_Item = {
		GetItemInfo = function(x) if GetItemInfo then return GetItemInfo(x) end end,
		GetItemInfoInstant = function(x)
			if type(x) == "number" then return x end
			if type(x) == "string" then
				local _, _, id = string.find(x, "item:(%d+)")
				if id then return tonumber(id) end
			end
			return nil
		end,
		GetItemNameByID = function(x) if GetItemInfo then return (GetItemInfo(x)) end end,
		GetItemSpell = function(x)
			local id = _fg_itemID(x)
			if id then
				local name = GetItemInfo and GetItemInfo(id)
				if name then return name end
			end
			return nil
		end,
		GetItemIconByID = function(x)
			local id = _fg_itemID(x)
			if not id then return nil end
			if GetItemInfo then
				local n, link, q, il, rl, cl, sub, ms, es, tex = GetItemInfo(id)
				if tex then return tex end
			end
			local res = _fg_scanItem(id)
			if res and res.bag and GetContainerItemInfo then
				local tex = GetContainerItemInfo(res.bag, res.slot)
				if tex then return tex end
			end
			if GetInventoryItemLink then
				local i
				for i = 1, 19 do
					local link = GetInventoryItemLink("player", i)
					if link then
						local _, _, got = string.find(link, "item:(%d+)")
						if tonumber(got) == id then return GetInventoryItemTexture("player", i) end
					end
				end
			end
			return nil
		end,
		GetItemCount = function(x)
			local res = _fg_scanItem(_fg_itemID(x))
			if res then return res.count end
			return 0
		end,
		GetItemCooldown = function(x)
			local res = _fg_scanItem(_fg_itemID(x))
			if res and res.bag and GetContainerItemCooldown then
				local start, dur, enable = GetContainerItemCooldown(res.bag, res.slot)
				return start or 0, dur or 0, enable or 0
			end
			return 0, 0, 0
		end,
		IsEquippableItem = function() return false end,
		IsEquippedItem = function(x)
			local id = _fg_itemID(x)
			if not id or not GetInventoryItemLink then return false end
			local i
			for i = 1, 19 do
				local link = GetInventoryItemLink("player", i)
				if link then
					local _, _, got = string.find(link, "item:(%d+)")
					if tonumber(got) == id then return true end
				end
			end
			return false
		end,
		IsHarmfulItem = function() return false end,
		IsUsableItem = function(x)
			local res = _fg_scanItem(_fg_itemID(x))
			if res and res.count > 0 then return true, false end
			return false, false
		end,
		DoesItemExistByID = function() return false end,
		PickupItem = function() end,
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
			return _fg_spellTex(id)
		end,
		GetSpellCooldown = function(id)
			local start, dur, en = 0, 0, 1
			local name = type(id) == "string" and id or _fg_spellName(id)
			if GetSpellCooldown then
				if name and name ~= "" and not string.find(name, "^%d+$") then
					local ok, s, d, e = pcall(GetSpellCooldown, name)
					if ok then start, dur, en = s or 0, d or 0, e or 1 end
				end
				if (not dur or dur == 0) and type(id) == "number" then
					local ok, s, d, e = pcall(GetSpellCooldown, id, BOOKTYPE_SPELL or "spell")
					if ok and d and d > (dur or 0) then start, dur, en = s or 0, d, e or 1 end
				end
			end
			if not dur or dur == 0 then
				local slot = _fg_findActionSlot(id)
				if slot and GetActionCooldown then
					local ok, s, d = pcall(GetActionCooldown, slot)
					if ok and d and d > 0 then start, dur = s or 0, d end
				end
			end
			return { startTime = start or 0, duration = dur or 0, isEnabled = (en ~= 0) and 1 or 0, modRate = 1 }
		end,
		IsSpellUsable = function(id)
			local name = type(id) == "string" and id or _fg_spellName(id)
			if name and name ~= "" and not string.find(name, "^%d+$") and IsUsableSpell then
				local ok, usable, noMana = pcall(IsUsableSpell, name)
				if ok and (usable ~= nil or noMana ~= nil) then
					return (usable and usable ~= 0) and true or false, (noMana and noMana ~= 0) and true or false
				end
			end
			return true, false
		end,
		IsSpellInRange = function(id, unit)
			local slot = _fg_findActionSlot(id)
			if slot and IsActionInRange then
				local ok, r = pcall(IsActionInRange, slot)
				if ok then return r end
			end
			return nil
		end,
		IsSpellHarmful = function() return false end,
		IsSpellDataCached = function() return true end,
		IsCurrentSpell = function(id)
			local slot = _fg_findActionSlot(id)
			if slot and IsCurrentAction then
				local ok, cur = pcall(IsCurrentAction, slot)
				if ok then return cur and true or false end
			end
			return false
		end,
		IsAutoAttackSpell = function(id) return id == 6603 or id == "Attack" end,
		IsAutoRepeatSpell = function(id)
			local slot = _fg_findActionSlot(id)
			if slot and IsAutoRepeatAction then
				local ok, rep = pcall(IsAutoRepeatAction, slot)
				if ok then return rep and true or false end
			end
			return false
		end,
		GetSpellName = function(id)
			if type(id) == "string" then return id end
			local name = _fg_spellName(id)
			if name then return name end
			if GetSpellName then
				local ok, n = pcall(GetSpellName, id, BOOKTYPE_SPELL or "spell")
				if ok and n and not string.find(tostring(n), "^%d+$") then return n end
			end
			return tostring(id or "")
		end,
		GetSpellSubtext = function() return "" end,
		GetSpellDescription = function() return "" end,
		GetSpellPowerCost = function() return {} end,
		GetAuraStatChanges = function() return nil end,
		GetBaseSpell = function(id) return id end,
		GetOverrideSpell = function(id) return id end,
		GetTargetSpellID = function() return nil end,
		TargetSpellIsEnchanting = function() return false end,
		RequestLoadSpellData = function() end,
		IsSpellPassive = function() return false end,
		PickupSpell = function(id) if PickupSpell then return PickupSpell(id, BOOKTYPE_SPELL or "spell") end end,
	}
end
if not C_SpellBook then
	C_SpellBook = {
		IsSpellInSpellBook = function() return false end,
		IsSpellKnownOrInSpellBook = function() return false end,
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
			local ok, name, rank = pcall(GetSpellName, slot, BOOKTYPE_SPELL or "spell")
			if not (ok and name) then return nil end
			local tok, icon = pcall(GetSpellTexture, slot, BOOKTYPE_SPELL or "spell")
			return { itemType = 1, name = name, subName = rank, iconID = tok and icon or nil, spellID = slot, actionID = slot, isPassive = false, isOffSpec = false }
		end,
		GetSpellBookItemName = function(slot)
			if GetSpellName then
				local ok, name = pcall(GetSpellName, slot, BOOKTYPE_SPELL or "spell")
				if ok then return name end
			end
		end,
		GetSpellBookItemTexture = function(slot)
			if GetSpellTexture then
				local ok, tex = pcall(GetSpellTexture, slot, BOOKTYPE_SPELL or "spell")
				if ok then return tex end
			end
		end,
		PickupSpellBookItem = function(slot) if PickupSpell then return pcall(PickupSpell, slot, BOOKTYPE_SPELL or "spell") end end,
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
		GetItemCooldown = function(item)
			if C_Item and C_Item.GetItemCooldown then return C_Item.GetItemCooldown(item) end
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
		GetContainerItemQuestInfo = function() return { isQuestItem = false } end,
		ContainerIDToInventoryID = function(id) return ContainerIDToInventoryID and ContainerIDToInventoryID(id) or nil end,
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
		GetPlayerAuraBySpellID = function() return nil end,
	}
end
-- Vanilla 1.12.1 gossip quest lists: interleaved title, level pairs; select takes the index.
local function _fg_gossipPairs(getter)
	local out = {}
	if not getter then return out end
	local r = _fg_args(pcall(getter))
	if not r[1] then return out end
	local total = (r.n or 1) - 1
	local k = 1
	while k * 2 + 1 <= total + 1 do
		local title, level = r[k * 2], r[k * 2 + 1]
		if title and title ~= "" then out[k] = { questID = k, title = title, level = level, isComplete = true } end
		k = k + 1
	end
	return out
end
local function _fg_gossipOptions()
	local out = {}
	if not GetGossipOptions then return out end
	local r = _fg_args(pcall(GetGossipOptions))
	if not r[1] then return out end
	local total = (r.n or 1) - 1
	local k = 1
	while k * 2 + 1 <= total + 1 do
		local text, icon = r[k * 2], r[k * 2 + 1]
		if text then out[k] = { name = text, icon = icon, index = k } end
		k = k + 1
	end
	return out
end
if not C_GossipInfo then
	C_GossipInfo = {
		GetOptions = _fg_gossipOptions,
		GetAvailableQuests = function() return _fg_gossipPairs(GetGossipAvailableQuests) end,
		GetActiveQuests = function() return _fg_gossipPairs(GetGossipActiveQuests) end,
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
		AddQuestWatch = function(id)
			local i = GetQuestLogIndexByID and GetQuestLogIndexByID(id)
			if i and type(AddQuestWatch) == "function" then return AddQuestWatch(i) end
		end,
		RemoveQuestWatch = function(id)
			local i = GetQuestLogIndexByID and GetQuestLogIndexByID(id)
			if i and type(RemoveQuestWatch) == "function" then return RemoveQuestWatch(i) end
		end,
		IsComplete = function() return false end,
		IsOnQuest = function() return false end,
		GetQuestObjectives = function() return {} end,
		GetQuestWatchType = function(id)
			local i = GetQuestLogIndexByID and GetQuestLogIndexByID(id)
			if i and IsQuestWatched and IsQuestWatched(i) then return 1 end
			return nil
		end,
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
	C_ActionBar = {
		HasSpellActionButtons = function() return false end,
		FindSpellActionButtons = function() return {} end,
		GetMultiCastBarIndex = function() return 1 end,
		PickupAction = function(slot) if PickupAction then return PickupAction(slot) end end,
		HasAction = function(slot) return HasAction and HasAction(slot) or false end,
		GetActionTexture = function(slot) return GetActionTexture and GetActionTexture(slot) or nil end,
		GetActionCooldown = function(slot)
			if GetActionCooldown then return GetActionCooldown(slot) end
			return 0, 0, 0
		end,
		IsUsableAction = function(slot)
			if IsUsableAction then return IsUsableAction(slot) end
			return true, false
		end,
		IsActionInRange = function(slot)
			if IsActionInRange then return IsActionInRange(slot) end
			return nil
		end,
		IsCurrentAction = function(slot) return IsCurrentAction and IsCurrentAction(slot) or false end,
		GetActionCount = function(slot) return GetActionCount and GetActionCount(slot) or 0 end,
		GetActionText = function(slot) return GetActionText and GetActionText(slot) or nil end,
	}
end
if not C_Macro then C_Macro = {} end
if not C_PetJournal then C_PetJournal = { GetNumPets = function() return 0, 0 end } end
if not C_PetInfo then C_PetInfo = { IsPetOrderMoveToPending = function() return false end } end
if not C_MountJournal then
	C_MountJournal = {
		GetMountIDs = function() return {} end,
		GetMountInfoByID = function() return nil end,
		GetMountFromSpell = function() return nil end,
		SummonByID = function() end,
	}
end
if not C_EditMode then
	C_EditMode = {
		GetLayouts = function() return { layouts = {} } end,
		ConvertLayoutInfoToString = function() return "" end,
	}
end
if not C_Bank then C_Bank = { FetchNumPurchasedBankTabs = function() return 0 end } end
if not C_PaperDollInfo then
	C_PaperDollInfo = {
		GetInventorySlotInfo = function(name) if GetInventorySlotInfo then return GetInventorySlotInfo(name) end return nil, nil end,
		GetTemporaryEnchantmentInfo = function() return nil end,
	}
end
if not C_Sound then C_Sound = { GetSoundScaledVolume = function() return 1 end } end
if not C_SuperTrack then
	C_SuperTrack = {
		GetSuperTrackedQuestID = function() return nil end,
		SetSuperTrackedQuestID = function() end,
	}
end
if not C_Texture then C_Texture = { GetAtlasInfo = function() return nil end } end
if not C_TooltipInfo then
	C_TooltipInfo = {
		GetBagItem = function() return nil end,
		GetInventoryItem = function() return nil end,
	}
end
if not C_ToyBox then C_ToyBox = { GetToyFromIndex = function() return nil end } end
if not C_TradeSkillUI then C_TradeSkillUI = { GetBaseProfessionInfo = function() return nil end } end
if not Enum then
	Enum = {
		ItemQuality = { Poor = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Artifact = 6, Heirloom = 7 },
		SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 3, Flyout = 4 },
		SpellBookSpellBank = { Player = 0, Pet = 1 },
		BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, Bank = -1 },
		PowerType = { Mana = 0, Rage = 1, Focus = 2, Energy = 3, Happiness = 4 },
	}
end

-- Track auto-attack state on WoW 1.12.1 so /startattack and /stopattack don't accidentally toggle off/on.
local _fg_auto_attacking = false
if _orig_CreateFrame then
	local ok, atkFrame = pcall(_orig_CreateFrame, "Frame", "ForeverGoAttackTrackFrame")
	if ok and atkFrame then
		atkFrame:RegisterEvent("PLAYER_ENTER_COMBAT")
		atkFrame:RegisterEvent("PLAYER_LEAVE_COMBAT")
		atkFrame:RegisterEvent("PLAYER_DEAD")
		atkFrame:SetScript("OnEvent", function()
			if event == "PLAYER_ENTER_COMBAT" then
				_fg_auto_attacking = true
			else
				_fg_auto_attacking = false
			end
		end)
	end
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
	elseif t == "click" then
		local target = attrs["clickbutton"] or attrs["clickbutton1"]
		if type(target) == "string" then target = getglobal(target) end
		if target then
			if target.Click then
				pcall(target.Click, target)
			elseif target.__fg_scripts and target.__fg_scripts["OnClick"] then
				pcall(target.__fg_scripts["OnClick"], target, "LeftButton")
			end
		end
	elseif t == "macro" then
		local txt = attrs["macrotext"] or attrs["macrotext1"]
		if txt then
			local function _fg_call(label, fn, a1)
				if not fn then return end
				local ok, err
				if a1 ~= nil then
					ok, err = pcall(fn, a1)
				else
					ok, err = pcall(fn)
				end
				if not ok and DEFAULT_CHAT_FRAME then
					DEFAULT_CHAT_FRAME:AddMessage("|cffff4040FG Action (" .. label .. "):|r " .. tostring(err))
				end
			end
			local line
			for line in string.gfind(tostring(txt), "[^\r\n]+") do
				line = string.gsub(line, "^%s*(.-)%s*$", "%1")
				if line == "" then
					-- skip blank line
				elseif string.find(line, "^/click%s+") then
					local rest = string.gsub(line, "^/click%s+", "")
					local _, _, fname = string.find(rest, "^([^%s]+)")
					local f = fname and getglobal(fname)
					if f then
						if f.Click then pcall(f.Click, f)
						elseif f.__fg_scripts and f.__fg_scripts["OnClick"] then pcall(f.__fg_scripts["OnClick"], f, "LeftButton") end
					end
				elseif string.find(line, "^/cast%s+") and CastSpellByName then
					_fg_call("/cast", CastSpellByName, string.gsub(line, "^/cast%s+", ""))
				elseif string.find(line, "^/targetenemy") and TargetNearestEnemy then
					-- Support official SOFT_ATTACK "/targetenemy [@softenemy,noexists]" safely on 1.12.1.
					if string.find(line, "noexists", 1, true) then
						if not (UnitExists and UnitExists("target")) then
							_fg_call("/targetenemy", TargetNearestEnemy)
							if UnitExists and not UnitExists("target") then _fg_call("/targetenemy", TargetNearestEnemy, 1) end
						end
					else
						local hadTarget = UnitExists and UnitExists("target")
						_fg_call("/targetenemy", TargetNearestEnemy)
						-- If no target was selected before and front cone found nothing, scan reverse once.
						if not hadTarget and UnitExists and not UnitExists("target") then
							_fg_call("/targetenemy", TargetNearestEnemy, 1)
						end
					end
				elseif string.find(line, "^/targetfriend") and TargetNearestFriend then
					_fg_call("/targetfriend", TargetNearestFriend)
				elseif string.find(line, "^/cleartarget") and ClearTarget then
					_fg_call("/cleartarget", ClearTarget)
				elseif string.find(line, "^/target%s+") and TargetByName then
					_fg_call("/target", TargetByName, string.gsub(line, "^/target%s+", ""))
				elseif string.find(line, "^/assist") and AssistUnit then
					_fg_call("/assist", AssistUnit, "target")
				elseif string.find(line, "^/startattack") and AttackTarget then
					-- In 1.12.1 AttackTarget() toggles auto-attack; only start if not already attacking.
					if not _fg_auto_attacking then
						if UnitExists and UnitExists("target") and UnitCanAttack and UnitCanAttack("player", "target") and not (UnitIsDead and UnitIsDead("target")) then
							_fg_call("/startattack", AttackTarget)
						end
					end
				elseif string.find(line, "^/stopattack") then
					-- In 1.12.1 AttackTarget() toggles off only if currently attacking.
					if _fg_auto_attacking and AttackTarget then _fg_call("/stopattack", AttackTarget) end
				elseif string.find(line, "^/stopcasting") and SpellStopCasting then
					_fg_call("/stopcasting", SpellStopCasting)
				elseif string.find(line, "^/stopspelltarget") and SpellStopTargeting then
					_fg_call("/stopspelltarget", SpellStopTargeting)
				elseif string.find(line, "^/petattack") and PetAttack then
					_fg_call("/petattack", PetAttack)
				elseif string.find(line, "^/petfollow") and PetFollow then
					_fg_call("/petfollow", PetFollow)
				elseif string.find(line, "^/petstay") and PetWait then
					_fg_call("/petstay", PetWait)
				elseif string.find(line, "^/petpassive") and PetPassiveMode then
					_fg_call("/petpassive", PetPassiveMode)
				elseif string.find(line, "^/petdefensive") and PetDefensiveMode then
					_fg_call("/petdefensive", PetDefensiveMode)
				elseif string.find(line, "^/petaggressive") and PetAggressiveMode then
					_fg_call("/petaggressive", PetAggressiveMode)
				elseif string.find(line, "^/sit") and SitOrStand then
					_fg_call("/sit", SitOrStand)
				elseif string.find(line, "^/stand") and SitOrStand then
					_fg_call("/stand", SitOrStand)
				elseif string.find(line, "^/dismount") and CancelPlayerBuff then
					pcall(CancelPlayerBuff, 0)
				elseif RunMacroText then
					_fg_call("macro", RunMacroText, line)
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
local _FG_SKIP_TEMPLATES = {
	BackdropTemplate = true,
	SecureActionButtonTemplate = true,
	SecureHandlerStateTemplate = true,
	SecureHandlerClickTemplate = true,
	SecureHandlerMouseUpDownTemplate = true,
	SecureUnitButtonTemplate = true,
	SecureHandlerBaseTemplate = true,
	SecureFrameTemplate = true,
	UIPanelButtonNoTooltipTemplate = true,
	SettingsFrameTemplate = true,
	DialogBorderDarkTemplate = true,
	InsetFrameTemplate = true,
	SearchBoxTemplate = true,
}

local function _fg_clean_template(tpl)
	if not tpl or tpl == "" then return nil end
	local keep = {}
	local part
	for part in string.gfind(tostring(tpl), "[^,%s]+") do
		if not _FG_SKIP_TEMPLATES[part] then
			table.insert(keep, part)
		end
	end
	if table.getn(keep) == 0 then return nil end
	return table.concat(keep, ", ")
end

-- In WoW 1.12.1 XML templates have no `parentKey`, only `$parentIcon`, `$parentCount`, etc. globals.
local function _fg_wire_button_keys(frame, name, template)
	if not (template and (string.find(template, "ActionButtonTemplate", 1, 1) or string.find(template, "PetActionButtonTemplate", 1, 1) or string.find(template, "ItemButtonTemplate", 1, 1))) then
		return
	end
	local prefix = (type(name) == "string" and name ~= "") and name or nil
	if prefix then
		if not frame.icon then frame.icon = getglobal(prefix .. "Icon") or getglobal(prefix .. "IconTexture") end
		if not frame.Count then frame.Count = getglobal(prefix .. "Count") end
		if not frame.HotKey then frame.HotKey = getglobal(prefix .. "HotKey") end
		if not frame.Name then frame.Name = getglobal(prefix .. "Name") end
		if not frame.Border then frame.Border = getglobal(prefix .. "Border") end
		if not frame.Flash then frame.Flash = getglobal(prefix .. "Flash") end
		if not frame.cooldown then frame.cooldown = getglobal(prefix .. "Cooldown") end
		if not frame.NormalTexture then frame.NormalTexture = getglobal(prefix .. "NormalTexture") end
	end
	if not frame.NormalTexture and frame.GetNormalTexture then frame.NormalTexture = frame:GetNormalTexture() end
	if not frame.PushedTexture and frame.GetPushedTexture then frame.PushedTexture = frame:GetPushedTexture() end
	if not frame.HighlightTexture and frame.GetHighlightTexture then frame.HighlightTexture = frame:GetHighlightTexture() end
	if not frame.CheckedTexture and frame.GetCheckedTexture then frame.CheckedTexture = frame:GetCheckedTexture() end
	if not frame.icon then frame.icon = frame:CreateTexture(nil, "ARTWORK") end
	if not frame.cooldown then
		local ok, cd = pcall(_orig_CreateFrame, "Cooldown", nil, frame, "CooldownFrameTemplate")
		if ok and cd then frame.cooldown = cd end
	end
	-- Always wrap XML-created child regions/frames so AddMaskTexture / SetShown / SetSize / SetAtlas exist on 1.12.1!
	local rkeys = { "icon", "Count", "HotKey", "Name", "Border", "Flash", "NormalTexture", "PushedTexture", "HighlightTexture", "CheckedTexture" }
	local i
	for i = 1, table.getn(rkeys) do
		local k = rkeys[i]
		if frame[k] then _fg_wrap_region(frame[k]) end
	end
	if frame.cooldown then _fg_wrap_frame(frame.cooldown, false) end
end

local function _fg_dummy_anim()
	return {
		SetOrder = function() end, SetDuration = function() end, SetOffset = function() end,
		SetFromAlpha = function() end, SetToAlpha = function() end, SetStartDelay = function() end,
		SetEndDelay = function() end, SetSmoothing = function() end, SetChange = function() end,
		SetScript = function() end,
	}
end

local function _fg_dummy_animgroup()
	return {
		CreateAnimation = function() return _fg_dummy_anim() end,
		Play = function() end, Stop = function() end, Finish = function() end,
		IsPlaying = function() return false end, SetLooping = function() end,
		SetToFinalAlpha = function() end, SetScript = function() end,
	}
end

local function _fg_dummy_mask()
	return {
		__fg_dummy_mask = true,
		GetObjectType = function() return "MaskTexture" end,
		CreateAnimationGroup = _fg_dummy_animgroup,
		SetTexture = function() end, SetPoint = function() end, ClearAllPoints = function() end,
		SetAllPoints = function() end, SetSize = function() end, SetWidth = function() end,
		SetHeight = function() end, Show = function() end, Hide = function() end,
		SetShown = function() end, GetLeft = function() return nil end,
		GetBottom = function() return nil end, GetWidth = function() return 0 end,
		GetHeight = function() return 0 end,
		SetAlpha = function() end, GetAlpha = function() return 1 end,
		IsShown = function() return false end, IsVisible = function() return false end,
		GetParent = function() return nil end,
		SetSnapToPixelGrid = function() end, SetTexelSnappingBias = function() end,
	}
end

local function _fg_dummy_line()
	return {
		SetColorTexture = function() end, SetTexture = function() end, SetVertexColor = function() end,
		SetThickness = function() end, SetStartPoint = function() end, SetEndPoint = function() end,
		SetAlpha = function() end, Show = function() end, Hide = function() end,
		SetShown = function() end, SetDrawLayer = function() end,
	}
end

local function _fg_get_rect(self)
	if not (self.GetLeft and self.GetBottom and self.GetWidth and self.GetHeight) then return nil end
	local l, b, w, h = self:GetLeft(), self:GetBottom(), self:GetWidth(), self:GetHeight()
	if not l or not b then return nil end
	return l, b, w or 0, h or 0
end

local function _fg_is_mouse_over(self)
	if MouseIsOver then return MouseIsOver(self) end
	return false
end

local function _fg_set_enabled(self, on)
	if on then if self.Enable then self:Enable() end else if self.Disable then self:Disable() end end
end

local function _fg_get_effective_alpha(self)
	return self.GetAlpha and self:GetAlpha() or 1
end

local function _fg_set_shown(self, on)
	if on then if self.Show then self:Show() end else if self.Hide then self:Hide() end end
end

local function _fg_set_size(self, w, h)
	if self.SetWidth and w then self:SetWidth(w) end
	if self.SetHeight and h then self:SetHeight(h) end
end

local function _fg_get_size(self)
	return (self.GetWidth and self:GetWidth() or 0), (self.GetHeight and self:GetHeight() or 0)
end

-- Clip icon textures into a hardware-masked circle on WoW 1.12.1 (which lacks MaskTexture/AddMaskTexture).
-- Guard SetPortraitToTexture strictly to Interface\Icons\* paths (passing non-Icon BLP/TGA paths like Crest.tga or
-- UI-GroupLoot-Pass-Up can render black or trigger ERROR #132 on WoW 1.12.1).
function _fg_set_round_icon(tex, path)
	if not tex then return end
	if not path then
		if tex.SetTexture then tex:SetTexture(nil) end
		return
	end
	-- 1.12.1 has no Interface\Cursor\Unable* textures (added much later): fall back to the normal cursor art.
	if type(path) == "string" and string.find(string.lower(path), "interface\\cursor\\", 1, true) then
		local _, _, base = string.find(path, "[Uu]nable(%a+)$")
		if base then path = "Interface\\Cursor\\" .. base end
	end
	if type(path) == "string" and SetPortraitToTexture and string.find(string.lower(path), "interface\\icons\\", 1, true) then
		local ok = pcall(SetPortraitToTexture, tex, path)
		if ok then
			if tex.SetTexCoord then tex:SetTexCoord(0, 1, 0, 1) end
			return
		end
	end
	if tex.SetTexture then
		tex:SetTexture(path)
		if tex.SetTexCoord then
			local low = type(path) == "string" and string.lower(path) or ""
			local full = string.find(low, "addons\\forevergo\\art\\", 1, true) or string.find(low, "\\cursor\\", 1, true)
			if full then
				tex:SetTexCoord(0, 1, 0, 1)
			else
				tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			end
		end
	end
end

local function _fg_get_line_height(self)
	local fh = 12
	if self.GetFont then
		local ok, _, size = pcall(self.GetFont, self)
		if ok and type(size) == "number" and size > 0 then fh = size end
	end
	return fh * 1.25
end

local function _fg_get_string_height(self)
	if self.GetHeight then
		local ok, h = pcall(self.GetHeight, self)
		if ok and type(h) == "number" and h > 0 then return h end
	end
	local text = self.GetText and self:GetText()
	if not text or text == "" then return 0 end
	local lineH = _fg_get_line_height(self)
	local lines = 1
	local _, nl = string.gsub(tostring(text), "\n", "\n")
	lines = lines + (nl or 0)
	local sw = self.GetStringWidth and self:GetStringWidth() or 0
	local bw = self.GetWidth and self:GetWidth() or 0
	if bw > 0 and sw > bw then
		lines = math.max(lines, math.ceil(sw / bw))
	end
	return lines * lineH
end

local function _fg_noop() end
local function _fg_false() return false end
local function _fg_nil() return nil end
local function _fg_zero() return 0 end

local _FG_ATLAS_FALLBACK = {
	["gamepad-actionbar-circleslot-border-normal"] = [[Interface\AddOns\ForeverGo\Art\slot_ring]],
	["gamepad-actionbar-circleslot-border-pressed"] = [[Interface\AddOns\ForeverGo\Art\slot_ring_pressed]],
	["gamepad-actionbar-circleslot-border-hover"] = [[Interface\AddOns\ForeverGo\Art\slot_ring_pressed]],
	["gamepad-actionbar-circleslot-border-selected"] = [[Interface\AddOns\ForeverGo\Art\slot_ring_selected]],
	["gamepad-actionbar-circleslot-iconframe-border"] = [[Interface\AddOns\ForeverGo\Art\slot_ring_selected]],
	["gamepad-actionbar-circleslot-dropshadow"] = [[Interface\AddOns\ForeverGo\Art\slot_shadow]],
	["talents-node-circle-yellow"] = [[Interface\AddOns\ForeverGo\Art\slot_ring]],
	["talents-node-circle-red"] = [[Interface\AddOns\ForeverGo\Art\slot_ring_selected]],
	-- Official icon fallbacks (exact original atlas names from ForeverGo_Touch)
	["gamepad-ability-icon-jump"] = [[Interface\AddOns\ForeverGo\Art\icon_jump]],
	["gamepad-targeting-hostile"] = [[Interface\AddOns\ForeverGo\Art\icon_target_enemy]],
	["gamepad-targeting-friendly"] = [[Interface\AddOns\ForeverGo\Art\icon_target_friend]],
	["128-redbutton-exit"] = [[Interface\AddOns\ForeverGo\Art\icon_clear]],
	["questlog-icon-setting"] = [[Interface\AddOns\ForeverGo\Art\icon_cog]],
	-- Hub & XP bar fallbacks (modern Retail atlases matching official site/img/hub.jpg dark-bronze gold theme)
	["bank-frame-background"] = { 0.08, 0.06, 0.05, 0.96 },
	["UI-Character-Info-Title"] = { 0.22, 0.14, 0.08, 0.96 },
	["common-sidetab"] = { 0.11, 0.09, 0.07, 0.94 },
	["common-sidetab-selected"] = { 0.26, 0.19, 0.09, 0.98 },
	["common-sidetab-hover"] = { 0.22, 0.17, 0.10, 0.65 },
	["checkbox-minimal"] = { 0.14, 0.12, 0.10, 0.96 },
	["checkmark-minimal"] = { 0.95, 0.78, 0.25, 1.0 },
	["communities-icon-notification"] = { 0.95, 0.25, 0.20, 1.0 },
	["UI-HUD-ExperienceBar-Background"] = { 0.0, 0.0, 0.0, 0.60 },
	["UI-HUD-ExperienceBar-Fill-Prediction"] = { 0.0, 0.39, 0.88, 0.45 },
	["ui-hud-experiencebar-divider"] = { 0.0, 0.0, 0.0, 0.45 },
}

local function _fg_set_atlas(self, name)
	local tex = name and _FG_ATLAS_FALLBACK[name]
	if tex and self.SetTexture then
		if type(tex) == "table" then
			self:SetTexture(tex[1], tex[2], tex[3], tex[4] or 1)
		else
			self:SetTexture(tex)
		end
		return true
	end
	return false
end

local function _fg_apply_region_shims(obj)
	if not obj.SetShown then obj.SetShown = _fg_set_shown end
	if not obj.SetColorTexture and obj.SetTexture then
		obj.SetColorTexture = function(self, r, g, b, a)
			self:SetTexture(r or 1, g or 1, b or 1, a or 1)
		end
	end
	if not obj.SetSize then obj.SetSize = _fg_set_size end
	if not obj.GetSize then obj.GetSize = _fg_get_size end
	if not obj.GetRect then obj.GetRect = _fg_get_rect end
	if not obj.IsMouseOver then obj.IsMouseOver = _fg_is_mouse_over end
	if not obj.GetEffectiveAlpha then obj.GetEffectiveAlpha = _fg_get_effective_alpha end
	if not obj.IsForbidden then obj.IsForbidden = _fg_false end
	if not obj.IsProtected then obj.IsProtected = _fg_false end
	if not obj.AddMaskTexture then obj.AddMaskTexture = _fg_noop end
	if not obj.RemoveMaskTexture then obj.RemoveMaskTexture = _fg_noop end
	if not obj.SetAtlas then obj.SetAtlas = _fg_set_atlas end
	if not obj.SetAlpha then
		obj.SetAlpha = function(self, a)
			if self.SetVertexColor then
				local r, g, b = 1, 1, 1
				if self.GetVertexColor then
					local ok, rr, gg, bb = pcall(self.GetVertexColor, self)
					if ok and rr then r, g, b = rr, gg, bb end
				end
				pcall(self.SetVertexColor, self, r, g, b, a or 1)
			elseif a == 0 and self.Hide then
				self:Hide()
			elseif a and a > 0 and self.Show then
				self:Show()
			end
		end
	end
	if not obj.GetAlpha then
		obj.GetAlpha = function(self)
			if self.GetVertexColor then
				local ok, _, _, _, a = pcall(self.GetVertexColor, self)
				if ok and a then return a end
			end
			return 1
		end
	end
	if not obj.GetAtlas then obj.GetAtlas = _fg_nil end
	if not obj.GetStringHeight then obj.GetStringHeight = _fg_get_string_height end
	if not obj.GetLineHeight then obj.GetLineHeight = _fg_get_line_height end
	if not obj.GetNumLines then obj.GetNumLines = function() return 1 end end
	if not obj.GetWrappedWidth and obj.GetStringWidth then obj.GetWrappedWidth = obj.GetStringWidth end
	if not obj.GetUnboundedStringWidth and obj.GetStringWidth then obj.GetUnboundedStringWidth = obj.GetStringWidth end
	if not obj.SetFormattedText and obj.SetText then
		obj.SetFormattedText = function(self, fmt, ...)
			local ok, s = pcall(string.format, tostring(fmt or ""), unpack(arg or {}))
			if ok then self:SetText(s) end
		end
	end
	if obj.SetFontObject then
		local origSetFO = obj.SetFontObject
		obj.SetFontObject = function(self, fo)
			if type(fo) == "string" then fo = getglobal(fo) end
			if fo then pcall(origSetFO, self, fo) end
		end
	end
	if obj.SetGradient then
		local origSetGrad = obj.SetGradient
		local origSetGradA = obj.SetGradientAlpha
		obj.SetGradient = function(self, orient, c1, c2, b1, r2, g2, b2)
			if type(c1) == "table" and type(c2) == "table" then
				if origSetGradA then
					return pcall(origSetGradA, self, orient, c1.r or 1, c1.g or 1, c1.b or 1, c1.a or 1, c2.r or 1, c2.g or 1, c2.b or 1, c2.a or 1)
				end
				return pcall(origSetGrad, self, orient, c1.r or 1, c1.g or 1, c1.b or 1, c2.r or 1, c2.g or 1, c2.b or 1)
			end
			return pcall(origSetGrad, self, orient, c1, c2, b1, r2, g2, b2)
		end
	end
	if not obj.SetSnapToPixelGrid then obj.SetSnapToPixelGrid = _fg_noop end
	if not obj.SetTexelSnappingBias then obj.SetTexelSnappingBias = _fg_noop end
	if not obj.SetHorizTile then obj.SetHorizTile = _fg_noop end
	if not obj.SetVertTile then obj.SetVertTile = _fg_noop end
	if not obj.SetDesaturation then obj.SetDesaturation = _fg_noop end
	if not obj.SetRotation then obj.SetRotation = _fg_noop end
	if not obj.SetMaxLines then obj.SetMaxLines = _fg_noop end
	if not obj.SetWordWrap then obj.SetWordWrap = _fg_noop end
	if not obj.SetIndentedWordWrap then obj.SetIndentedWordWrap = _fg_noop end
	if not obj.SetIgnoreParentAlpha then obj.SetIgnoreParentAlpha = _fg_noop end
	if not obj.SetIgnoreParentScale then obj.SetIgnoreParentScale = _fg_noop end
	if not obj.SetVertexOffset then obj.SetVertexOffset = _fg_noop end
	if not obj.CreateAnimationGroup then obj.CreateAnimationGroup = _fg_dummy_animgroup end
end

local function _fg_apply_frame_shims(frame)
	if not frame.SetShown then frame.SetShown = _fg_set_shown end
	if not frame.SetSize then frame.SetSize = _fg_set_size end
	if not frame.GetSize then frame.GetSize = _fg_get_size end
	if not frame.GetRect then frame.GetRect = _fg_get_rect end
	if not frame.IsMouseOver then frame.IsMouseOver = _fg_is_mouse_over end
	if not frame.GetEffectiveAlpha then frame.GetEffectiveAlpha = _fg_get_effective_alpha end
	if not frame.SetIgnoreParentAlpha then frame.SetIgnoreParentAlpha = _fg_noop end
	if not frame.SetIgnoreParentScale then frame.SetIgnoreParentScale = _fg_noop end
	if not frame.SetEnabled then frame.SetEnabled = _fg_set_enabled end
	if not frame.EnableMouseMotion then frame.EnableMouseMotion = _fg_noop end
	if not frame.SetMouseClickEnabled then frame.SetMouseClickEnabled = _fg_noop end
	if not frame.SetMouseMotionEnabled then frame.SetMouseMotionEnabled = _fg_noop end
	if not frame.SetPropagateKeyboardInput then frame.SetPropagateKeyboardInput = _fg_noop end
	if not frame.SetPropagateMouseClicks then frame.SetPropagateMouseClicks = _fg_noop end
	if not frame.SetPropagateMouseMotion then frame.SetPropagateMouseMotion = _fg_noop end
	if not frame.SetPassThroughButtons then frame.SetPassThroughButtons = _fg_noop end
	if not frame.SetClipsChildren then frame.SetClipsChildren = _fg_noop end
	if not frame.SetUsingParentLevel then frame.SetUsingParentLevel = _fg_noop end
	if not frame.SetFixedFrameLevel then frame.SetFixedFrameLevel = _fg_noop end
	if not frame.SetFixedFrameStrata then frame.SetFixedFrameStrata = _fg_noop end
	if not frame.SetClampRectInsets then frame.SetClampRectInsets = _fg_noop end
	if not frame.SetResizeBounds then frame.SetResizeBounds = _fg_noop end
	if not frame.IsProtected then frame.IsProtected = _fg_false end
	if not frame.IsForbidden then frame.IsForbidden = _fg_false end
	if not frame.IsMaximized then frame.IsMaximized = _fg_false end
	if not frame.IsInDefaultPosition then frame.IsInDefaultPosition = _fg_false end
	if not frame.Execute then frame.Execute = _fg_noop end
	if not frame.SetFrameRef then frame.SetFrameRef = _fg_noop end
	if not frame.WrapScript then frame.WrapScript = _fg_noop end
	if not frame.SetSwipeTexture then frame.SetSwipeTexture = _fg_noop end
	if not frame.SetSwipeColor then frame.SetSwipeColor = _fg_noop end
	if not frame.SetDrawBling then frame.SetDrawBling = _fg_noop end
	if not frame.SetDrawEdge then frame.SetDrawEdge = _fg_noop end
	if not frame.SetDrawSwipe then frame.SetDrawSwipe = _fg_noop end
	if not frame.SetUseCircularEdge then frame.SetUseCircularEdge = _fg_noop end
	if not frame.SetHideCountdownNumbers then frame.SetHideCountdownNumbers = _fg_noop end
	if not frame.SetCooldownFromDurationObject then frame.SetCooldownFromDurationObject = _fg_noop end
	if not frame.CreateMaskTexture then frame.CreateMaskTexture = _fg_dummy_mask end
	if not frame.CreateLine then frame.CreateLine = _fg_dummy_line end
	if not frame.CreateAnimationGroup then frame.CreateAnimationGroup = _fg_dummy_animgroup end
	if not frame.RegisterUnitEvent then
		frame.RegisterUnitEvent = function(self, ev)
			if self.RegisterEvent and ev then self:RegisterEvent(ev) end
		end
	end
	if not frame.GetFading then frame.GetFading = _fg_false end
	if not frame.SetFading then frame.SetFading = _fg_noop end
	if not frame.GetOwner then frame.GetOwner = _fg_nil end
	if not frame.IsOwned then frame.IsOwned = _fg_false end
	if not frame.SetSpellByID then frame.SetSpellByID = _fg_noop end
	if not frame.SetItemByID then frame.SetItemByID = _fg_noop end
	if not frame.SetUnitAuraByAuraInstanceID then frame.SetUnitAuraByAuraInstanceID = _fg_noop end
	if not frame.SetUnitDebuffByAuraInstanceID then frame.SetUnitDebuffByAuraInstanceID = _fg_noop end
	if not frame.SetMaxBuffs then frame.SetMaxBuffs = _fg_noop end
	if not frame.SetMaxDebuffs then frame.SetMaxDebuffs = _fg_noop end
	if not frame.SetHorizontalScroll then frame.SetHorizontalScroll = _fg_noop end
	if not frame.GetHorizontalScroll then frame.GetHorizontalScroll = _fg_zero end
	-- WoW 1.12.1 uses Model + CooldownFrameTemplate + CooldownFrame_SetTimer(cd, start, duration, enable).
	if not frame.SetCooldown then
		frame.SetCooldown = function(self, start, duration, enable)
			if CooldownFrame_SetTimer then
				pcall(CooldownFrame_SetTimer, self, start or 0, duration or 0, (enable == false or enable == 0) and 0 or 1)
			end
		end
	end
	if not frame.Clear then
		frame.Clear = function(self)
			if CooldownFrame_SetTimer then pcall(CooldownFrame_SetTimer, self, 0, 0, 0) end
			if self.Hide then self:Hide() end
		end
	end
	if not frame.SetNormalAtlas then
		frame.SetNormalAtlas = function(self, atlas)
			local t = self.GetNormalTexture and self:GetNormalTexture()
			if t then return _fg_set_atlas(t, atlas) end
			return false
		end
	end
	if not frame.SetPushedAtlas then
		frame.SetPushedAtlas = function(self, atlas)
			local t = self.GetPushedTexture and self:GetPushedTexture()
			if t then return _fg_set_atlas(t, atlas) end
			return false
		end
	end
	if not frame.SetDisabledAtlas then
		frame.SetDisabledAtlas = function(self, atlas)
			local t = self.GetDisabledTexture and self:GetDisabledTexture()
			if t then return _fg_set_atlas(t, atlas) end
			return false
		end
	end
	if not frame.SetHighlightAtlas then
		frame.SetHighlightAtlas = function(self, atlas)
			local t = self.GetHighlightTexture and self:GetHighlightTexture()
			if t then return _fg_set_atlas(t, atlas) end
			return false
		end
	end
	if not frame.HasScript then
		frame.HasScript = function(self, kind)
			if kind == "PreClick" or kind == "PostClick" then return true end
			local ok = pcall(self.GetScript, self, kind)
			return ok
		end
	end
end

local function _fg_wrap_anchors(obj)
	local origSetPoint = obj.SetPoint
	if type(origSetPoint) == "function" and not obj.__fg_sp_wrapped then
		obj.__fg_sp_wrapped = 1
		obj.SetPoint = function(self, point, rel, relPoint, x, y)
			if point == nil then return end
			local parent = (self.GetParent and self:GetParent()) or UIParent
			if type(rel) == "number" then
				-- Modern 3-arg SetPoint(point, x, y)
				return pcall(origSetPoint, self, point, parent, point, rel, relPoint or 0)
			end
			if rel == nil or (type(rel) == "table" and rel.__fg_dummy_mask) then
				if type(relPoint) == "string" then
					return pcall(origSetPoint, self, point, parent, relPoint, x or 0, y or 0)
				end
				return pcall(origSetPoint, self, point, parent, point, x or 0, y or 0)
			end
			return pcall(origSetPoint, self, point, rel, relPoint or point, x or 0, y or 0)
		end
	end
	local origSetAllPoints = obj.SetAllPoints
	if type(origSetAllPoints) == "function" and not obj.__fg_sap_wrapped then
		obj.__fg_sap_wrapped = 1
		obj.SetAllPoints = function(self, rel)
			if rel == nil or (type(rel) == "table" and rel.__fg_dummy_mask) then
				rel = (self.GetParent and self:GetParent()) or UIParent
			end
			return pcall(origSetAllPoints, self, rel)
		end
	end
end

function _fg_wrap_region(obj)
	if not obj or type(obj) ~= "table" then return obj end
	if obj.__fg_wrapped_region then return obj end
	obj.__fg_wrapped_region = 1
	_fg_apply_region_shims(obj)
	_fg_wrap_anchors(obj)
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

function _fg_wrap_frame(frame, isSecureBtn)
	if not frame or type(frame) ~= "table" then return frame end
	if frame.__fg_wrapped then return frame end
	frame.__fg_wrapped = 1
	frame.__fg_attrs = {}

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
	if not frame.RegisterEvent and type(frame.RegisterEvent) ~= "function" then frame.RegisterEvent = function() end end
	if not frame.UnregisterEvent and type(frame.UnregisterEvent) ~= "function" then frame.UnregisterEvent = function() end end
	if not frame.SetPoint then frame.SetPoint = function() end end
	if not frame.SetScale then frame.SetScale = function() end end
	_fg_apply_frame_shims(frame)
	_fg_wrap_anchors(frame)

	-- Wrap SetScript so modern (self, event, ...) / (self, elapsed) / (self, button) handlers receive Lua 5.0 globals,
	-- and virtualize PreClick / PostClick (absent in WoW 1.12.1) around OnClick.
	local origSetScript = frame.SetScript
	local origGetScript = frame.GetScript
	if origSetScript then
		frame.__fg_scripts = {}
		local function _fg_install_click(self)
			local s = self.__fg_scripts
			local pre, userFn, post = s["PreClick"], s["OnClick"], s["PostClick"]
			return pcall(origSetScript, self, "OnClick", function()
				if pre then
					local ok, err = pcall(pre, this, arg1, arg2)
					if not ok and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffff4040FG PreClick:|r " .. tostring(err)) end
				end
				if isSecureBtn then _fg_exec_secure(this) end
				if userFn then userFn(this, arg1, arg2) end
				if post then
					local ok, err = pcall(post, this, arg1, arg2)
					if not ok and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffff4040FG PostClick:|r " .. tostring(err)) end
				end
			end)
		end
		frame.SetScript = function(self, kind, fn)
			self.__fg_scripts[kind] = fn
			if kind == "OnClick" or kind == "PreClick" or kind == "PostClick" then
				return _fg_install_click(self)
			end
			if fn == nil then return pcall(origSetScript, self, kind, nil) end
			return pcall(origSetScript, self, kind, _fg_wrap_script(kind, fn))
		end
		frame.GetScript = function(self, kind)
			if self.__fg_scripts and self.__fg_scripts[kind] ~= nil then return self.__fg_scripts[kind] end
			if kind == "PreClick" or kind == "PostClick" then return nil end
			if origGetScript then
				local ok, res = pcall(origGetScript, self, kind)
				if ok then return res end
			end
			return nil
		end
		frame.HookScript = function(self, kind, fn)
			if type(fn) ~= "function" then return end
			local prev = self.__fg_scripts and self.__fg_scripts[kind]
			if not prev and kind ~= "PreClick" and kind ~= "PostClick" and origGetScript then
				local ok, res = pcall(origGetScript, self, kind)
				if ok then prev = res end
			end
			if prev then
				return self:SetScript(kind, function(...)
					local a = arg or {}
					prev(_fg_unpack(a))
					fn(_fg_unpack(a))
				end)
			end
			return self:SetScript(kind, fn)
		end
		if isSecureBtn then
			_fg_install_click(frame)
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
	local tgetters = { "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetCheckedTexture", "GetDisabledTexture" }
	local gi
	for gi = 1, table.getn(tgetters) do
		local gn = tgetters[gi]
		local origGet = frame[gn]
		if type(origGet) == "function" then
			frame[gn] = function(self)
				return _fg_wrap_region(origGet(self))
			end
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
		elseif frameType == "Cooldown" then
			-- WoW 1.12.1 implements cooldown spirals as Model + CooldownFrameTemplate.
			ok, res = pcall(_orig_CreateFrame, "Model", name, parent, "CooldownFrameTemplate")
			f = (ok and res) or _orig_CreateFrame("Frame", name, parent)
		else
			-- Fallback without template if a modern Blizzard template doesn't exist in 1.12.1.
			ok, res = pcall(_orig_CreateFrame, frameType, name, parent)
			f = ok and res or _orig_CreateFrame("Frame", name, parent)
		end
		f = _fg_wrap_frame(f, isSecure)
		_fg_wire_button_keys(f, name, template)
		return f
	end
end

-- Explicitly wrap pre-existing Blizzard frames because WoW 1.12.1 protects widget metatables (read-only).
local _FG_BLIZZ_FRAMES = {
	"GameTooltip", "UIParent", "WorldFrame", "Minimap", "MinimapCluster", "ChatFrame1",
	"PlayerFrame", "TargetFrame", "PetFrame", "BuffFrame", "DebuffFrame", "LootFrame", "CastingBarFrame",
	"MainMenuBar", "BonusActionBarFrame", "PetActionBarFrame", "ShapeshiftBarFrame",
	"MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft",
}
local _bi
for _bi = 1, table.getn(_FG_BLIZZ_FRAMES) do
	local bf = getglobal(_FG_BLIZZ_FRAMES[_bi])
	if bf then pcall(_fg_wrap_frame, bf, false) end
end

-- Best-effort metatable patch (guarded by pcall; silently skipped when 1.12.1 locks widget metatables).
pcall(function()
	if not _orig_CreateFrame then return end
	local function patchMeta(obj, isFrame)
		local mt = obj and getmetatable(obj)
		local idx = mt and mt.__index
		if type(idx) ~= "table" then return end
		if isFrame then
			_fg_apply_frame_shims(idx)
		else
			_fg_apply_region_shims(idx)
		end
	end
	local ftypes = { "Frame", "Button", "CheckButton", "Cooldown", "EditBox", "StatusBar", "ScrollFrame", "GameTooltip" }
	local i
	for i = 1, table.getn(ftypes) do
		local ok, sample = pcall(_orig_CreateFrame, ftypes[i])
		if ok and sample then
			patchMeta(sample, true)
			if i == 1 then
				patchMeta(sample:CreateTexture(), false)
				patchMeta(sample:CreateFontString(), false)
			end
			sample:Hide()
		end
	end
end)
