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
-- 1.12 has no vehicle/override/temp-shapeshift bars (Wrath+ APIs). Safe stubs keep Wheel's page snippet from calling nil.
if not HasVehicleActionBar then HasVehicleActionBar = function() return false end end
if not GetVehicleBarIndex then GetVehicleBarIndex = function() return (GetActionBarPage and GetActionBarPage()) or 1 end end
if not HasOverrideActionBar then HasOverrideActionBar = function() return false end end
if not GetOverrideBarIndex then GetOverrideBarIndex = function() return (GetActionBarPage and GetActionBarPage()) or 1 end end
if not HasTempShapeshiftActionBar then HasTempShapeshiftActionBar = function() return false end end
if not GetTempShapeshiftBarIndex then GetTempShapeshiftBarIndex = function() return (GetActionBarPage and GetActionBarPage()) or 1 end end
if not GetMultiCastTotemSpells then GetMultiCastTotemSpells = function() return nil end end
if not GetUIPanel then GetUIPanel = function() return nil end end
-- WoW 1.12.1 has NO IsMouseButtonDown (added in Patch 2.0.1): track real button state from OnMouseDown /
-- OnMouseUp (WoW routes OnMouseUp back to the frame that captured OnMouseDown) and clear on OnClick.
_fg_mouseButtons = { LeftButton = false, RightButton = false, MiddleButton = false }
function _fg_noteMouseButton(btn, down)
	if type(btn) ~= "string" or btn == "" then btn = "LeftButton" end
	_fg_mouseButtons[btn] = down and true or false
end
function _fg_clearMouseButtons()
	for k in pairs(_fg_mouseButtons) do _fg_mouseButtons[k] = false end
end
if not IsMouseButtonDown then
	IsMouseButtonDown = function(btn)
		if btn == nil then
			for _, v in pairs(_fg_mouseButtons) do if v then return true end end
			return false
		end
		return _fg_mouseButtons[btn] and true or false
	end
end
if not IsFishingLoot then IsFishingLoot = function() return false end end
if not RegisterAttributeDriver then RegisterAttributeDriver = function() end end
if not SecureHandlerSetFrameRef then SecureHandlerSetFrameRef = function() end end
if not SecureHandlerWrapScript then SecureHandlerWrapScript = function() end end
if not ToggleProfessionsBook then ToggleProfessionsBook = function() end end
if not UpdateWindow then UpdateWindow = function() end end
if not GetBuybackItemLink then GetBuybackItemLink = function() return nil end end
if not ActionButton_UpdateRangeIndicator then
	ActionButton_UpdateRangeIndicator = function(button, checksRange, inRange)
		if not button then return end
		local out = (checksRange == 1 or checksRange == true) and (inRange == 0 or inRange == false)
		local dot = button.__fgRangeDot
		if out and not dot and button.CreateTexture then
			local ok, tex = pcall(button.CreateTexture, button, nil, "OVERLAY")
			if ok and tex then
				tex:SetTexture(1, 0.1, 0.1, 1)
				tex:SetWidth(6); tex:SetHeight(6)
				tex:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -2)
				dot = tex
				button.__fgRangeDot = dot
			end
		end
		if dot and dot.SetShown then dot:SetShown(out and true or false) end
	end
end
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
if not IsMounted then IsMounted = function() return _fg_isMountedImpl and _fg_isMountedImpl() or false end end
-- WoW 1.12.1 lists professions as spellbook tabs rather than GetProfessions(); map known profession names to tab slots.
if not GetProfessions then
	local _fg_profNames = { "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Leatherworking", "Tailoring", "Mining", "Skinning", "Herbalism", "Fishing", "Cooking", "First Aid",
		"炼金", "锻造", "附魔", "工程", "制皮", "裁缝", "采矿", "剥皮", "草药", "钓鱼", "烹饪", "急救" }
	local _fg_profTabs = {}
	local function _fg_profTabOf(slotIdx)
		_fg_profTabs = {}
		if not (GetNumSpellTabs and GetSpellTabInfo) then return nil end
		local i, n = 1, GetNumSpellTabs()
		for t = 1, n do
			local name = GetSpellTabInfo(t)
			if name and t > 1 then
				local hit = false
				for k = 1, table.getn(_fg_profNames) do
					if string.find(name, _fg_profNames[k], 1, true) then hit = true; break end
				end
				if hit then
					local _fg_n = table.getn(_fg_profTabs) + 1
					table.insert(_fg_profTabs, t)
					if name == "Fishing" or name == "钓鱼" then _fg_profTabs.fish = _fg_n end
					if name == "Cooking" or name == "烹饪" then _fg_profTabs.cook = _fg_n end
					if name == "First Aid" or name == "急救" then _fg_profTabs.fa = _fg_n end
				end
			end
		end
		return _fg_profTabs[slotIdx]
	end
	GetProfessionInfo = GetProfessionInfo or function(i)
		local t = _fg_profTabOf(i)
		if not t then return nil end
		local name, icon, off, num = GetSpellTabInfo(t)
		return name, icon, 0, 0, num, off, t
	end
	GetProfessions = function()
		if _fg_profTabOf(1) == nil then _fg_profTabOf(1) end
		-- Refresh fish/cook/first aid indices and return retail positions: p1, p2, archaeology(nil), fishing, cooking.
		_fg_profTabOf(1)
		local p1, p2
		local idx = 1
		while _fg_profTabs[idx] do
			local t = _fg_profTabs[idx]
			local name = GetSpellTabInfo and GetSpellTabInfo(t)
			if not (name == "Fishing" or name == "钓鱼" or name == "Cooking" or name == "烹饪" or name == "First Aid" or name == "急救") then
				if not p1 then p1 = idx elseif not p2 then p2 = idx end
			end
			idx = idx + 1
		end
		return p1, p2, nil, _fg_profTabs.fish, _fg_profTabs.cook
	end
end
if not SpellCanTargetItem then SpellCanTargetItem = function() return false end end
if not UnitCastingInfo then UnitCastingInfo = function() return nil end end
if not UnitGUID then UnitGUID = function() return nil end end
if not UnitIsGameObject then UnitIsGameObject = function() return false end end

-- WoW 1.12.1 has none of the modern interaction queries Context.lua uses; approximate them from what 1.12.1 has.
-- UnitXP_SP3 (bundled in most CapyWoW / Turtle setups) gives exact yard distances; otherwise CheckInteractDistance(unit, 2)
-- is the 11.11 yard trade/inspect ring.
local _fg_xp3_ok = nil
local function _fg_hasXP3()
	if _fg_xp3_ok == nil then
		_fg_xp3_ok = (type(UnitXP) == "function") and (pcall(UnitXP, "nop", "nop")) and true or false
	end
	return _fg_xp3_ok
end
local function _fg_unitDistYards(unit)
	if _fg_hasXP3() then
		local ok, d = pcall(UnitXP, "distanceBetween", "player", unit)
		if ok and type(d) == "number" then return d end
	end
	return nil
end
if not UnitIsInInteractRange then
	UnitIsInInteractRange = function(unit)
		if not unit or not UnitExists or not UnitExists(unit) then return false end
		local d = _fg_unitDistYards(unit)
		if d then return d <= 8 end
		if CheckInteractDistance then
			local ok, yes = pcall(CheckInteractDistance, unit, 2)
			if ok then return yes and true or false end
		end
		return false
	end
end
-- A corpse that still holds loot. SuperWoW's CanLootUnit reports whether loot is actually left; otherwise a dead non-player
-- non-friend unit is a corpse worth a LootAll icon (the client refuses an empty one).
if not UnitHasLootInteraction then
	UnitHasLootInteraction = function(unit)
		if not unit or not UnitExists or not UnitExists(unit) then return false end
		if UnitIsPlayer and UnitIsPlayer(unit) then return false end
		if not (UnitIsDead and UnitIsDead(unit)) then return false end
		if type(CanLootUnit) == "function" then
			local ok, has = pcall(CanLootUnit, unit)
			if ok and has ~= nil and has ~= false and has ~= 0 then return true end
		end
		if UnitIsFriend and UnitIsFriend("player", unit) then return false end
		return true
	end
end
-- A living NPC the player can talk to (or use as a vendor/quest giver), NOT a neutral/attackable wild mob.
-- Reaction 4 includes yellow-named neutral beasts and critters (e.g. neutral fox kits): those must keep the attack icon.
if not UnitIsInteractable then
	UnitIsInteractable = function(unit)
		if not unit or not UnitExists or not UnitExists(unit) then return false end
		if UnitIsDead and UnitIsDead(unit) then return false end
		if UnitIsPlayer and UnitIsPlayer(unit) then return false end
		if UnitCanAttack and UnitCanAttack("player", unit) then return false end
		if UnitIsFriend and UnitIsFriend("player", unit) then return true end
		local reaction = UnitReaction and UnitReaction(unit, "player") or 0
		if reaction < 4 then return false end
		-- Neutral unattackable wildlife / pets / critters are not gossip NPCs.
		if UnitCreatureType then
			local ok, ctype = pcall(UnitCreatureType, unit)
			if ok and type(ctype) == "string" then
				if ctype == "Critter" or ctype == "Beast" or ctype == "小动物" or ctype == "野兽" or ctype == "Pet" then return false end
			end
		end
		return true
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
	local function fgNormUnit(u)
		if u == "softenemy" or u == "softfriend" or u == "softinteract" or u == "softtarget" then return "target" end
		return u
	end
	_fg_normCondUnit = fgNormUnit
	local function fgCondToken(token, unit)
		unit = fgNormUnit(unit) or "target"
		if token == "combat" then return fgInCombat()
		elseif token == "nocombat" then return not fgInCombat()
		elseif token == "pet" then return fgPetAlive()
		elseif token == "nopet" then return not fgPetAlive()
		elseif token == "group" or token == "party" then return fgGrouped()
		elseif token == "group:party" then return (GetNumPartyMembers and GetNumPartyMembers() or 0) > 0
		elseif token == "group:raid" then return (GetNumRaidMembers and GetNumRaidMembers() or 0) > 0
		elseif token == "solo" then return not fgGrouped()
		elseif token == "mounted" then return (IsMounted and IsMounted()) and true or false
		elseif token == "nomounted" then return not (IsMounted and IsMounted())
		elseif token == "stealth" then return (IsStealthed and IsStealthed()) and true or false
		elseif token == "nostealth" then return not (IsStealthed and IsStealthed())
		elseif token == "unshifted" then local f = GetShapeshiftForm and GetShapeshiftForm() or 0; return f == 0
		elseif string.find(token, "^stance:%d") or string.find(token, "^form:%d") then
			local n = tonumber((string.match(token, ":(%d+)")))
			local f = GetShapeshiftForm and GetShapeshiftForm() or 0
			return n ~= nil and f == n
		elseif token == "vehicleui" or token == "vehicle" then return (HasVehicleActionBar and HasVehicleActionBar()) and true or false
		elseif token == "overridebar" then return (HasOverrideActionBar and HasOverrideActionBar()) and true or false
		elseif token == "possessbar" then return (HasTempShapeshiftActionBar and HasTempShapeshiftActionBar()) and true or false
		elseif token == "exists" then return (UnitExists and UnitExists(unit)) and true or false
		elseif token == "noexists" then return not (UnitExists and UnitExists(unit))
		elseif token == "harm" then return (UnitExists and UnitExists(unit) and UnitCanAttack and UnitCanAttack("player", unit)) and true or false
		elseif token == "help" then return (UnitExists and UnitExists(unit) and UnitIsFriend and UnitIsFriend("player", unit)) and true or false
		elseif token == "dead" then return (UnitExists and UnitExists(unit) and UnitIsDead and UnitIsDead(unit)) and true or false
		elseif token == "nodead" then return (UnitExists and UnitExists(unit) and not (UnitIsDead and UnitIsDead(unit))) and true or false
		elseif token == "alive" then return (UnitExists and UnitExists(unit) and not (UnitIsDead and UnitIsDead(unit))) and true or false
		elseif string.find(token, "^channeling:") or string.find(token, "^channeling$") then
			-- WoW 1.12.1 channels (Fishing, etc.) show ChannelFrame; modern channeling checks also read it.
			if ChannelFrame and ChannelFrame.IsShown and ChannelFrame:IsShown() then return true end
			local name = string.sub(token, 12)
			if name == "" or type(IsAutoRepeatSpell) ~= "function" then return false end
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
		-- Resolve @unit first so [harm,@mouseover] and [@mouseover,harm] both apply harm to mouseover.
		for tok in string.gfind(group, "[^,]+") do
			tok = string.gsub(tok, "^%s*(.-)%s*$", "%1")
			if string.sub(tok, 1, 1) == "@" and string.len(tok) > 1 then u = fgNormUnit(string.sub(tok, 2)) end
		end
		for tok in string.gfind(group, "[^,]+") do
			tok = string.gsub(tok, "^%s*(.-)%s*$", "%1")
			if tok ~= "" and string.sub(tok, 1, 1) ~= "@" then
				if not fgCondToken(string.lower(tok), u or "target") then ok = false end
			end
		end
		return ok, u
	end
	_fg_evalCondGroup = fgCondGroup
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
-- WoW 1.12.1 has no native INTERACTTARGET binding (added in Dragonflight). Clients with ClassicAPI support it; others may
-- have UnitXP_SP3 ("interact"), Interact.dll (InteractNearest), or nothing but 1.12 Lua. Run the best available method.
local _fg_nativeInteract = nil
local _fg_lastInteractAt = 0

local function _fg_print(line)
	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage(tostring(line), 1, 0.82, 0)
	end
end

local function _fg_ensureInteractProxy()
	local proxy = getglobal("ForeverGoInteractProxy")
	if proxy then return proxy end
	local creator = _orig_CreateFrame or CreateFrame
	local ok, btn = pcall(creator, "Button", "ForeverGoInteractProxy", UIParent)
	if not (ok and btn) then return nil end
	btn:SetScript("OnClick", function() _fg_performInteract() end)
	return btn
end

-- Bindings.xml in ForeverGo/ registers this native 1.12 binding command. Unlike CLICK bindings on a
-- hidden proxy frame, a named <Binding> runs its Lua body directly on the hardware key press.
if _G then
	_G.BINDING_HEADER_FOREVERGO = "ForeverGo"
	_G.BINDING_NAME_FOREVERGO_INTERACT = "ForeverGo 交互 / 拾取"
end

-- Detect ClassicAPI (https://github.com/brues-code/ClassicAPI) loaded into WoW.exe.
-- ClassicAPI provides engine-native INTERACTTARGET, softinteract/anyinteract tokens,
-- C_PlayerInteractionManager.InteractUnit and native SetOverrideBinding override bindings.
function _fg_isClassicAPI()
	if rawget(_G, "CLASSIC_API_VERSION") ~= nil then return true end
	return type(C_PlayerInteractionManager) == "table"
		and type(C_PlayerInteractionManager.InteractUnit) == "function"
		and type(InteractUnit) == "function"
		and type(UnitHasLootInteraction) == "function"
end

_fg_hasInteractBackend = function()
	if type(C_PlayerInteractionManager) == "table" and type(C_PlayerInteractionManager.InteractUnit) == "function" then return true end
	if type(InteractUnit) == "function" and UnitExists and (UnitExists("target") or UnitExists("softinteract")) then return true end
	if type(InteractNearest) == "function" then return true end
	if type(UnitXP) == "function" then
		local ok, r = pcall(UnitXP, "interact", 1)
		if ok and r ~= nil and r ~= false then return true end
	end
	return false
end

local function _fg_capiUnitFlag(fn, unit)
	if type(fn) ~= "function" then return false end
	local ok, v = pcall(fn, unit)
	return ok and (v == true or v == 1)
end

_fg_performInteract = function(force)
	local now = GetTime and GetTime() or 0
	if not force and (now - _fg_lastInteractAt) < 0.35 then return false end
	-- If a loot window is already open, tapping Use loots every slot directly (pure 1.12, always works).
	if type(GetNumLootItems) == "function" and type(LootSlot) == "function" then
		local ok, n = pcall(GetNumLootItems)
		if ok and type(n) == "number" and n > 0 then
			_fg_lastInteractAt = now
			local i
			for i = n, 1, -1 do pcall(LootSlot, i) end
			return true
		end
	end
	-- ClassicAPI engine-native Interact Key (identical to what the INTERACTTARGET binding runs):
	-- C_PlayerInteractionManager.InteractUnit("anyinteract") resolves locked interactable target first,
	-- then the soft-interact candidate in view, and never attacks a hostile target.
	if type(C_PlayerInteractionManager) == "table" and type(C_PlayerInteractionManager.InteractUnit) == "function" then
		local ok, ran = pcall(C_PlayerInteractionManager.InteractUnit, "anyinteract")
		if ok and (ran == true or ran == 1) then _fg_lastInteractAt = now; return true end
	end
	-- InteractUnit (ClassicAPI or other DLL) or Interact.dll (InteractNearest) or UnitXP_SP3 interact.
	if type(InteractUnit) == "function" and _fg_isClassicAPI() then
		if UnitExists and UnitExists("softinteract") then
			local ok, r = pcall(InteractUnit, "softinteract")
			if ok and r ~= nil and r ~= false then _fg_lastInteractAt = now; return true end
		end
		if UnitExists and UnitExists("target") and (_fg_capiUnitFlag(UnitHasLootInteraction, "target") or _fg_capiUnitFlag(UnitIsInteractable, "target")) then
			local ok, r = pcall(InteractUnit, "target")
			if ok and r ~= nil and r ~= false then _fg_lastInteractAt = now; return true end
		end
	elseif type(InteractUnit) == "function" and UnitExists and UnitExists("target") then
		local ok = pcall(InteractUnit, "target")
		if ok then _fg_lastInteractAt = now; return true end
	end
	if type(InteractNearest) == "function" then
		local ok = pcall(InteractNearest, 1)
		if ok then _fg_lastInteractAt = now; return true end
	end
	if type(UnitXP) == "function" then
		local ok, r = pcall(UnitXP, "interact", 1)
		if ok and r ~= nil and r ~= false then _fg_lastInteractAt = now; return true end
	end
	-- Pure 1.12 without an interaction DLL has no Lua "interact with unit" API: TurnOrAction here would
	-- right-click the parked (0,0) cursor or spin the camera, and Start+Stop in the same frame is dropped.
	-- Tell the player the working native gesture (throttled so rapid taps never spam chat).
	_fg_lastInteractAt = now
	local nowHint = GetTime and GetTime() or 0
	if nowHint - (rawget(_G, "_fg_lastInteractHintAt") or -100) > 6 then
		rawset(_G, "_fg_lastInteractHintAt", nowHint)
		_fg_print("|cffffd100拾取/交互：|r请直接在屏幕上|cffffffff长按尸体或目标约0.5秒|r触发原生右键（已同步开启自动拾取，可自动进包）；若拾取窗口已打开，再点主按钮即可一键全拿。")
		if UIErrorsFrame and UIErrorsFrame.AddMessage then
			pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, "请长按尸体0.5秒拾取（窗口已开时点此键全拿）", 1, 0.85, 0.2)
		end
	end
	return false
end

if type(CreateFrame) == "function" then
	local ok, mbFrame = pcall(CreateFrame, "Frame", "ForeverGoMouseStateFrame")
	if ok and mbFrame and mbFrame.RegisterEvent then
		mbFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
		mbFrame:SetScript("OnEvent", function() if _fg_clearMouseButtons then _fg_clearMouseButtons() end end)
	end
	local ok, alFrame = pcall(CreateFrame, "Frame", "ForeverGoAutoLootSyncFrame")
	if ok and alFrame and alFrame.RegisterEvent then
		alFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
		alFrame:SetScript("OnEvent", function()
			if event ~= "PLAYER_ENTERING_WORLD" and event ~= nil then return end
			if SetCVar and GetCVar then
				local cur = GetCVar("autoLootDefault")
				-- Default auto-loot on for long-press right-click pickup unless the user explicitly turned it off in Hub settings.
				local want = (cur ~= "0" and cur ~= "1") and "1" or cur
				local ui = _G.ForeverGoUI
				if ui and type(ui.Get) == "function" then
					local ok2, v = pcall(ui.Get, "autoLoot")
					if ok2 and v ~= nil then want = v and "1" or "0" end
				end
				if want and want ~= cur then pcall(SetCVar, "autoLootDefault", want) end
			end
		end)
	end
end

local function _fg_interactActionForKey()
	_fg_ensureInteractProxy()
	_fg_nativeInteract = false
	return "FOREVERGO_INTERACT"
end

local function _fg_setInteractBinding(owner, key)
	if not (SetBinding and key) then return end
	if _fg_isClassicAPI() then
		-- ClassicAPI has native INTERACTTARGET (engine binding -> C_PlayerInteractionManager.InteractUnit("anyinteract")).
		-- Used directly for the fishing key (CTRL-SHIFT-F8) reel-in and for any fallback Use binding.
		_fg_setBinding(owner, key, "INTERACTTARGET")
		return
	end
	local action = _fg_interactActionForKey()
	_fg_setBinding(owner, key, action)
	-- Verify the client accepted the named Bindings.xml command; otherwise fall back to CLICK proxy binding.
	if type(GetBindingAction) == "function" then
		local ok, cur = pcall(GetBindingAction, key)
		if (not ok) or cur ~= action then
			_fg_ensureInteractProxy()
			_fg_setBinding(owner, key, "CLICK ForeverGoInteractProxy:LeftButton")
			_fg_print("已回退 Use 键绑定到代理按钮: " .. tostring(GetBindingAction and GetBindingAction(key)))
		end
	end
end
_fg_setInteractBindingKey = function(key) _fg_setInteractBinding(nil, key) end

if not SetOverrideBinding then
	SetOverrideBinding = function(owner, isPriority, key, command)
		if not (key and command) then return end
		if command == "INTERACTTARGET" then
			_fg_setInteractBinding(owner, key)
		else
			_fg_setBinding(owner, key, command)
		end
	end
end

-- With ClassicAPI, soft interact is engine-native (softinteract/anyinteract tokens + SoftTargetInteract CVar).
-- SoftTargetInteract default is 1 = gamepad-only (never active on 1.12 without gamepad flag); set 3 = always on,
-- and widen arc from 0 (hairline straight ahead) to 1 (front cone) so touch players don't have to aim pixel-perfect.
local function _fg_syncSoftTargetCVars()
	if not (_fg_isClassicAPI() and SetCVar and GetCVar) then return end
	local touchOn = true
	local ui = _G.ForeverGoUI
	if ui and type(ui.Session) == "function" then
		local ok, s = pcall(ui.Session)
		if ok and s == false then touchOn = false end
	end
	if not touchOn then return end
	pcall(SetCVar, "SoftTargetInteract", "3")
	local arc = GetCVar("SoftTargetInteractArc")
	if arc == "0" or arc == nil then pcall(SetCVar, "SoftTargetInteractArc", "1") end
end
if type(CreateFrame) == "function" then
	local ok, sf = pcall(_orig_CreateFrame or CreateFrame, "Frame", "ForeverGoSoftTargetCVarFrame")
	if ok and sf and sf.RegisterEvent then
		sf:RegisterEvent("PLAYER_ENTERING_WORLD")
		sf:RegisterEvent("FWT_ENABLED")
		sf:SetScript("OnEvent", function() _fg_syncSoftTargetCVars() end)
	end
end
_fg_syncSoftTargetCVars()

SLASH_FGINTERACT1 = "/fginteract"
SlashCmdList = SlashCmdList or {}
SlashCmdList.FGINTERACT = function(msg)
	msg = string.lower(tostring(msg or ""))
	if string.find(msg, "status", 1, true) or string.find(msg, "help", 1, true) then
		_fg_print("|cffffd100ForeverGo 交互能力检测：|r")
		_fg_print("ClassicAPI: " .. (_fg_isClassicAPI() and ("已加载 (v=" .. tostring(rawget(_G, "CLASSIC_API_VERSION")) .. ")") or "未加载")
			.. "  UnitXP: " .. (type(UnitXP) == "function" and "有" or "无")
			.. "  InteractNearest: " .. (type(InteractNearest) == "function" and "有" or "无"))
		_fg_print("原生 INTERACTTARGET 可用: " .. (type(SetOverrideBinding) == "function" and _fg_isClassicAPI() and "是" or "否")
			.. "  softinteract 目标: " .. tostring(UnitExists and UnitExists("softinteract") and (UnitName and UnitName("softinteract")) or "无"))
		local al = GetCVar and GetCVar("autoLootDefault") or "?"
		_fg_print("SoftTargetInteract=" .. tostring(GetCVar and GetCVar("SoftTargetInteract")) .. " autoLoot=" .. tostring(al))
		local curBind
		if GetBindingAction then local okB, b = pcall(GetBindingAction, "CTRL-SHIFT-F1", true); if okB then curBind = b end end
		local rawBind
		if GetBindingAction then local okB2, b2 = pcall(GetBindingAction, "CTRL-SHIFT-F1", false); if okB2 then rawBind = b2 end end
		_fg_print("Use键 CTRL-SHIFT-F1 当前绑定: " .. tostring(curBind or rawBind or "?") .. " (基础绑定: " .. tostring(rawBind or "?") .. ")")
		return
	end
	if not _fg_performInteract(true) then
		_fg_print("未装交互DLL：请直接在屏幕上长按尸体/目标约0.5秒（原生右键拾取）。")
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
-- Locate an item (by item:ID, numeric ID, or item name string) in bags: returns bag, slot, itemID (bag/slot nil if not in bags).
local function _fg_itemInBags(x)
	local id = _fg_itemID(x)
	if id then
		local res = _fg_scanItem(id)
		if res and res.bag then return res.bag, res.slot, id end
		return nil, nil, id
	end
	if type(x) == "string" and x ~= "" and GetContainerItemLink then
		for b = 0, 4 do
			local n = GetContainerNumSlots and GetContainerNumSlots(b) or 0
			for s = 1, n do
				local link = GetContainerItemLink(b, s)
				if link then
					local nm = GetItemInfo and GetItemInfo(link)
					if nm == x then
						local _, _, lid = string.find(link, "item:(%d+)")
						return b, s, tonumber(lid)
					end
				end
			end
		end
	end
	return nil, nil, nil
end
-- Spell lookups on 1.12.1: GetSpellName/GetSpellTexture take spellbook slot indexes (which ForeverGo's C_SpellBook shim also
-- uses as entry ids). SuperWoW's SpellInfo(spellID) adds name, rank, texture, minRange, maxRange for real spell IDs.
local _fg_spellCache, _fg_slotCache = {}, {}

local function _fg_spellbookMax()
	if GetNumSpellTabs and GetSpellTabInfo then
		local m, t = 1, GetNumSpellTabs()
		for i = 1, t do
			local _, _, off, num = GetSpellTabInfo(i)
			if off and num and off + num > m then m = off + num end
		end
		return m
	end
	return 400
end

local _FG_SPECIAL_SPELL_NAMES = {
	[6603] = { "Attack", "攻击" },
	[75] = { "Auto Shot", "自动射击" },
	[7620] = { "Fishing", "钓鱼" },
}

local function _fg_spellInfoRaw(id)
	if type(SpellInfo) == "function" and type(id) == "number" then
		local ok, n, r, icon, minR, maxR = pcall(SpellInfo, id)
		if ok and type(n) == "string" and n ~= "" then return n, r, icon, minR, maxR end
	end
	return nil
end

local function _fg_findBookIndexByNames(names)
	if not GetSpellName or type(names) ~= "table" then return nil end
	local maxIdx, i = _fg_spellbookMax(), 1
	while i <= maxIdx do
		local ok, name = pcall(GetSpellName, i, BOOKTYPE_SPELL or "spell")
		if not name then break end
		local k
		for k = 1, table.getn(names) do
			if name == names[k] then return i end
		end
		i = i + 1
	end
	return nil
end

-- Resolve to a spellbook slot index: string = highest-rank spell with that name; number = spellbook slot (ForeverGo convention),
-- except reserved spell IDs 6603/75/7620 or out-of-book IDs which resolve by name via SuperWoW or built-in names.
local function _fg_spellbookIndex(idOrName)
	if not GetSpellName then return nil end
	if type(idOrName) == "string" then
		if idOrName == "Attack" or idOrName == "攻击" then return nil end
		local i, found = 1, nil
		local maxIdx = _fg_spellbookMax()
		while i <= maxIdx do
			local ok, name = pcall(GetSpellName, i, BOOKTYPE_SPELL or "spell")
			if not name then break end
			if name == idOrName then found = i end
			i = i + 1
		end
		return found
	end
	if type(idOrName) ~= "number" then return nil end
	local special = _FG_SPECIAL_SPELL_NAMES[idOrName]
	if _fg_isClassicAPI() and type(FindSpellBookSlotByID) == "function" then
		-- ClassicAPI C_SpellBook entries and Slotless attributes carry real spell IDs, not slot indexes.
		local okF, slot = pcall(FindSpellBookSlotByID, idOrName)
		if okF and type(slot) == "number" then return slot end
		if special then return _fg_findBookIndexByNames(special) end
		return nil
	end
	if special then return _fg_findBookIndexByNames(special) end
	local ok, n = pcall(GetSpellName, idOrName, BOOKTYPE_SPELL or "spell")
	if ok and type(n) == "string" and n ~= "" then return idOrName end
	local sn = _fg_spellInfoRaw(idOrName)
	if sn then
		local idx = _fg_spellbookIndex(sn)
		if idx then return idx end
	end
	return nil
end

local function _fg_spellLookup(id)
	if id == nil then return nil end
	local c = _fg_spellCache[id]
	if c then return c end
	local idx = _fg_spellbookIndex(id)
	if idx then
		local ok, n, rank = pcall(GetSpellName, idx, BOOKTYPE_SPELL or "spell")
		local _, icon = nil, nil
		if GetSpellTexture then
			local ok2, tex = pcall(GetSpellTexture, idx, BOOKTYPE_SPELL or "spell")
			if ok2 then icon = tex end
		end
		if ok and n and type(n) == "string" then
			c = { name = n, rank = rank, tex = icon, index = idx }
			_fg_spellCache[id] = c
			return c
		end
	end
	local n, r, icon = _fg_spellInfoRaw(id)
	if n then
		c = { name = n, rank = r, tex = icon, index = nil }
		_fg_spellCache[id] = c
		return c
	end
	return nil
end
local function _fg_spellName(id)
	if type(id) == "string" then return id end
	local c = _fg_spellLookup(id)
	return c and c.name or nil
end
local function _fg_spellTex(id)
	if type(id) == "string" and string.find(id, "Interface\\", 1, true) then return id end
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
-- The action slot holding this spell (matched by icon then name; cached 1s).
local function _fg_findActionSlot(spell)
	if type(spell) ~= "number" and type(spell) ~= "string" then return nil end
	if spell == 6603 or spell == "Attack" or spell == "攻击" then return _fg_attackSlot() end
	local now = GetTime and GetTime() or 0
	local cached = _fg_slotCache[spell]
	if cached and (now - (cached.at or 0)) < 1 then return cached.slot end
	local tex = _fg_spellTex(spell)
	local name = _fg_spellName(spell)
	local slot, iconSlot
	if (tex or name) and GetActionTexture then
		local i
		for i = 1, 120 do
			if HasAction and HasAction(i) then
				local atex = GetActionTexture(i)
				local aname = GetActionText and GetActionText(i)
				if name and aname and aname == name then slot = i; break end
				if atex and tex and atex == tex and not iconSlot then iconSlot = i end
			end
		end
	end
	slot = slot or iconSlot
	_fg_slotCache[spell] = { slot = slot, at = now }
	return slot
end
-- Find any action slot running auto-repeat (Auto Shot / Auto Fire), optionally matching a name or icon.
local function _fg_findAutoRepeatSlot(spell)
	if type(IsAutoRepeatAction) ~= "function" then return nil end
	local tex = spell and _fg_spellTex(spell)
	local i
	for i = 1, 120 do
		if HasAction and HasAction(i) then
			local ok, rep = pcall(IsAutoRepeatAction, i)
			if ok and rep then
				if not spell then return i end
				if tex and GetActionTexture(i) == tex then return i end
			end
		end
	end
	return nil
end
-- Item tooltip / class / use-spell helpers for 1.12.1 (also used as field-level fallbacks when ClassicAPI is present).
local _FG_TIP_NAME = "ForeverGoCompatScanTip"
local _fgTipCache = {}
local function _fg_getTip()
	local t = getglobal(_FG_TIP_NAME)
	if t then return t end
	if not _orig_CreateFrame then return nil end
	local ok, tip = pcall(_orig_CreateFrame, "GameTooltip", _FG_TIP_NAME, UIParent, "GameTooltipTemplate")
	if not ok or not tip then return nil end
	return tip
end

local function _fg_readTipLines(tip)
	local texts, n = {}, 0
	if not tip then return texts end
	local okN, nn = pcall(tip.NumLines, tip)
	if okN and type(nn) == "number" then n = nn end
	local tipName = (tip.GetName and tip:GetName()) or _FG_TIP_NAME
	local i
	for i = 1, n do
		local fs = getglobal(tipName .. "TextLeft" .. i)
		if not fs and getglobal then fs = getglobal(_FG_TIP_NAME .. "TextLeft" .. i) end
		local txt = fs and fs:GetText()
		if type(txt) == "string" and txt ~= "" then
			txt = string.gsub(txt, "|c%x%x%x%x%x%x%x%x", "")
			txt = string.gsub(txt, "|r", "")
			txt = string.gsub(txt, "|T.-|t", "")
			txt = string.gsub(txt, "^%s*(.-)%s*$", "%1")
			if txt ~= "" then texts[table.getn(texts) + 1] = txt end
		end
	end
	return texts
end

local function _fg_scanTip(key, ttl, setupFn)
	local now = GetTime and GetTime() or 0
	local cached = _fgTipCache[key]
	if cached and (now - (cached.t or 0)) < (ttl or 2) then return cached.texts end
	local tip = _fg_getTip()
	if not tip then return cached and cached.texts or nil end
	pcall(tip.ClearLines, tip)
	pcall(tip.SetOwner, tip, UIParent, "ANCHOR_NONE")
	local ok = pcall(setupFn, tip)
	if not ok then return cached and cached.texts or nil end
	local texts = _fg_readTipLines(tip)
	pcall(tip.ClearLines, tip)
	pcall(tip.Hide, tip)
	if table.getn(texts) > 0 then _fgTipCache[key] = { t = now, texts = texts } end
	return texts
end

local function _fg_itemTipLines(id)
	if not id then return nil end
	return _fg_scanTip("item:" .. tostring(id), 15, function(tip)
		if tip.SetHyperlink then tip:SetHyperlink("item:" .. tostring(id)) end
	end)
end

local function _fg_cToolTipBag(bag, slot)
	local key = "b:" .. tostring(bag) .. ":" .. tostring(slot)
	local texts = _fg_scanTip(key, 1.0, function(tip)
		if tip.SetBagItem then tip:SetBagItem(bag, slot) end
	end)
	if not texts then return nil end
	local lines = {}
	for i = 1, table.getn(texts) do lines[i] = { leftText = texts[i] } end
	return { lines = lines }
end

local function _fg_cToolTipInventory(unit, slot)
	local u = unit or "player"
	local key = "u:" .. tostring(u) .. ":" .. tostring(slot)
	local texts = _fg_scanTip(key, 1.0, function(tip)
		if tip.SetInventoryItem then tip:SetInventoryItem(u, slot) end
	end)
	if not texts then return nil end
	local lines = {}
	for i = 1, table.getn(texts) do lines[i] = { leftText = texts[i] } end
	return { lines = lines }
end

local function _fg_has(s, sub) return type(s) == "string" and string.find(s, sub, 1, true) ~= nil end
local function _fg_hasLower(s, sub) return type(s) == "string" and string.find(string.lower(s), sub, 1, true) ~= nil end

local function _fg_classSub(typeStr, subStr)
	local t, st = tostring(typeStr or ""), tostring(subStr or "")
	if _fg_has(t, "武器") or _fg_hasLower(t, "weapon") then
		local sub = 0
		if _fg_has(st, "鱼竿") or _fg_hasLower(st, "fishing") then sub = 20
		elseif _fg_has(st, "弓") or _fg_hasLower(st, "bow") then sub = 2
		elseif _fg_has(st, "火枪") or _fg_has(st, "枪") or _fg_hasLower(st, "gun") then sub = 3
		elseif _fg_has(st, "弩") or _fg_hasLower(st, "crossbow") then sub = 18
		elseif _fg_has(st, "魔杖") or _fg_hasLower(st, "wand") then sub = 19
		elseif _fg_has(st, "匕首") or _fg_hasLower(st, "dagger") then sub = 15
		elseif _fg_has(st, "法杖") or _fg_has(st, "杖") or _fg_hasLower(st, "staff") then sub = 10
		elseif _fg_has(st, "单手剑") or _fg_hasLower(st, "one-hand") then sub = 7
		elseif _fg_has(st, "双手剑") or _fg_hasLower(st, "two-hand") then sub = 8
		elseif _fg_has(st, "剑") or _fg_hasLower(st, "sword") then sub = 7 end
		return 2, sub
	elseif _fg_has(t, "护甲") or _fg_hasLower(t, "armor") then
		local sub = 0
		if _fg_has(st, "布甲") or _fg_hasLower(st, "cloth") then sub = 1
		elseif _fg_has(st, "皮甲") or _fg_hasLower(st, "leather") then sub = 2
		elseif _fg_has(st, "锁甲") or _fg_hasLower(st, "mail") then sub = 3
		elseif _fg_has(st, "板甲") or _fg_hasLower(st, "plate") then sub = 4
		elseif _fg_has(st, "盾") or _fg_hasLower(st, "shield") then sub = 6 end
		return 4, sub
	elseif _fg_has(t, "消耗") or _fg_hasLower(t, "consumable") or _fg_has(t, "药水") then
		local sub = 0
		if _fg_has(st, "绷带") or _fg_hasLower(st, "bandage") then sub = 7
		elseif _fg_has(st, "食物") or _fg_has(st, "饮料") or _fg_hasLower(st, "food") or _fg_hasLower(st, "drink") then sub = 5
		elseif _fg_has(st, "卷轴") or _fg_hasLower(st, "scroll") then sub = 4
		elseif _fg_has(st, "合剂") or _fg_has(st, "药剂") or _fg_hasLower(st, "elixir") then sub = 2
		elseif _fg_has(st, "药水") or _fg_hasLower(st, "potion") then sub = 1 end
		return 0, sub
	elseif _fg_has(t, "任务") or _fg_hasLower(t, "quest") then return 12, 0
	elseif _fg_has(t, "贸易") or _fg_has(t, "商品") or _fg_hasLower(t, "trade") then
		return 7, (_fg_has(st, "爆炸") or _fg_hasLower(st, "explosive")) and 2 or 0
	elseif _fg_has(t, "容器") or _fg_has(t, "袋") or _fg_has(t, "包") or _fg_hasLower(t, "bag") or _fg_hasLower(t, "container") then return 1, 0
	elseif _fg_has(t, "配方") or _fg_hasLower(t, "recipe") then return 9, 0
	elseif _fg_has(t, "弹药") or _fg_hasLower(t, "ammo") then return 6, 0 end
	return nil, nil
end

local function _fg_itemInfoInstant(x)
	local id = _fg_itemID(x)
	if not id and type(x) == "number" then id = x end
	if not id and type(x) == "string" then
		local _, _, m = string.find(x, "item:(%d+)")
		if m then id = tonumber(m) end
	end
	if not id or not GetItemInfo then return id end
	local ok, name, link, q, ilvl, mlv, itype, isub, stack, eloc, tex = pcall(GetItemInfo, id)
	if not ok or not name then return id end
	local classID, subClassID = _fg_classSub(itype, isub)
	if eloc == nil or eloc == 0 then eloc = "" end
	return id, itype, isub, eloc, tex, classID, subClassID
end

local function _fg_itemUseSpell(id)
	if not id then return nil end
	local texts = _fg_itemTipLines(id)
	if not texts then return nil end
	local trig = rawget(_G, "ITEM_SPELL_TRIGGER_ONUSE")
	local i
	for i = 2, table.getn(texts) do
		local line = texts[i]
		local s = nil
		if trig and trig ~= "" and string.sub(line, 1, string.len(trig)) == trig then
			s = string.sub(line, string.len(trig) + 1)
		elseif string.sub(line, 1, 6) == "使用" then
			s = string.sub(line, 7)
		elseif string.sub(line, 1, 4) == "Use:" then
			s = string.sub(line, 5)
		end
		if s then
			-- Never put UTF-8 "：" inside Lua [] classes (matches single bytes and corrupts text).
			s = string.gsub(s, "^%s*", "")
			if string.sub(s, 1, 1) == ":" then s = string.sub(s, 2)
			elseif string.sub(s, 1, 3) == "：" then s = string.sub(s, 4) end
			s = string.gsub(s, "^%s*", "")
			s = string.gsub(s, "%s*%(.*%)$", "")
			if s ~= "" then return s end
		end
	end
	return nil
end

local function _fg_itemPools(id)
	if not id then return false, false end
	local texts = _fg_itemTipLines(id)
	if not texts then return false, false end
	local heal, mana = false, false
	local i
	for i = 2, table.getn(texts) do
		local l = texts[i]
		if not heal and ((_fg_has(l, "生命") and (_fg_has(l, "恢复") or _fg_has(l, "回复"))) or (_fg_hasLower(l, "health") and (_fg_hasLower(l, "restore") or _fg_hasLower(l, "regenerat")))) then heal = true end
		if not mana and ((_fg_has(l, "法力") and (_fg_has(l, "恢复") or _fg_has(l, "回复"))) or (_fg_hasLower(l, "mana") and _fg_hasLower(l, "restore"))) then mana = true end
	end
	return heal, mana
end

local function _fg_itemHarmful(id)
	if not id then return nil end
	local texts = _fg_itemTipLines(id)
	if not texts then return nil end
	local trig = rawget(_G, "ITEM_SPELL_TRIGGER_ONUSE") or "使用"
	local i
	for i = 2, table.getn(texts) do
		local l = texts[i]
		if string.sub(l, 1, string.len(trig)) == trig or string.find(l, "^使用") or string.find(l, "^Use:") then
			if (_fg_has(l, "伤害") and _fg_has(l, "造成")) or (_fg_hasLower(l, "damage") and _fg_hasLower(l, "explos")) then return true end
			if _fg_hasLower(l, "inflict") and _fg_hasLower(l, "damage") then return true end
		end
	end
	return nil
end

if not C_Item then
	C_Item = {
		GetItemInfo = function(x) if GetItemInfo then return GetItemInfo(x) end end,
		GetItemInfoInstant = _fg_itemInfoInstant,
		GetItemNameByID = function(x) if GetItemInfo then return (GetItemInfo(x)) end end,
		GetItemSpell = function(x)
			local id = _fg_itemID(x)
			if id then return _fg_itemUseSpell(id) end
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
		IsEquippableItem = function(it)
			local id = _fg_itemID(it) or it
			if not id or not GetItemInfo then return false end
			local ok, n, l, q, il, ml, t, st, sc, eloc = pcall(GetItemInfo, id)
			if not ok or not n then return false end
			return eloc ~= nil and eloc ~= "" and eloc ~= 0
		end,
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
		IsHarmfulItem = function(it)
			local id = _fg_itemID(it) or it
			if type(IsHarmfulItem) == "function" then
				local ok, v = pcall(IsHarmfulItem, it)
				if ok and (v == true or v == 1) then return true end
			end
			return _fg_itemHarmful(id)
		end,
		IsUsableItem = function(x)
			local res = _fg_scanItem(_fg_itemID(x))
			if res and res.count > 0 then return true, false end
			return false, false
		end,
		DoesItemExistByID = function(x) local id = _fg_itemID(x); if not id then return false end local res = _fg_scanItem(id); return (res ~= nil and (res.count or 0) > 0) or (C_Item.IsEquippedItem and C_Item.IsEquippedItem(x) and true or false) end,
		PickupItem = function(x)
			local b, s = _fg_itemInBags(x)
			if b and s and PickupContainerItem then return PickupContainerItem(b, s) end
		end,
		IsItemInRange = function(x, unit)
			if not unit or not (UnitExists and UnitExists(unit)) then return nil end
			local b, s, id = _fg_itemInBags(x)
			local tex = (id and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (b and s and GetContainerItemInfo and GetContainerItemInfo(b, s))
			if tex and GetActionTexture then
				local i
				for i = 1, 120 do
					if HasAction and HasAction(i) and GetActionTexture(i) == tex and IsActionInRange then
						local ok, r = pcall(IsActionInRange, i)
						if ok and r ~= nil then return (r == 1 or r == true) and 1 or 0 end
					end
				end
			end
			return nil
		end,
		RequestLoadItemDataByID = function() end,
	}
end
if not C_Spell then
	C_Spell = {
		GetSpellInfo = function(id)
			local idx = _fg_spellbookIndex(id)
			local name, rank, icon
			if idx and GetSpellName then
				name, rank = GetSpellName(idx, BOOKTYPE_SPELL or "spell")
				if GetSpellTexture then icon = select(1, GetSpellTexture(idx, BOOKTYPE_SPELL or "spell")) end
			end
			local sn, sr, sicon, minR, maxR = nil, nil, nil, 0, 0
			if type(id) == "number" then sn, sr, sicon, minR, maxR = _fg_spellInfoRaw(id) end
			name = name or sn
			if not name then return nil end
			return { name = name, rank = rank or sr, subName = rank or sr, iconID = icon or sicon, castTime = 0, minRange = minR or 0, maxRange = maxR or 0, spellID = idx or id }
		end,
		GetSpellTexture = function(id)
			return _fg_spellTex(id)
		end,
		GetSpellCooldown = function(id)
			local start, dur, en = 0, 0, 1
			local idx = _fg_spellbookIndex(id)
			if GetSpellCooldown and idx then
				local ok, s, d, e = pcall(GetSpellCooldown, idx, BOOKTYPE_SPELL or "spell")
				if ok then start, dur, en = s or 0, d or 0, e or 1 end
			end
			if (not dur or dur == 0) and GetSpellCooldown and type(id) == "string" then
				local ok, s, d, e = pcall(GetSpellCooldown, id)
				if ok and s then start, dur, en = s or 0, d or 0, e or 1 end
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
			-- Vanilla 1.12.1 has neither IsUsableSpell nor spell names on action slots (GetActionText returns macro text only):
			-- matching a slot by icon alone mis-tints unrelated slot-free wheel spells, turning full-mana usable skills dark
			-- blue / grey. Keep slot-free spell icons bright; native action buttons still tint via C_ActionBar.IsUsableAction.
			return true, false
		end,
		IsSpellInRange = function(id, unit)
			local targetUnit = unit or "target"
			local slot = _fg_findActionSlot(id)
			if slot and IsActionInRange then
				local ok, r = pcall(IsActionInRange, slot)
				if ok and r ~= nil then
					return (r == 1 or r == true) and 1 or 0
				end
			end
			-- SuperWoW max range + UnitXP distance fallback when the spell is not on an action bar.
			if UnitExists and UnitExists(targetUnit) and _fg_hasXP3() then
				local maxR
				if type(id) == "number" then local _, _, _, _, mr = _fg_spellInfoRaw(id); maxR = mr end
				if maxR and maxR > 0 then
					local d = _fg_unitDistYards(targetUnit)
					if d then return d <= maxR and 1 or 0 end
				end
			end
			return nil
		end,
		IsSpellHarmful = function() return false end,
		IsSpellDataCached = function() return true end,
		IsCurrentSpell = function(id)
			local slot = _fg_findActionSlot(id)
			if slot and IsCurrentAction then
				local ok, cur = pcall(IsCurrentAction, slot)
				if ok and cur ~= nil then return cur and true or false end
			end
			if id == 6603 and type(_fg_auto_attacking) == "boolean" then return _fg_auto_attacking end
			return false
		end,
		IsAutoAttackSpell = function(id) return id == 6603 or id == "Attack" or id == "攻击" end,
		IsAutoRepeatSpell = function(id)
			local slot = _fg_findAutoRepeatSlot(id) or _fg_findActionSlot(id)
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
			return nil
		end,
		GetSpellSubtext = function(id)
			local idx = _fg_spellbookIndex(id)
			if idx and GetSpellName then
				local ok, _, rank = pcall(GetSpellName, idx, BOOKTYPE_SPELL or "spell")
				if ok and rank then return tostring(rank) end
			end
			local _, sr = _fg_spellInfoRaw(type(id) == "number" and id or -1)
			return sr and tostring(sr) or ""
		end,
		GetSpellDescription = function() return "" end,
		GetSpellPowerCost = function() return {} end,
		GetAuraStatChanges = function() return nil end,
		GetBaseSpell = function(id) return id end,
		GetOverrideSpell = function(id) return id end,
		GetTargetSpellID = function() return nil end,
		TargetSpellIsEnchanting = function() return false end,
		RequestLoadSpellData = function() end,
		IsSpellPassive = function(id)
			local idx = _fg_spellbookIndex(id)
			if idx and type(IsSpellPassive) == "function" then
				local ok, p = pcall(IsSpellPassive, idx, BOOKTYPE_SPELL or "spell")
				if ok then return p and true or false end
			end
			return false
		end,
		PickupSpell = function(id)
			local idx = _fg_spellbookIndex(id)
			if idx and PickupSpell then return PickupSpell(idx, BOOKTYPE_SPELL or "spell") end
		end,
	}
end

-- Vanilla 1.12.1 lacks these globals; provide them on top of the helpers above.
if not GetSpellInfo then
	GetSpellInfo = function(id)
		local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id)
		if info then return info.name, info.subName, info.iconID end
		return nil
	end
end
if not IsAttackSpell then
	IsAttackSpell = function(nameOrId)
		if nameOrId == 6603 then return true end
		local name = type(nameOrId) == "string" and nameOrId or C_Spell.GetSpellName(nameOrId)
		if name ~= "Attack" and name ~= "攻击" then return false end
		return _fg_attackSlot() ~= nil
	end
end
if not IsAutoRepeatSpell then
	IsAutoRepeatSpell = function(nameOrId)
		return _fg_findAutoRepeatSlot(nameOrId) ~= nil
	end
end
if not GetActionInfo then
	local _fg_actInfoCache = {}
	GetActionInfo = function(slot)
		if not HasAction or not HasAction(slot) then return nil end
		local now = GetTime and GetTime() or 0
		local c = _fg_actInfoCache[slot]
		if c and now - c.at < 1 then return _fg_unpack(c.res) end
		local res
		if IsAttackAction and IsAttackAction(slot) then
			res = { "spell", 6603 }
		else
			local tex = GetActionTexture and GetActionTexture(slot)
			if tex and GetSpellName then
				local maxIdx, i = _fg_spellbookMax(), 1
				while i <= maxIdx do
					local n = GetSpellName(i, BOOKTYPE_SPELL or "spell")
					if not n then break end
					local st = GetSpellTexture and GetSpellTexture(i, BOOKTYPE_SPELL or "spell")
					if st and st == tex then res = { "spell", i }; break end
					i = i + 1
				end
			end
			if not res and tex and GetContainerItemInfo then
				for b = 0, 4 do
					local n = GetContainerNumSlots and GetContainerNumSlots(b) or 0
					for s = 1, n do
						if GetContainerItemInfo(b, s) == tex then
							local link = GetContainerItemLink and GetContainerItemLink(b, s)
							local _, _, iid = string.find(link or "", "item:(%d+)")
							if iid then res = { "item", tonumber(iid) }; break end
						end
					end
					if res then break end
				end
			end
			res = res or { "action", slot }
		end
		_fg_actInfoCache[slot] = { res = res, at = now }
		return _fg_unpack(res)
	end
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
			local isPass = false
			if type(IsSpellPassive) == "function" then
				local okp, pv = pcall(IsSpellPassive, slot, BOOKTYPE_SPELL or "spell")
				if okp and pv then isPass = true end
			end
			return { itemType = 1, name = name, subName = rank, iconID = tok and icon or nil, spellID = slot, actionID = slot, isPassive = isPass, isOffSpec = false }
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
	_fg_containerStubSort = true
	C_Container = {
		GetContainerNumSlots = function(bag) return GetContainerNumSlots and GetContainerNumSlots(bag) or 0 end,
		GetContainerItemInfo = function(bag, slot)
			if not GetContainerItemInfo then return nil end
			local tex, count, locked, quality, readable, lootable = GetContainerItemInfo(bag, slot)
			local link = GetContainerItemLink and GetContainerItemLink(bag, slot)
			if not tex then return nil end
			local iid = nil
			if link then local _, _, m = string.find(link, "item:(%d+)"); if m then iid = tonumber(m) end end
			local iname = iid and GetItemInfo and (GetItemInfo(iid)) or nil
			return { itemID = iid, itemName = iname, iconFileID = tex, stackCount = count or 1, isLocked = locked, quality = quality or 1, isReadable = readable, hasLoot = lootable, hyperlink = link, isBound = false }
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
		GetContainerItemQuestInfo = function(bag, slot)
			local link = GetContainerItemLink and GetContainerItemLink(bag, slot)
			if not link or not GetItemInfo then return { isQuestItem = false, isActive = false } end
			local ok, nm, lk, q, il, ml, it, ist = pcall(GetItemInfo, link)
			local isQ = ok and (string.find(tostring(it or ""), "任务", 1, true) ~= nil or string.find(string.lower(tostring(it or "")), "quest", 1, true) ~= nil)
			return { isQuestItem = isQ and true or false, questID = nil, isActive = isQ and true or false }
		end,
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
-- Vanilla 1.12.1: GetGossipAvailableQuests returns 5 values per quest (title, level, isLowLevel, isDaily, isRepeatable);
-- GetGossipActiveQuests returns 4 (title, level, isLowLevel, isComplete). Select* takes the 1-based index (not questID).
local function _fg_gossipPairs(getter, stride, isActive)
	local out = {}
	if not getter then return out end
	local r = _fg_args(pcall(getter))
	if not r[1] then return out end
	local total = (r.n or 1) - 1
	local k = 0
	while (k + 1) * stride <= total do
		local base = 2 + k * stride  -- r[1] is pcall's success boolean; return values start at r[2]
		local title, level = r[base], r[base + 1]
		if title and title ~= "" then
			local done = isActive and r[base + 3] and r[base + 3] ~= 0 and r[base + 3] ~= false and true or false
			table.insert(out, { questID = k + 1, index = k + 1, title = title, level = level, isComplete = done })
		end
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
do
	local g = C_GossipInfo or {}
	if not g.GetOptions then g.GetOptions = _fg_gossipOptions end
	if not g.GetAvailableQuests then g.GetAvailableQuests = function() return _fg_gossipPairs(GetGossipAvailableQuests, 5, false) end end
	if not g.GetActiveQuests then g.GetActiveQuests = function() return _fg_gossipPairs(GetGossipActiveQuests, 4, true) end end
	if not g.SelectOption then g.SelectOption = function(id) if SelectGossipOption then return SelectGossipOption(id) end end end
	if not g.SelectAvailableQuest then g.SelectAvailableQuest = function(id) if SelectGossipAvailableQuest then return SelectGossipAvailableQuest(id) end end end
	if not g.SelectActiveQuest then g.SelectActiveQuest = function(id) if SelectGossipActiveQuest then return SelectGossipActiveQuest(id) end end end
	if not g.CloseGossip then g.CloseGossip = function() if CloseGossip then return CloseGossip() end end end
	if not g.GetText then g.GetText = function() return GetGossipText and GetGossipText() or "" end end
	C_GossipInfo = g
end
if not C_QuestLog then
	C_QuestLog = {
		__fg_stub = true,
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
		__fg_stub = true,
		GetMountIDs = function() return {} end,
		GetMountInfoByID = function() return nil end,
		GetMountFromSpell = function() return nil end,
		SummonByID = function() end,
	}
end
if not C_EditMode then
	C_EditMode = {
		GetLayouts = function() return { layouts = {}, activeLayout = 1 } end,
		ConvertLayoutInfoToString = function() return "" end,
	}
end
if not C_Bank then C_Bank = { FetchNumPurchasedBankTabs = function() return 0 end } end
if not C_PaperDollInfo then
	_fg_paperEnchantStub = true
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
	_fg_tooltipStub = true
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

-- Field-level API completion (never overwrites native functions provided by WoW 1.12 or ClassicAPI).
do
	local capi = _fg_isClassicAPI()

	-- C_Item extras (field-level fill for partial native C_Item tables)
	if type(C_Item) == "table" then
		C_Item.GetItemInfoInstant = C_Item.GetItemInfoInstant or _fg_itemInfoInstant
		if not C_Item.GetItemSpell then
			C_Item.GetItemSpell = function(x) return _fg_itemUseSpell(_fg_itemID(x) or x) end
		end
	end
	if type(C_Item) == "table" and not C_Item.IsHarmfulItem then
		C_Item.IsHarmfulItem = function(it)
			if type(IsHarmfulItem) == "function" then
				local ok, v = pcall(IsHarmfulItem, it)
				if ok then
					if v == true or v == 1 then return true end
					if v == false then return false end
				end
			end
			return _fg_itemHarmful(_fg_itemID(it) or it)
		end
	end
	_G._fg_itemPools = _fg_itemPools

	-- C_TooltipInfo: fill only when client/ClassicAPI didn't provide real ones (our stub returned nil above).
	if type(C_TooltipInfo) ~= "table" then C_TooltipInfo = {} end
	if C_TooltipInfo.GetBagItem == nil or _fg_tooltipStub == true then
		C_TooltipInfo.GetBagItem = function(bag, slot) return _fg_cToolTipBag(bag, slot) end
	end
	if C_TooltipInfo.GetInventoryItem == nil or _fg_tooltipStub == true then
		C_TooltipInfo.GetInventoryItem = function(unit, slot) return _fg_cToolTipInventory(unit, slot) end
	end

	-- C_PaperDollInfo.GetTemporaryEnchantmentInfo via native GetWeaponEnchantInfo
	local function _fg_tempEnchant(invSlot)
		if type(GetWeaponEnchantInfo) ~= "function" then return nil end
		local ok, has, exp, charges, eid
		if invSlot ~= nil then
			ok, has, exp, charges, eid = pcall(GetWeaponEnchantInfo, invSlot)
		end
		if not ok or not has then
			ok, has, exp, charges, eid = pcall(GetWeaponEnchantInfo)
		end
		if not ok or not has then return nil end
		local ms = tonumber(exp) or 0
		return { hasExpirationTime = ms > 0, expirationTime = ms, remainingTimeMs = ms, charges = charges or 0, enchantID = tonumber(eid) or 0 }
	end
	if type(C_PaperDollInfo) ~= "table" then C_PaperDollInfo = {} end
	C_PaperDollInfo.GetTemporaryEnchantmentInfo = C_PaperDollInfo.GetTemporaryEnchantmentInfo or _fg_tempEnchant
	if capi == false or _fg_paperEnchantStub then
		C_PaperDollInfo.GetTemporaryEnchantmentInfo = _fg_tempEnchant
	end

	-- C_UnitAuras.GetPlayerAuraBySpellID fallback (icon match against player buffs)
	if type(C_UnitAuras) == "table" and not C_UnitAuras.GetPlayerAuraBySpellID then
		C_UnitAuras.GetPlayerAuraBySpellID = function(spellID)
			if not spellID or not UnitBuff then return nil end
			local wantTex = nil
			if type(C_Spell) == "table" and type(C_Spell.GetSpellTexture) == "function" then
				local okT, tx = pcall(C_Spell.GetSpellTexture, spellID)
				if okT then wantTex = tx end
			end
			local i
			for i = 1, 32 do
				local tex, apps = UnitBuff("player", i)
				if not tex then break end
				if wantTex and tex == wantTex then
					return { spellId = spellID, icon = tex, applications = apps or 0, duration = 0, expirationTime = 0, isHarmful = false, isHelpful = true }
				end
			end
			return nil
		end
	end

	-- C_Spell missing pure shims on partial native table
	if type(C_Spell) == "table" then
		C_Spell.GetOverrideSpell = C_Spell.GetOverrideSpell or function(id) return id end
		C_Spell.GetBaseSpell = C_Spell.GetBaseSpell or function(id) return id end
		C_Spell.TargetSpellIsEnchanting = C_Spell.TargetSpellIsEnchanting or function() return false end
		C_Spell.GetTargetSpellID = C_Spell.GetTargetSpellID or function() return nil end
		C_Spell.IsAutoAttackSpell = C_Spell.IsAutoAttackSpell or function(id) return id == 6603 end
	end

	-- C_SpellBook field fills
	if type(C_SpellBook) == "table" then
		local sb = C_SpellBook
		local function bookTypeStr(bank)
			if bank == 1 or (type(Enum) == "table" and Enum.SpellBookSpellBank and bank == Enum.SpellBookSpellBank.Pet) then
				return BOOKTYPE_PET or "pet"
			end
			return BOOKTYPE_SPELL or "spell"
		end
		if not sb.GetSpellBookItemName then
			sb.GetSpellBookItemName = function(slot, bank)
				if not GetSpellName then return nil end
				local ok, n = pcall(GetSpellName, slot, bookTypeStr(bank))
				if ok then return n end
			end
		end
		if not sb.GetSpellBookItemTexture then
			sb.GetSpellBookItemTexture = function(slot, bank)
				if not GetSpellTexture then return nil end
				local ok, t = pcall(GetSpellTexture, slot, bookTypeStr(bank))
				if ok then return t end
			end
		end
		if not sb.IsSpellInSpellBook then
			sb.IsSpellInSpellBook = function(spell, bank)
				if capi and type(FindSpellBookSlotByID) == "function" and type(spell) == "number" then
					local ok, s = pcall(FindSpellBookSlotByID, spell)
					return (ok and type(s) == "number") and true or false
				end
				return _fg_spellbookIndex(spell) ~= nil
			end
		end
		if not sb.IsSpellKnownOrInSpellBook then
			sb.IsSpellKnownOrInSpellBook = function(spell, bank)
				if type(spell) ~= "number" and type(spell) ~= "string" then return false end
				if type(IsSpellKnown) == "function" and type(spell) == "number" then
					local ok, k = pcall(IsSpellKnown, spell, bank)
					if ok and (k == true or k == 1) then return true end
				end
				if capi and type(FindSpellBookSlotByID) == "function" and type(spell) == "number" then
					local ok, s = pcall(FindSpellBookSlotByID, spell)
					if ok and type(s) == "number" then return true end
				end
				if _fg_spellbookIndex(spell) ~= nil then return true end
				return false
			end
		end
		sb.FindSpellOverrideByID = sb.FindSpellOverrideByID or function(id) return id end
		sb.FindBaseSpellByID = sb.FindBaseSpellByID or function(id) return id end
	end

	-- C_ActionBar field fills
	if type(C_ActionBar) == "table" then
		local ab = C_ActionBar
		ab.GetMultiCastBarIndex = ab.GetMultiCastBarIndex or function() return 1 end
		ab.PickupAction = ab.PickupAction or function(slot) if PickupAction then return pcall(PickupAction, slot) end end
		ab.GetActionTexture = ab.GetActionTexture or function(slot) if GetActionTexture then return GetActionTexture(slot) end end
		ab.IsActionInRange = ab.IsActionInRange or function(slot) if IsActionInRange then return IsActionInRange(slot) end end
	end

	-- C_ToyBox / C_PetJournal safe empty defaults so journal loops never call nil
	if type(C_ToyBox) ~= "table" then C_ToyBox = {} end
	C_ToyBox.GetToyFromIndex = C_ToyBox.GetToyFromIndex or function() return nil end
	C_ToyBox.GetNumToys = C_ToyBox.GetNumToys or function() return 0 end
	C_ToyBox.GetNumFilteredToys = C_ToyBox.GetNumFilteredToys or C_ToyBox.GetNumToys
	C_ToyBox.GetToyInfo = C_ToyBox.GetToyInfo or function() return nil, nil, nil end

	-- Pure-Lua bag sorter (used only when native C_Container.SortDoesBags isn't present)
	local _fg_sortActive = false
	local function _fg_collectBagSlots()
		local list = {}
		if not (GetContainerNumSlots and GetContainerItemLink) then return list end
		local b
		for b = 0, 4 do
			local n = GetContainerNumSlots(b) or 0
			local s
			for s = 1, n do
				local link = GetContainerItemLink(b, s)
				if link then
					local _, _, id = string.find(link, "item:(%d+)")
					local iid = tonumber(id) or 0
					local _, _, q, il = GetItemInfo and GetItemInfo(iid) or nil
					list[table.getn(list) + 1] = { bag = b, slot = s, id = iid, q = tonumber(q) or 0, il = tonumber(il) or 0 }
				end
			end
		end
		return list
	end
	local function _fg_sortBagsFallback()
		if _fg_sortActive then return end
		if InCombatLockdown and InCombatLockdown() then return end
		local slots = _fg_collectBagSlots()
		local target = {}
		local i
		for i = 1, table.getn(slots) do target[i] = slots[i] end
		table.sort(target, function(a, b)
			if a.q ~= b.q then return a.q > b.q end
			if a.il ~= b.il then return a.il > b.il end
			return a.id < b.id
		end)
		_fg_sortActive = true
		local frame = getglobal("ForeverGoBagSortFrame")
		if not frame and _orig_CreateFrame then
			local ok, f = pcall(_orig_CreateFrame, "Frame", "ForeverGoBagSortFrame")
			if ok then frame = f end
		end
		if not frame then _fg_sortActive = false return end
		local elapsed, swaps = 0, 0
		frame:Show()
		frame:SetScript("OnUpdate", function()
			local dt = arg1 or 0
			elapsed = elapsed + dt
			if elapsed < 0.15 then return end
			elapsed = 0
			if (InCombatLockdown and InCombatLockdown()) or (CursorHasItem and CursorHasItem()) or swaps >= 45 then
				_fg_sortActive = false
				frame:Hide()
				return
			end
			local cur = _fg_collectBagSlots()
			if table.getn(cur) ~= table.getn(target) then _fg_sortActive = false; frame:Hide(); return end
			-- map itemID -> list of positions in target
			-- find first position whose item id differs, swap with a later position holding needed item id
			for k = 1, table.getn(cur) do
				local okSwap = false
				local have = cur[k].id
				local want = target[k].id
				if have ~= want then
					local m
					for m = k + 1, table.getn(cur) do
						if cur[m].id == want then
							local a, b = cur[k], cur[m]
							if PickupContainerItem then
								pcall(PickupContainerItem, a.bag, a.slot)
								pcall(PickupContainerItem, b.bag, b.slot)
							end
							cur[k], cur[m] = cur[m], cur[k]
							swaps = swaps + 1
							okSwap = true
							break
						end
					end
				end
				if okSwap then return end
			end
			_fg_sortActive = false
			frame:Hide()
		end)
	end
	if type(C_Container) == "table" and not C_Container.SortBags then C_Container.SortBags = _fg_sortBagsFallback end
	-- Shim SortBags is currently an empty function; replace only our known shim on pure 1.12 (native ClassicAPI kept).
	if type(C_Container) == "table" and capi == false and _fg_containerStubSort then
		C_Container.SortBags = _fg_sortBagsFallback
	end
	if type(C_Container) == "table" then
		local c = C_Container
		c.GetContainerItemLink = c.GetContainerItemLink or function(bag, slot) if GetContainerItemLink then return GetContainerItemLink(bag, slot) end end
		c.ContainerIDToInventoryID = c.ContainerIDToInventoryID or function(bag)
			if type(_G.ContainerIDToInventoryID) == "function" then
				local ok, v = pcall(_G.ContainerIDToInventoryID, bag)
				if ok then return v end
			end
			local b = tonumber(bag)
			if b and b >= 1 and b <= 4 then return 19 + b end
			return nil
		end
		c.GetBagName = c.GetBagName or function(bag) if _G.GetBagName then return _G.GetBagName(bag) end return nil end
	end
end

do
	local capi = _fg_isClassicAPI()

	local function iconKey(tex)
		if type(tex) ~= "string" then return nil end
		return string.lower(string.match(tex, "([^\\]+)$") or tex)
	end

	local mntList, mntBuiltAt = nil, -100
	local mntIconSet = {}

	local function buildMounts()
		local now = GetTime and GetTime() or 0
		if mntList and (now - mntBuiltAt) < 20 then return mntList end
		local out, icons = {}, {}
		local nativeGetMount = nil
		if capi and type(C_MountJournal) == "table" and type(C_MountJournal.GetMountFromSpell) == "function" then
			nativeGetMount = C_MountJournal.GetMountFromSpell
		end
		if GetNumSpellTabs and GetSpellTabInfo and GetSpellName then
			local numTabs = GetNumSpellTabs() or 0
			local t
			for t = 1, numTabs do
				local tabName, _, off, count = GetSpellTabInfo(t)
				if tabName and off and count then
					local i
					for i = off + 1, off + count do
						local okN, name, sub = pcall(GetSpellName, i, BOOKTYPE_SPELL or "spell")
						if okN and type(name) == "string" and name ~= "" then
							local isPass = false
							if type(IsSpellPassive) == "function" then
								local okP, pv = pcall(IsSpellPassive, i, BOOKTYPE_SPELL or "spell")
								if okP and pv then isPass = true end
							end
							local tex = nil
							if type(GetSpellTexture) == "function" then
								local okI, tv = pcall(GetSpellTexture, i, BOOKTYPE_SPELL or "spell")
								if okI and type(tv) == "string" then tex = tv end
							end
							local spellID = nil
							if capi and type(C_SpellBook) == "table" and type(C_SpellBook.GetSpellBookItemInfo) == "function" then
								local okB, info = pcall(C_SpellBook.GetSpellBookItemInfo, i, 0)
								if okB and type(info) == "table" then spellID = info.spellID end
							end
							local mid = nil
							if nativeGetMount and spellID then
								local okM, mv = pcall(nativeGetMount, spellID)
								if okM and mv ~= nil and mv ~= false then mid = mv end
							elseif not nativeGetMount and tex then
								local ik = iconKey(tex)
								if ik and string.find(ik, "mount", 1, true) then mid = i end
							end
							if mid and not isPass then
								local sid = spellID or i
								local midId = tonumber(mid) or mid
								out[table.getn(out) + 1] = { id = midId, spellID = sid, slot = i, name = name, icon = tex }
								local ik = iconKey(tex)
								if ik then icons[ik] = true end
							end
						end
					end
				end
			end
		end
		mntList, mntBuiltAt, mntIconSet = out, now, icons
		return mntList
	end

	local function findMountEntry(mid)
		local list = buildMounts()
		local i
		for i = 1, table.getn(list) do
			if list[i].id == mid or list[i].spellID == mid then return list[i] end
		end
		return nil
	end

	function _fg_isMountedImpl()
		if not UnitBuff then return false end
		buildMounts()
		local i
		for i = 1, 32 do
			local tex = UnitBuff("player", i)
			if not tex then break end
			local ik = iconKey(tex)
			if ik and mntIconSet[ik] then return true end
		end
		return false
	end

	if type(C_MountJournal) ~= "table" then C_MountJournal = {} end
	local mj = C_MountJournal
	local mjForce = mj.__fg_stub == true
	mj.__fg_stub = nil
	if mjForce or not mj.GetMountIDs then
		mj.GetMountIDs = function()
			local list, out = buildMounts(), {}
			local i
			for i = 1, table.getn(list) do out[i] = list[i].id end
			return out
		end
	end
	if mjForce or not mj.GetMountInfoByID then
		mj.GetMountInfoByID = function(mid)
			local e = findMountEntry(mid)
			if not e then return nil end
			local name, spellID, icon = e.name, e.spellID or e.id, e.icon
			local sid = tonumber(spellID) or spellID
			if type(spellID) == "number" and type(GetSpellInfo) == "function" then
				local okS, nm, _, tx = pcall(GetSpellInfo, spellID)
				if okS and nm then
					-- ClassicAPI GetSpellInfo(spellID): icon at pos 3 when called with a real spellID, or pos 3 with slot; keep our book icon if set.
					name = name or nm
				end
			end
			if not icon and type(C_Spell) == "table" and type(C_Spell.GetSpellTexture) == "function" then
				local okT, tv = pcall(C_Spell.GetSpellTexture, sid)
				if okT then icon = tv end
			end
			local active = false
			if type(IsMounted) == "function" then local okA, av = pcall(IsMounted); active = okA and (av == true or av == 1) end
			return name, sid, icon, active, true, 0, false, false, 0, false, true, mid
		end
	end
	if mjForce or not mj.SummonByID then
		mj.SummonByID = function(mid)
			local e = findMountEntry(mid)
			if not e then return false end
			if e.slot and GetSpellName then
				local okN, curName = pcall(GetSpellName, e.slot, BOOKTYPE_SPELL or "spell")
				if okN and curName == e.name and type(CastSpell) == "function" then
					local okC = pcall(CastSpell, e.slot, BOOKTYPE_SPELL or "spell")
					if okC then return true end
				end
			end
			local nm = e.name
			if not nm and type(C_Spell) == "table" and type(C_Spell.GetSpellName) == "function" then
				local okS, nv = pcall(C_Spell.GetSpellName, e.spellID)
				if okS then nm = nv end
			end
			if nm and type(CastSpellByName) == "function" then
				local okC = pcall(CastSpellByName, nm)
				if okC and type(SpellIsTargeting) == "function" and SpellIsTargeting() and type(SpellCancelTargeting) == "function" then
					pcall(SpellCancelTargeting)
				end
				return okC
			end
			return false
		end
	end
	function _fg_cancelMountBuff()
		if not (UnitBuff and CancelPlayerBuff) then return false end
		buildMounts()
		local i
		for i = 1, 32 do
			local tex = UnitBuff("player", i)
			if not tex then break end
			local ik = iconKey(tex)
			if ik and mntIconSet[ik] then pcall(CancelPlayerBuff, i); return true end
		end
		return false
	end
	if not mj.Dismiss then
		mj.Dismiss = function() _fg_cancelMountBuff() end
	end

	-- C_QuestLog field completion --------------------------------------------------
	if type(C_QuestLog) == "table" then
		local Q = C_QuestLog
		local qForce = Q.__fg_stub == true
		Q.__fg_stub = nil
		local nativeGetInfo = (capi and type(Q.GetInfo) == "function") and Q.GetInfo or nil
		local nativeGetLogIdx = (type(Q.GetLogIndexForQuestID) == "function") and Q.GetLogIndexForQuestID or nil
		local nativeGetQidForLogIdx = (type(Q.GetQuestIDForLogIndex) == "function") and Q.GetQuestIDForLogIndex or nil

		local function rawTitle(idx)
			if not GetQuestLogTitle then return nil end
			return pcall(GetQuestLogTitle, idx)
		end

		local function questIDAt(idx)
			if not idx then return nil end
			if nativeGetQidForLogIdx then
				local ok, qid = pcall(nativeGetQidForLogIdx, idx)
				if ok and type(qid) == "number" and qid > 0 then return qid end
			end
			if nativeGetInfo then
				local ok, inf = pcall(nativeGetInfo, idx)
				if ok and type(inf) == "table" and type(inf.questID) == "number" and inf.questID > 0 then return inf.questID end
			end
			if GetQuestLogTitle then
				local okQ, _, _, _, _, _, _, v7, v8 = pcall(GetQuestLogTitle, idx)
				if okQ then
					if type(v8) == "number" and v8 > 0 then return v8 end
					if type(v7) == "number" and v7 > 0 then return v7 end
				end
			end
			return idx
		end

		local function logIndexOf(qid)
			if not qid then return nil end
			if nativeGetLogIdx then
				local ok, idx = pcall(nativeGetLogIdx, qid)
				if ok and type(idx) == "number" then return idx end
			end
			if GetQuestLogIndexByID then
				local ok, idx = pcall(GetQuestLogIndexByID, qid)
				if ok and type(idx) == "number" and idx > 0 then return idx end
			end
			if GetNumQuestLogEntries then
				local n = GetNumQuestLogEntries() or 0
				local i
				for i = 1, n do
					if questIDAt(i) == qid then return i end
				end
			end
			return nil
		end

		if qForce or not Q.GetInfo then
			Q.GetInfo = function(idx)
				if not GetQuestLogTitle or type(idx) ~= "number" then return nil end
				local title, lvl, _, hdr, col, comp = GetQuestLogTitle(idx)
				if not title then return nil end
				return {
					title = title, questID = questIDAt(idx), questLogIndex = idx, level = lvl or 0,
					isHeader = hdr and true or false, isCollapsed = col and true or false,
					isComplete = (comp == 1 or comp == true) and true or false, isHidden = false,
				}
			end
		end
		if qForce or not Q.GetLogIndexForQuestID then Q.GetLogIndexForQuestID = logIndexOf end
		if qForce or not Q.GetQuestIDForQuestWatchIndex then
			Q.GetQuestIDForQuestWatchIndex = function(w)
				if not GetQuestIndexForWatch then return nil end
				local idx = GetQuestIndexForWatch(w)
				if not idx then return nil end
				return questIDAt(idx)
			end
		end
		if qForce or not Q.GetNumQuestWatches then
			Q.GetNumQuestWatches = function()
				if not GetNumQuestWatches then return 0 end
				local n = GetNumQuestWatches()
				return n or 0
			end
		end
		if qForce or not Q.AddQuestWatch then
			Q.AddQuestWatch = function(qid)
				local idx = logIndexOf(qid)
				if idx and type(AddQuestWatch) == "function" then return pcall(AddQuestWatch, idx) end
			end
		end
		if qForce or not Q.RemoveQuestWatch then
			Q.RemoveQuestWatch = function(qid)
				local idx = logIndexOf(qid)
				if idx and type(RemoveQuestWatch) == "function" then return pcall(RemoveQuestWatch, idx) end
			end
		end
		if qForce or not Q.GetQuestWatchType then
			Q.GetQuestWatchType = function(qid)
				local idx = logIndexOf(qid)
				if idx and type(IsQuestWatched) == "function" then
					local ok, w = pcall(IsQuestWatched, idx)
					if ok and w and w ~= 0 then return 1 end
				end
				return nil
			end
		end
		if qForce or not Q.GetQuestObjectives then
			Q.GetQuestObjectives = function(qid)
				local out, idx = {}, logIndexOf(qid)
				local getN = GetNumQuestLeaderBoards or GetNumQuestLeaderboards
				local getO = GetQuestLogLeaderboard or GetQuestLogLeaderBoard
				if idx and getN and getO then
					local n = getN(idx) or 0
					local i
					for i = 1, n do
						local text, _, done = getO(i, idx)
						if text and text ~= "" then
							out[table.getn(out) + 1] = { text = text, finished = (done == true or done == 1), numFulfilled = 0, numRequired = 0 }
						end
					end
				end
				return out
			end
		end
		if qForce or not Q.IsComplete then
			Q.IsComplete = function(qid)
				local idx = logIndexOf(qid)
				if not idx or not GetQuestLogTitle then return false end
				local _, _, _, _, _, comp = GetQuestLogTitle(idx)
				return comp == 1 or comp == true
			end
		end
		if qForce or not Q.GetNumQuestLogEntries then
			Q.GetNumQuestLogEntries = function()
				if not GetNumQuestLogEntries then return 0, 0 end
				local n = GetNumQuestLogEntries()
				return n or 0, 0
			end
		end
		if qForce or not Q.GetTitleForQuestID then
			Q.GetTitleForQuestID = function(qid)
				local idx = logIndexOf(qid)
				if idx and GetQuestLogTitle then local t = GetQuestLogTitle(idx); return t end
				return nil
			end
		end
		if qForce or not Q.IsOnQuest then
			Q.IsOnQuest = function(qid) return logIndexOf(qid) ~= nil end
		end
		Q.SetSelectedQuest = Q.SetSelectedQuest or function(qid)
			local idx = logIndexOf(qid)
			if idx and SelectQuestLogEntry then pcall(SelectQuestLogEntry, idx) end
		end
		Q.GetSelectedQuest = Q.GetSelectedQuest or function() return 0 end

		-- Global special quest item lookup (ClassicAPI C_Container gives exact questID per bag item).
		if type(GetQuestLogSpecialItemInfo) ~= "function" then
			function GetQuestLogSpecialItemInfo(idx)
				if not idx then return nil end
				local qid = questIDAt(idx)
				if not qid or type(C_Container) ~= "table" then return nil end
				local qiFn = C_Container.GetContainerItemQuestInfo or C_Container.GetContainerItemQuestInfo
				if type(qiFn) ~= "function" then return nil end
				local hasQid = false
				local okQi, probe = pcall(qiFn, 0, 1)
				if okQi and type(probe) == "table" and probe.questID ~= nil then hasQid = true end
				if not hasQid then
					-- Probe a non-empty bag slot instead of (0,1) which may be empty.
					if GetContainerItemLink then
						local b
						for b = 0, 4 do
							local okL, ln = pcall(GetContainerItemLink, b, 1)
							if okL and ln then
								local okP, pr = pcall(qiFn, b, 1)
								if okP and type(pr) == "table" and pr.questID ~= nil then hasQid = true end
								break
							end
						end
					end
				end
				if not hasQid then return nil end
				local bag
				for bag = 0, 4 do
					local n = (GetContainerNumSlots and GetContainerNumSlots(bag)) or 0
					local s
					for s = 1, n do
						local okP, pr = pcall(qiFn, bag, s)
						if okP and type(pr) == "table" and pr.questID == qid then
							local link = GetContainerItemLink and GetContainerItemLink(bag, s)
							local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, s)
							local tex = info and info.iconFileID or nil
							return link, tex, (info and info.stackCount) or 1, true
						end
					end
				end
				return nil
			end
		end
	end

	-- SuperTrack fallback: back it with 1.12 quest watching so track-quest cycles and works.
	if type(C_SuperTrack) ~= "table" then C_SuperTrack = {} end
	do
		local trackedID = nil
		local function nativeSuper()
			return type(_G.GetSuperTrackedQuestID) == "function" and type(_G.SetSuperTrackedQuestID) == "function"
		end
		C_SuperTrack.GetSuperTrackedQuestID = function()
			if nativeSuper() then local ok, v = pcall(_G.GetSuperTrackedQuestID); if ok then return v end end
			if trackedID then return trackedID end
			if C_QuestLog and C_QuestLog.GetQuestIDForQuestWatchIndex then
				return C_QuestLog.GetQuestIDForQuestWatchIndex(1)
			end
			return nil
		end
		C_SuperTrack.SetSuperTrackedQuestID = function(id)
			if nativeSuper() then pcall(_G.SetSuperTrackedQuestID, id); return end
			trackedID = id
			if id and C_QuestLog then
				if C_QuestLog.AddQuestWatch then pcall(C_QuestLog.AddQuestWatch, id) end
				if C_QuestLog.SetSelectedQuest then pcall(C_QuestLog.SetSelectedQuest, id) end
			end
		end
	end

	-- Distance fallback in log order so TrackNearest button has entries to cycle when distance API is absent.
	if type(C_QuestLog) == "table" and C_QuestLog.GetDistanceSqToQuest == nil then
		C_QuestLog.GetDistanceSqToQuest = function(qid)
			if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
				local idx = C_QuestLog.GetLogIndexForQuestID(qid)
				if idx then return idx end
			end
			return math.huge
		end
	end

	-- Enum additions (missing tables/keys only).
	if type(Enum) ~= "table" then Enum = {} end
	Enum.ItemClass = Enum.ItemClass or {}
	local IC = Enum.ItemClass
	if IC.Consumable == nil then IC.Consumable = 0 end
	if IC.Container == nil then IC.Container = 1 end
	if IC.Weapon == nil then IC.Weapon = 2 end
	if IC.Armor == nil then IC.Armor = 4 end
	if IC.Tradegoods == nil then IC.Tradegoods = 7 end
	if IC.Recipe == nil then IC.Recipe = 9 end
	if IC.Questitem == nil then IC.Questitem = 12 end
	if IC.Miscellaneous == nil then IC.Miscellaneous = 15 end
	Enum.ItemConsumableSubclass = Enum.ItemConsumableSubclass or {}
	local SUB = Enum.ItemConsumableSubclass
	if SUB.None == nil then SUB.None = 0 end
	if SUB.Potion == nil then SUB.Potion = 1 end
	if SUB.Elixir == nil then SUB.Elixir = 2 end
	if SUB.Flask == nil then SUB.Flask = 3 end
	if SUB.Scroll == nil then SUB.Scroll = 4 end
	if SUB.Fooddrink == nil then SUB.Fooddrink = 5 end
	if SUB.Bandage == nil then SUB.Bandage = 7 end
	if SUB.Generic == nil then SUB.Generic = 0 end
	if SUB.Device == nil then SUB.Device = 14 end
	Enum.SpellBookSpellBank = Enum.SpellBookSpellBank or { Player = 0, Pet = 1 }
	Enum.SpellBookItemType = Enum.SpellBookItemType or { None = 0, Spell = 1, PetAction = 3 }

	-- Minimap zoom button field aliases used by GoActions' click-type buttons.
	if type(Minimap) == "table" then
		if Minimap.ZoomIn == nil and _G.MinimapZoomIn then pcall(function() Minimap.ZoomIn = _G.MinimapZoomIn end) end
		if Minimap.ZoomOut == nil and _G.MinimapZoomOut then pcall(function() Minimap.ZoomOut = _G.MinimapZoomOut end) end
	end
end


-- Track auto-attack state on WoW 1.12.1 so /startattack and /stopattack don't accidentally toggle off/on.
_fg_auto_attacking = false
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

local function _fg_isAutoAttacking()
	if type(IsCurrentAction) == "function" and type(_fg_attackSlot) == "function" then
		local sl = _fg_attackSlot()
		if sl then
			local ok, cur = pcall(IsCurrentAction, sl)
			if ok and type(cur) == "boolean" then _fg_auto_attacking = cur; return cur end
		end
	end
	return _fg_auto_attacking and true or false
end

-- Cast exact spellbook slot on 1.12 (exact rank, native rank handling), resolving cursor targeting cleanly.
local function _fg_castSlot(idx, unit)
	if type(CastSpell) ~= "function" or not idx then return false end
	local ok = pcall(CastSpell, idx, BOOKTYPE_SPELL or "spell")
	if not ok then return false end
	if type(SpellIsTargeting) == "function" and SpellIsTargeting() then
		local tu = unit or "target"
		if tu == "self" then tu = "player" end
		if UnitExists and UnitExists(tu) and type(SpellTargetUnit) == "function" then pcall(SpellTargetUnit, tu) end
		if SpellIsTargeting() and type(SpellCancelTargeting) == "function" then pcall(SpellCancelTargeting) end
	end
	return true
end

local function _fg_castAttack(unit)
	if type(AttackTarget) ~= "function" then return end
	if not (UnitExists and UnitExists("target")) and TargetNearestEnemy then pcall(TargetNearestEnemy) end
	if _fg_isAutoAttacking() then return end
	pcall(AttackTarget)
	_fg_auto_attacking = true
end

-- Resolve macro options like "[@target,harm] Fireball; [help] Lesser Heal; Fireball" on Lua 5.0.
-- Returns action string, unit override (from last @unit token, nil if none).
local function _fg_resolveMacroOpt(text)
	text = string.gsub(tostring(text or ""), "^%s*(.-)%s*$", "%1")
	if string.sub(text, 1, 1) ~= "[" then return text, nil end
	local clause
	for clause in string.gfind(text, "[^;]+") do
		local rest = clause
		local ok, unit = true, nil
		while true do
			local s, e = string.find(rest, "^%s*%[([^%]]*)%]")
			if not s then break end
			local group = string.sub(rest, s, e)
			group = string.gsub(group, "^%s*%[", "")
			group = string.gsub(group, "%]%s*$", "")
			if type(_fg_evalCondGroup) == "function" then
				local pass, u = _fg_evalCondGroup(group, "target")
				if u and string.sub(group, 1, 1) == "@" then unit = u end
				-- Simpler: scan group for last @token ourselves (fgCondGroup defaults unit to target).
				local tok
				for tok in string.gfind(group, "[^,]+") do
					tok = string.gsub(tok, "^%s*(.-)%s*$", "%1")
					if string.sub(tok, 1, 1) == "@" then unit = _fg_normCondUnit and _fg_normCondUnit(string.sub(tok, 2)) or string.sub(tok, 2) end
				end
				if not pass then ok = false end
			end
			rest = string.sub(rest, e + 1)
		end
		if ok then
			local val = string.gsub(rest, "^%s*(.-)%s*$", "%1")
			if val ~= "" then return val, unit end
		end
	end
	return nil, nil
end

local function _fg_callSecure(label, fn, a1, a2)
	if not fn then return end
	local ok, err
	if a2 ~= nil then
		ok, err = pcall(fn, a1, a2)
	elseif a1 ~= nil then
		ok, err = pcall(fn, a1)
	else
		ok, err = pcall(fn)
	end
	if not ok and DEFAULT_CHAT_FRAME then
		DEFAULT_CHAT_FRAME:AddMessage("|cffff4040FG Action (" .. label .. "):|r " .. tostring(err))
	end
end

-- Cast a spell by name on 1.12.1, applying an explicit target unit when the spell starts cursor targeting (so touch casts
-- never leave the player stuck in a targeting reticle), and keeping a specific rank in "Name(Rank)" form.
local function _fg_spellCastLabel(sp)
	if type(sp) == "string" and not string.find(sp, "^%d+$") then return sp end
	local n = type(sp) == "string" and tonumber(sp) or sp
	local c = n and _fg_spellLookup(n) or nil
	if not c then return _fg_spellName(sp) end
	if c.index and c.rank and c.rank ~= "" and not string.find(c.rank, "^0") then
		return c.name .. "(" .. c.rank .. ")"
	end
	return c.name
end

local function _fg_castByName(name, unit)
	if not name or name == "" or not CastSpellByName then return end
	name = string.gsub(name, "^!", "")
	if unit == "player" or unit == "self" then
		_fg_callSecure("/cast", CastSpellByName, name, true)
		return
	end
	_fg_callSecure("/cast", CastSpellByName, name)
	if type(SpellIsTargeting) == "function" and SpellIsTargeting() and type(SpellTargetUnit) == "function" then
		local tu = unit or "target"
		if not (UnitExists and UnitExists(tu)) then
			if type(SpellCancelTargeting) == "function" then pcall(SpellCancelTargeting) end
			return
		end
		pcall(SpellTargetUnit, tu)
		if SpellIsTargeting() and type(SpellCancelTargeting) == "function" then pcall(SpellCancelTargeting) end
	end
end

local function _fg_useItemValue(it)
	if it == nil or it == "" then return end
	local s = tostring(it)
	local _, _, bag, slot = string.find(s, "^(%d+)%s+(%d+)$")
	if bag and slot then
		if UseContainerItem then UseContainerItem(tonumber(bag), tonumber(slot)) end
		return
	end
	-- Bare numeric string ("13" from a worn/inventory slot entry): inventory slot 1..19 directly.
	if type(it) == "string" and string.find(s, "^%d+$") and not string.find(s, "item:", 1, true) then
		local n = tonumber(s)
		if n and n >= 1 and n <= 19 and UseInventoryItem then UseInventoryItem(n) end
		return
	end
	-- Explicit item:ID or numeric item ID or item name: use from bags first.
	local b, sl = _fg_itemInBags(it)
	if b and sl and UseContainerItem then
		UseContainerItem(b, sl)
		return
	end
	if UseInventoryItem then
		-- Item ID not in bags: check equipped inventory slots (trinket / ring / weapon on-use).
		local id = _fg_itemID(it)
		if id and GetInventoryItemLink then
			for i = 1, 19 do
				local link = GetInventoryItemLink("player", i)
				local lid
				if link then local _, _, m = string.find(link, "item:(%d+)"); lid = m end
				if lid and tonumber(lid) == id then UseInventoryItem(i); return end
			end
		end
	end
end

local function _fg_run_macro_lines(txt)
	local line
	for line in string.gfind(tostring(txt or ""), "[^\r\n]+") do
		line = string.gsub(line, "^%s*(.-)%s*$", "%1")
		-- Leading macro conditionals on the command itself ([combat] /cast ...) are rare; handle command args.
		if line == "" or string.sub(line, 1, 1) == "#" then
			-- skip blank / #showtooltip lines
		elseif string.find(line, "^/click%s+") or string.find(line, "^/点击%s+") then
			local rest = string.gsub(line, "^/[^%s]+%s+", "", 1)
			local _, _, fname, btn = string.find(rest, "^([^%s:]+):?([^%s]*)")
			local f = fname and getglobal(fname)
			if f then
				if f.Click then pcall(f.Click, f, btn ~= "" and btn or "LeftButton")
				elseif f.__fg_scripts and f.__fg_scripts["OnClick"] then pcall(f.__fg_scripts["OnClick"], f, btn ~= "" and btn or "LeftButton") end
			end
		elseif string.find(line, "^/cast%s+") or string.find(line, "^/施放%s+") then
			local rest = string.gsub(line, "^%S+%s+", "")
			local sp, unit = _fg_resolveMacroOpt(rest)
			if sp and sp ~= "" then
				_fg_castByName(sp, unit)
			end
		elseif string.find(line, "^/use%s+") or string.find(line, "^/使用%s+") then
			local rest = string.gsub(line, "^%S+%s+", "")
			local opt = _fg_resolveMacroOpt(rest)
			if opt then _fg_useItemValue(opt) end
		elseif string.find(line, "^/equip%s+") or string.find(line, "^/装备%s+") then
			local rest = string.gsub(line, "^%S+%s+", "")
			local opt = _fg_resolveMacroOpt(rest)
			if opt then
				if type(EquipItemByName) == "function" then pcall(EquipItemByName, opt)
				else _fg_useItemValue(opt) end
			end
		elseif string.find(line, "^/run%s+") or string.find(line, "^/script%s+") then
			if type(RunScript) == "function" then pcall(RunScript, string.gsub(line, "^%S+%s+", "")) end
		elseif string.find(line, "^/targetenemy") and TargetNearestEnemy then
			local pass = true
			local cond = string.gsub(line, "^/targetenemy", "")
			local grp
			for grp in string.gfind(cond, "%[([^%]]*)%]") do
				if _fg_evalCondGroup and not _fg_evalCondGroup(grp, "target") then pass = false end
			end
			if pass then
				local hadTarget = UnitExists and UnitExists("target")
				pcall(TargetNearestEnemy)
				if (not hadTarget or string.find(cond, "noexists", 1, true)) and UnitExists and not UnitExists("target") then pcall(TargetNearestEnemy, 1) end
			end
		elseif string.find(line, "^/targetfriend") and TargetNearestFriend then
			pcall(TargetNearestFriend)
		elseif string.find(line, "^/cleartarget") and ClearTarget then
			pcall(ClearTarget)
		elseif string.find(line, "^/target%s+") and (TargetByName or TargetUnit) then
			local opt = _fg_resolveMacroOpt(string.gsub(line, "^%S+%s+", ""))
			if opt then
				-- Unit tokens (party1..4 / player / self / pet / focus / targettarget): 1.12 TargetByName only accepts literal names.
				local isUnitToken = (opt == "player" or opt == "self" or opt == "pet" or opt == "focus" or opt == "targettarget"
					or string.find(opt, "^party[1-4]$") ~= nil or string.find(opt, "^raid[1-9]%d?$") ~= nil or string.find(opt, "^partypet[1-4]$") ~= nil)
				if isUnitToken and TargetUnit then
					if opt == "focus" and type(FocusUnit) ~= "function" and type(UnitExists) == "function" and not UnitExists("focus") then
						-- Pure 1.12 has no focus unit token; do not target a player literally named "focus".
					elseif UnitExists and UnitExists(opt) then
						pcall(TargetUnit, opt)
					end
				elseif TargetByName then
					_fg_callSecure("/target", TargetByName, opt)
				end
			end
		elseif string.find(line, "^/focus") then
			if type(FocusUnit) == "function" then
				if string.sub(line, 7, 12) == "clear" then pcall(FocusUnit, "none") else pcall(FocusUnit) end
			end
		elseif string.find(line, "^/tm%s+") or line == "/tm" then
			local n = tonumber((string.gsub(line, "^/tm%s*", ""))) or 0
			if n >= 0 and n <= 8 and type(SetRaidTarget) == "function" then pcall(SetRaidTarget, "target", n) end
		elseif string.find(line, "^/readycheck") and type(DoReadyCheck) == "function" then
			pcall(DoReadyCheck)
		elseif string.find(line, "^/assist") and AssistUnit then
			pcall(AssistUnit, "target")
		elseif string.find(line, "^/startattack") and AttackTarget then
			local pass = true
			local cond = string.gsub(line, "^/startattack", "")
			local grp
			for grp in string.gfind(cond, "%[([^%]]*)%]") do
				if _fg_evalCondGroup and not _fg_evalCondGroup(grp, "target") then pass = false end
			end
			if pass and not _fg_isAutoAttacking() then
				if UnitExists and UnitExists("target") and UnitCanAttack and UnitCanAttack("player", "target") and not (UnitIsDead and UnitIsDead("target")) then
					pcall(AttackTarget)
					_fg_auto_attacking = true
				end
			end
		elseif string.find(line, "^/stopattack") then
			if _fg_isAutoAttacking() and AttackTarget then pcall(AttackTarget); _fg_auto_attacking = false end
		elseif string.find(line, "^/stopcasting") and SpellStopCasting then
			pcall(SpellStopCasting)
		elseif string.find(line, "^/stopspelltarget") and SpellStopTargeting then
			pcall(SpellStopTargeting)
		elseif string.find(line, "^/petattack") and PetAttack then
			pcall(PetAttack)
		elseif string.find(line, "^/petfollow") and PetFollow then
			pcall(PetFollow)
		elseif string.find(line, "^/petstay") and PetWait then
			pcall(PetWait)
		elseif string.find(line, "^/petpassive") and PetPassiveMode then
			pcall(PetPassiveMode)
		elseif string.find(line, "^/petdefensive") and PetDefensiveMode then
			pcall(PetDefensiveMode)
		elseif string.find(line, "^/petaggressive") and PetAggressiveMode then
			pcall(PetAggressiveMode)
		elseif string.find(line, "^/sit") and SitOrStand then
			pcall(SitOrStand)
		elseif string.find(line, "^/stand") and SitOrStand then
			pcall(SitOrStand)
		elseif string.find(line, "^/dismount") then
			if not (_fg_cancelMountBuff and _fg_cancelMountBuff()) and CancelPlayerBuff then
				pcall(CancelPlayerBuff, 0)
			end
		elseif type(RunMacroText) == "function" then
			pcall(RunMacroText, line)
		end
	end
end

-- Helper to run a "secure" action attribute directly on WoW 1.12.1 (no combat lockdown!).
local function _fg_exec_secure(btn, mouse)
	local attrs = btn.__fg_attrs
	local function attr(k)
		if attrs and attrs[k] ~= nil then return attrs[k] end
		if btn.GetAttribute then local ok, v = pcall(btn.GetAttribute, btn, k); if ok then return v end end
		return nil
	end
	local t = attr("type") or attr("type1")
	if t == "spell" or t == "multispell" then
		local sp = attr("spell") or attr("spell1")
		local u = attr("unit") or attr("unit1")
		if sp == 0 then return end
		if sp == 6603 or sp == "6603" or sp == "Attack" or sp == "攻击" then
			_fg_castAttack(u)
		else
			local numSp = nil
			if type(sp) == "number" then numSp = sp
			elseif type(sp) == "string" and string.find(sp, "^%d+$") then numSp = tonumber(sp) end
			local done = false
			if numSp and _fg_isClassicAPI() then
				-- Under ClassicAPI spell attributes hold real spell IDs; resolve exact slot for exact rank casting.
				local slot = nil
				if type(FindSpellBookSlotByID) == "function" then
					local okF, s1 = pcall(FindSpellBookSlotByID, numSp)
					if okF and type(s1) == "number" then slot = s1 end
				end
				if not slot then
					local idx = _fg_spellbookIndex(numSp)
					if idx and (not GetSpellName or pcall(GetSpellName, idx, BOOKTYPE_SPELL or "spell")) then slot = idx end
				end
				if slot then done = _fg_castSlot(slot, u) end
				if not done then
					local nm = nil
					if type(C_Spell) == "table" and type(C_Spell.GetSpellName) == "function" then
						local okN, v = pcall(C_Spell.GetSpellName, numSp)
						if okN and type(v) == "string" and v ~= "" then nm = v end
					end
					if not nm and type(GetSpellInfo) == "function" then
						local okG, v = pcall(GetSpellInfo, numSp)
						if okG and type(v) == "string" then nm = v end
					end
					if not nm then nm = _fg_spellCastLabel(numSp) end
					if nm and nm ~= "" and nm ~= tostring(numSp) then _fg_castByName(nm, u); done = true end
					if not done and type(CastSpellByID) == "function" then
						if u then pcall(CastSpellByID, numSp, u) else pcall(CastSpellByID, numSp) end
					end
				end
			end
			if not done then
				local idx = _fg_spellbookIndex(sp)
				if idx then done = _fg_castSlot(idx, u) end
				if not done then
					local name = _fg_spellCastLabel(sp)
					if name and name ~= "" then _fg_castByName(name, u) end
				end
			end
		end
	elseif t == "item" then
		_fg_useItemValue(attr("item") or attr("item1"))
	elseif t == "raidtarget" then
		local marker = tonumber(attr("marker"))
		local bname = btn.GetName and btn:GetName()
		if attr("fg-next") ~= nil or bname == "ForeverGoMarkNext" then
			local i = tonumber(attr("fg-next")) or 1
			marker = math.mod(9 - i, 9)
			if btn.SetAttribute then
				btn:SetAttribute("marker", marker)
				btn:SetAttribute("fg-next", math.mod(i, 9) + 1)
			end
		end
		local u = tostring(attr("unit") or "target")
		if SetRaidTarget then pcall(SetRaidTarget, u, marker or 0) end
	elseif t == "click" then
		local target = attr("clickbutton") or attr("clickbutton1")
		if type(target) == "string" then target = getglobal(target) end
		if target then
			if target.Click then
				pcall(target.Click, target)
			elseif target.__fg_scripts and target.__fg_scripts["OnClick"] then
				pcall(target.__fg_scripts["OnClick"], target, "LeftButton")
			end
		end
	elseif t == "macro" then
		local txt = attr("macrotext") or attr("macrotext1")
		if not txt or txt == "" then
			local mref = attr("macro") or attr("macro1")
			if mref and GetMacroInfo then
				-- GetMacroInfo returns (name, texture, body): with pcall prepended, body is the 4th result.
				local ok, _, _, body = pcall(GetMacroInfo, mref)
				if not ok or not body then
					local mid = tonumber(mref)
					if mid then local ok2, _, _, b2 = pcall(GetMacroInfo, mid); if ok2 then body = b2 end end
				end
				txt = body
			end
		end
		if txt then _fg_run_macro_lines(txt) end
	elseif t == "action" then
		local slot = tonumber(attr("action") or attr("action1"))
		if slot and UseAction then UseAction(slot) end
	elseif t == "pet" then
		local slot = tonumber(attr("action") or attr("action1") or attr("pet"))
		if slot then
			if mouse == "RightButton" then
				local fn = TogglePetAutocast or TogglePetAutoCast
				if type(fn) == "function" then pcall(fn, slot) end
			elseif type(CastPetAction) == "function" then
				pcall(CastPetAction, slot)
			end
		end
	elseif t == "target" then
		local unit = attr("unit") or nil
		unit = unit or attr("unit1")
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
	-- 1.12's SetPortraitToTexture runs the path through the 3D portrait renderer: spell icons come back shaded dark
	-- grey (the "all skills grey" report) with black square corners. Draw the flat 2-D icon instead; the slot's own
	-- ring and disc supply the round look. AddMaskTexture is a no-op on this client, so no hardware mask is involved.
	if tex.SetTexture then
		tex:SetTexture(path)
		if tex.SetTexCoord then
			local low = type(path) == "string" and string.lower(path) or ""
			local full = string.find(low, "addons\\forevergo\\art\\", 1, true) or string.find(low, "\\cursor\\", 1, true)
			if full then
				tex:SetTexCoord(0, 1, 0, 1)
			else
				tex:SetTexCoord(0.04, 0.96, 0.04, 0.96)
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
	if not frame.SetSpellByID then
		frame.SetSpellByID = function(self, spellID)
			local idx = _fg_spellbookIndex(spellID)
			if idx and self.SetSpell then
				if self.ClearLines then pcall(self.ClearLines, self) end
				local ok = pcall(self.SetSpell, self, idx, BOOKTYPE_SPELL or "spell")
				local okn, nlines = true, 1
				if self.NumLines then okn, nlines = pcall(self.NumLines, self) end
				if ok and ((not okn) or (nlines and nlines > 0)) then return true end
			end
			local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
			local sub = C_Spell and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(spellID)
			if name and self.SetText then
				if self.ClearLines then pcall(self.ClearLines, self) end
				self:SetText(name)
				if sub and sub ~= "" and self.AddLine then pcall(self.AddLine, self, sub, 1, 0.82, 0) end
				return true
			end
			error("SetSpellByID unsupported")
		end
	end
	if not frame.SetItemByID then
		frame.SetItemByID = function(self, id)
			local name, link
			if GetItemInfo then name, link = GetItemInfo(id) end
			if link and self.SetHyperlink then
				if self.ClearLines then pcall(self.ClearLines, self) end
				local ok = pcall(self.SetHyperlink, self, link)
				if ok then return true end
			end
			if self.SetText then
				if self.ClearLines then pcall(self.ClearLines, self) end
				self:SetText(name or tostring(id or ""))
				return true
			end
			error("SetItemByID unsupported")
		end
	end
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
	-- Always mirror SetAttribute into __fg_attrs even when WoW 1.12 provides a native C SetAttribute/GetAttribute: without
	-- the mirror __fg_attrs stays empty and _fg_exec_secure silently runs nothing on every secure button tap.
	local origSetAttr = frame.SetAttribute
	if not frame.__fg_sa_wrapped then
		frame.__fg_sa_wrapped = 1
		frame.SetAttribute = function(self, k, v)
			if not self.__fg_attrs then self.__fg_attrs = {} end
			self.__fg_attrs[k] = v
			if type(origSetAttr) == "function" then pcall(origSetAttr, self, k, v) end
		end
	end
	local origGetAttr = frame.GetAttribute
	if not frame.__fg_ga_wrapped then
		frame.__fg_ga_wrapped = 1
		frame.GetAttribute = function(self, k)
			if self.__fg_attrs and self.__fg_attrs[k] ~= nil then return self.__fg_attrs[k] end
			if type(origGetAttr) == "function" then
				local ok, v = pcall(origGetAttr, self, k)
				if ok then return v end
			end
			return nil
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
		local function _fg_install_mouse(self, kind)
			local isDownKind = (kind == "OnMouseDown")
			return pcall(origSetScript, self, kind, function()
				_fg_noteMouseButton(arg1, isDownKind)
				local userFn = self.__fg_scripts and self.__fg_scripts[kind]
				if userFn then userFn(this, arg1, arg2) end
			end)
		end
		local function _fg_install_click(self)
			local s = self.__fg_scripts
			local pre, userFn, post = s["PreClick"], s["OnClick"], s["PostClick"]
			return pcall(origSetScript, self, "OnClick", function()
				_fg_noteMouseButton(arg1, false)
				if pre then
					local ok, err = pcall(pre, this, arg1, arg2)
					if not ok and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffff4040FG PreClick:|r " .. tostring(err)) end
				end
				if isSecureBtn then _fg_exec_secure(this, arg1) end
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
			if kind == "OnMouseDown" or kind == "OnMouseUp" then
				return _fg_install_mouse(self, kind)
			end
			if fn == nil then return pcall(origSetScript, self, kind, nil) end
			return pcall(origSetScript, self, kind, _fg_wrap_script(kind, fn))
		end
		_fg_install_mouse(frame, "OnMouseDown")
		_fg_install_mouse(frame, "OnMouseUp")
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
			if not prev and kind ~= "PreClick" and kind ~= "PostClick" and kind ~= "OnClick" and kind ~= "OnMouseDown" and kind ~= "OnMouseUp" and origGetScript then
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
	for gi = 1, table.getn(tgetters) do local gi = gi;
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


-- _fg_nineslice_safe_v28: ClassicAPI bundles a modern FrameXML NineSlice.lua whose layout code throws
-- "NineSlice.lua:41: attempt to index local 'container' (a nil value)" on 1.12 frames/templates.
-- Wrap NineSlice* globals' functions with pcall guards so a bad modern layout never aborts window building
-- (which previously left Hub half-built -> black box + Hub.lua:497 nil column) or spams red errors.
do
	local function _fg_wrapNine(fn)
		return function(...)
			local r = { pcall(fn, unpack(arg or {})) }
			if not r[1] then return nil end
			return unpack(r, 2)
		end
	end
	local wrapped = {}
	local function _fg_protectNineTable(t, depth)
		if type(t) ~= "table" or depth > 2 or wrapped[t] then return end
		wrapped[t] = true
		for k, v in pairs(t) do
			if type(v) == "function" then
				t[k] = _fg_wrapNine(v)
			elseif type(v) == "table" and (type(k) == "string" and (string.find(k, "NineSlice", 1, true) or string.find(k, "Layout", 1, true))) then
				_fg_protectNineTable(v, depth + 1)
			end
		end
	end
	_G._fg_protectNineSlice = function()
		for k, v in pairs(_G) do
			if type(k) == "string" and string.find(k, "NineSlice", 1, true) then
				if type(v) == "function" and not wrapped[v] then
					local wf = _fg_wrapNine(v)
					wrapped[v] = true
					wrapped[wf] = true
					_G[k] = wf
				elseif type(v) == "table" then
					_fg_protectNineTable(v, 1)
				end
			end
		end
	end
	pcall(_G._fg_protectNineSlice)
	local nf = CreateFrame("Frame")
	nf:RegisterEvent("PLAYER_LOGIN")
	nf:RegisterEvent("ADDON_LOADED")
	nf:SetScript("OnEvent", function() pcall(_G._fg_protectNineSlice) end)
end

-- Suppress pfQuest's floating quest tracker ("? [lvl] Quest (100%)" / distance line) and bring back the stock QuestWatchFrame.
-- NOTE: WoW 1.12 Frame objects are Lua `userdata`, NOT `table` -- checking `type(t) ~= "table"` previously made this bail out early,
-- so pfQuest's tracker was never actually hidden. Also call native UIParent.Hide / UIParent.Show to bypass Lua method overrides.
do
	local hookedFrames = {}
	local function _fg_isFrame(f)
		if f == nil then return false end
		local ty = type(f)
		if ty ~= "userdata" and ty ~= "table" then return false end
		return type(f.Hide) == "function"
	end
	local function _fg_findPfTrackers()
		local found = {}
		local seen = {}
		local function add(f)
			if _fg_isFrame(f) and not seen[f] then seen[f] = true; found[table.getn(found) + 1] = f end
		end
		-- pfQuest names its tracker frame pfQuestMapTracker; never trust the generic global `tracker` blindly unless its name matches.
		local t = _G.tracker
		if _fg_isFrame(t) and type(t.GetName) == "function" and t:GetName() == "pfQuestMapTracker" then add(t) end
		add(_G.pfQuestMapTracker)
		-- Fallback scan over _G using `next` (Lua 5.0 safe).
		if type(pfQuest) == "table" then add(pfQuest.tracker) end
		local k, v = nil, nil
		local count = 0
		while count < 6000 do
			k, v = next(_G, k)
			if k == nil then break end
			count = count + 1
			if type(k) == "string" and string.find(string.lower(k), "tracker", 1, true) and _fg_isFrame(v) and type(v.GetName) == "function" then
				local okn, nm = pcall(v.GetName, v)
				if okn and type(nm) == "string" and string.sub(nm, 1, 6) == "pfQues" then add(v) end
			end
		end
		return found
	end
	local function _fg_hideOnePfTracker(t)
		if type(_G.pfQuest_config) == "table" then _G.pfQuest_config["showtracker"] = "0" end
		if not hookedFrames[t] and type(t.HookScript) == "function" then
			hookedFrames[t] = true
			pcall(t.HookScript, t, "OnShow", function(self)
				if type(_G.pfQuest_config) == "table" then _G.pfQuest_config["showtracker"] = "0" end
				if UIParent and UIParent.Hide then pcall(UIParent.Hide, self) end
				pcall(self.Hide, self)
			end)
		end
		if UIParent and UIParent.Hide then pcall(UIParent.Hide, t) end
		pcall(t.Hide, t)
	end
	local function _fg_restoreNativeTracker()
		local qf = _G.QuestWatchFrame
		if not qf then return end
		if type(qf.IsShown) == "function" then
			-- Refresh stock tracker entries; QuestWatchFrame_Update populates QuestWatchFrame1..N from watched quests.
			if type(QuestWatchFrame_Update) == "function" then pcall(QuestWatchFrame_Update) end
		end
	end
	local function _fg_tickPfTracker()
		local list = _fg_findPfTrackers()
		for i = 1, table.getn(list) do _fg_hideOnePfTracker(list[i]) end
		_fg_restoreNativeTracker()
	end
	local f = CreateFrame("Frame")
	f:RegisterEvent("ADDON_LOADED")
	f:RegisterEvent("PLAYER_ENTERING_WORLD")
	f:RegisterEvent("PLAYER_LOGIN")
	f:RegisterEvent("QUEST_WATCH_UPDATE")
	f:SetScript("OnEvent", function() _fg_tickPfTracker() end)
	local elapsed, ticks = 0, 0
	f:SetScript("OnUpdate", function()
		if ticks >= 24 then f:SetScript("OnUpdate", nil); return end
		elapsed = elapsed + (arg1 or 0)
		if elapsed < 0.25 then return end
		elapsed = 0
		ticks = ticks + 1
		_fg_tickPfTracker()
	end)
	_fg_tickPfTracker()
end

-- Filter only the known harmless ClassicAPI InputBoxTemplates.lua 'searchIcon' field error so it stops spamming red text.
-- DragonflightUI's error.lua resets seterrorhandler on ADDON_LOADED, so re-assert our wrapper every 2s and chain all other errors.
do
	local lastInner = (type(geterrorhandler) == "function") and geterrorhandler() or nil
	local function _fg_errFilter(msg)
		local s = tostring(msg)
		if string.find(s, "InputBoxTemplates.lua", 1, true) and string.find(s, "searchIcon", 1, true) then
			return
		end
		if lastInner then return lastInner(msg) end
	end
	local ef = CreateFrame("Frame")
	local eElapsed = 2
	ef:SetScript("OnUpdate", function()
		eElapsed = eElapsed + (arg1 or 0)
		if eElapsed < 2 then return end
		eElapsed = 0
		if type(seterrorhandler) ~= "function" or type(geterrorhandler) ~= "function" then return end
		local cur = geterrorhandler()
		if cur ~= _fg_errFilter then
			lastInner = cur
			seterrorhandler(_fg_errFilter)
		end
	end)
end

-- Adapt the bundled Bagnon (1.12.1 combined bags) to ForeverGo's touch docking. Bagnon's own files are never modified:
-- give its frame the IsCombinedBagContainer predicate Bags.lua expects, and re-dock whenever Bagnon repositions or resizes.
do
	local hooked = {}
	local function _fg_adaptBagnon()
		local frame = _G.Bagnon
		if frame == nil then return end
		local fty = type(frame)
		if fty ~= "table" and fty ~= "userdata" then return end
		if type(frame.IsCombinedBagContainer) ~= "function" then
			frame.IsCombinedBagContainer = function() return true end
		end
		for _, name in ipairs({ "BagnonFrame_Reposition", "BagnonFrame_TrimToSize", "BagnonFrame_Generate" }) do
			local fn = _G[name]
			if type(fn) == "function" and not hooked[name] then
				hooked[name] = true
				-- All three Bagnon hooks take a single frame argument (Lua 5.0 compatible: no vararg expression).
				_G[name] = function(frame)
					pcall(fn, frame)
					if type(ForeverGoUI) == "table" and type(ForeverGoUI.LayoutBags) == "function" then
						pcall(ForeverGoUI.LayoutBags)
					end
				end
			end
		end
	end
	local f = CreateFrame("Frame")
	f:RegisterEvent("ADDON_LOADED")
	f:RegisterEvent("PLAYER_LOGIN")
	f:RegisterEvent("PLAYER_ENTERING_WORLD")
	f:SetScript("OnEvent", _fg_adaptBagnon)
	_fg_adaptBagnon()
end
