-- Target quick-action strip for 1.12 touch mode (addon-v29).
-- Tap a player / NPC once with the left finger to target them, then tap the large Chinese
-- buttons under the target portrait: Inspect gear, Invite, Trade, Talk/Loot, or the native menu.
-- Self-contained (no C_Timer, plain Lua 5.0 functions) so it works with and without ClassicAPI.

local WHITE = "Interface\\Buttons\\WHITE8X8"
local enabled = true
local refresh -- forward declaration

local function say(msg)
	if type(_G._fg_print) == "function" then
		pcall(_G._fg_print, msg)
	elseif DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage(msg)
	end
end

local bar = CreateFrame("Frame", "ForeverGoTargetBar", UIParent)
bar:SetFrameStrata("MEDIUM")
bar:SetFrameLevel(30)
bar:SetSize(240, 30)
bar:EnableMouse(false)
bar:Hide()

local bg = bar:CreateTexture(nil, "BACKGROUND")
bg:SetTexture(WHITE)
bg:SetVertexColor(0.05, 0.06, 0.09, 0.86)
bg:SetAllPoints(bar)

local function stretchH(parent, p1, p2, color)
	local t = parent:CreateTexture(nil, "BORDER")
	t:SetTexture(WHITE)
	t:SetVertexColor(unpack(color))
	t:SetPoint("TOPLEFT", parent, p1, 0, 0)
	t:SetPoint("TOPRIGHT", parent, p2, 0, 0)
	t:SetHeight(1)
	return t
end
local function stretchV(parent, p1, p2, color)
	local t = parent:CreateTexture(nil, "BORDER")
	t:SetTexture(WHITE)
	t:SetVertexColor(unpack(color))
	t:SetPoint("TOPLEFT", parent, p1, 0, 0)
	t:SetPoint("BOTTOMLEFT", parent, p2, 0, 0)
	t:SetWidth(1)
	return t
end
local GOLD = { 0.85, 0.65, 0.25, 0.95 }
stretchH(bar, "TOPLEFT", "TOPRIGHT", GOLD)
stretchH(bar, "BOTTOMLEFT", "BOTTOMRIGHT", GOLD)
stretchV(bar, "TOPLEFT", "BOTTOMLEFT", GOLD)
stretchV(bar, "TOPRIGHT", "BOTTOMRIGHT", GOLD)

local function sendSlash(cmd)
	cmd = "/" .. cmd
	if type(RunMacroText) == "function" then
		local ok = pcall(RunMacroText, cmd)
		if ok then return true end
	end
	local eb = (DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox) or _G.ChatFrameEditBox
	if eb and eb.SetText then
		local ok = pcall(function() eb:SetText(cmd) end)
		if ok and type(ChatEdit_SendText) == "function" then
			pcall(ChatEdit_SendText, eb, 1)
			return true
		end
	end
	return false
end

local function doInteract()
	if type(_G._fg_performInteract) == "function" then
		local ok = pcall(_G._fg_performInteract, true)
		if ok then return end
	end
	if type(InteractUnit) == "function" then
		pcall(InteractUnit, "target")
	elseif type(RunMacroText) == "function" then
		pcall(RunMacroText, "/interact")
	end
end

local function doMenu()
	if type(ToggleDropDownMenu) == "function" and _G.TargetFrameDropDown then
		local ok = pcall(ToggleDropDownMenu, 1, nil, _G.TargetFrameDropDown, "TargetFrame", 120, 14)
		if ok then return end
	end
	if not InCombatLockdown() then
		if _G.TargetFrame and _G.TargetFrame.Click then
			local ok = pcall(function() _G.TargetFrame:Click("RightButton") end)
			if ok then return end
		end
		if type(TargetFrame_OnClick) == "function" and _G.TargetFrame then
			local prevThis, prevArg1 = _G.this, _G.arg1
			_G.this, _G.arg1 = _G.TargetFrame, "RightButton"
			local ok = pcall(TargetFrame_OnClick)
			_G.this, _G.arg1 = prevThis, prevArg1
			if ok then return end
		end
	end
	say("|cffffd100目标菜单：|r请长按目标头像或世界里的目标约半秒打开原生菜单。")
end

local function doInspect()
	if not (UnitExists and UnitExists("target")) then return end
	if type(InspectUnit) == "function" then
		local ok = pcall(InspectUnit, "target")
		if ok then
			-- If the inspect window did not open shortly after, tell the player why / offer menu.
			local waiter = CreateFrame("Frame")
			local elapsed = 0
			waiter:SetScript("OnUpdate", function()
				elapsed = elapsed + (arg1 or 0)
				if elapsed < 0.6 then return end
				waiter:SetScript("OnUpdate", nil)
				if UnitExists("target") and UnitIsPlayer("target") then
					local open = _G.InspectFrame and _G.InspectFrame:IsShown()
					if not open then say("|cffffd100观察装备未打开：|r可能是距离太远（约10码内才能观察），可靠近后重试，或点「菜单」里的观察。") end
				end
			end)
			return
		end
	end
	say("|cffffd100当前环境无直接观察接口：|r请用菜单里的「观察」（或长按对方）。")
	doMenu()
end

local function doInvite()
	local name = UnitName and UnitName("target")
	if not name then return end
	if type(InviteUnit) == "function" and pcall(InviteUnit, name) then return end
	if type(InviteToParty) == "function" and pcall(InviteToParty, name) then return end
	if sendSlash("invite " .. name) then return end
	say("|cffffd100组队邀请失败：|r请选中对方后点「菜单」里的邀请。")
end

local function doTrade()
	if type(InitiateTrade) == "function" and pcall(InitiateTrade, "target") then return end
	if sendSlash("trade") then return end
	say("|cffffd100交易请求失败：|r请靠近对方并点「菜单」里的交易。")
end

local ACTIONS = {
	inspect = { label = "观察", w = 52, fn = doInspect, tip = "观察目标玩家的装备（需靠近到约10码内）" },
	invite = { label = "组队", w = 52, fn = doInvite, tip = "邀请该玩家加入队伍" },
	trade = { label = "交易", w = 52, fn = doTrade, tip = "向该玩家发起交易（需靠近）" },
	menu = { label = "菜单", w = 52, fn = doMenu, tip = "弹出原生右键菜单（观察/密语/炉石等）" },
	talk = { label = "对话/拾取", w = 92, fn = doInteract, tip = "与目标 NPC 对话，或拾取目标尸体" },
}

local PLAYER_SET = { "inspect", "invite", "trade", "menu" }
local UNIT_SET = { "talk", "menu" }
local slots = {}
local curSet = nil

local function layoutSlots(keys)
	local total = 8
	for i = 1, 4 do
		local b = slots[i]
		local key = keys and keys[i]
		if key then
			local spec = ACTIONS[key]
			b:Show()
			b:ClearAllPoints()
			b:SetPoint("LEFT", bar, "LEFT", total, 0)
			b:SetWidth(spec.w)
			if b._labelKey ~= key then
				b._labelKey = key
				b._fs:SetText(spec.label)
			end
			total = total + spec.w + 4
		else
			b:Hide()
		end
	end
	total = total - 4
	bar:SetWidth(total)
	curSet = (keys == PLAYER_SET) and "player" or "unit"
end

local function makeSlot(idx)
	local b = CreateFrame("Button", "ForeverGoTargetBarBtn" .. idx, bar)
	b:SetHeight(24)
	b:EnableMouse(true)
	b:RegisterForClicks("LeftButtonUp")
	local t = b:CreateTexture(nil, "BACKGROUND")
	t:SetTexture(WHITE)
	t:SetVertexColor(0.13, 0.15, 0.2, 0.96)
	t:SetAllPoints(b)
	local BGOLD = { 0.85, 0.65, 0.25, 1 }
	stretchH(b, "TOPLEFT", "TOPRIGHT", BGOLD)
	stretchH(b, "BOTTOMLEFT", "BOTTOMRIGHT", BGOLD)
	stretchV(b, "TOPLEFT", "BOTTOMLEFT", BGOLD)
	stretchV(b, "TOPRIGHT", "BOTTOMRIGHT", BGOLD)
	local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	fs:SetPoint("CENTER", b, "CENTER", 0, 0)
	fs:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
	fs:SetTextColor(1, 0.88, 0.55)
	b._fs = fs
	b:SetScript("OnClick", function()
		local k = b._slotKey
		if k and ACTIONS[k] then pcall(ACTIONS[k].fn) end
	end)
	b:SetScript("OnEnter", function()
		local k = b._slotKey
		if k and ACTIONS[k] and GameTooltip then
			GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
			GameTooltip:SetText(ACTIONS[k].tip)
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function()
		if GameTooltip then GameTooltip:Hide() end
	end)
	slots[idx] = b
	return b
end

for i = 1, 4 do makeSlot(i) end

local lastAnchorOk = nil
local function placeBar()
	local tf = _G.TargetFrame
	if tf and tf.IsShown and tf:IsShown() then
		if lastAnchorOk ~= true then
			bar:ClearAllPoints()
			bar:SetPoint("TOP", tf, "BOTTOM", 0, -38)
			lastAnchorOk = true
		end
	else
		if lastAnchorOk ~= false then
			bar:ClearAllPoints()
			bar:SetPoint("TOP", UIParent, "TOP", 0, -150)
			lastAnchorOk = false
		end
	end
end

refresh = function()
	if not enabled then
		if bar:IsShown() then bar:Hide() end
		return
	end
	if not (UnitExists and UnitExists("target")) or (UnitIsUnit and UnitIsUnit("target", "player")) then
		if bar:IsShown() then bar:Hide() end
		return
	end
	placeBar()
	local keys = (UnitIsPlayer and UnitIsPlayer("target")) and PLAYER_SET or UNIT_SET
	local want = (keys == PLAYER_SET) and "player" or "unit"
	if curSet ~= want or not bar:IsShown() then
		for i = 1, 4 do slots[i]._slotKey = keys[i] end
		layoutSlots(keys)
		bar:Show()
	end
end

local ticker = CreateFrame("Frame")
local acc = 0
ticker:SetScript("OnUpdate", function()
	acc = acc + (arg1 or 0.016)
	if acc < 0.25 then return end
	acc = 0
	refresh()
end)

ticker:RegisterEvent("PLAYER_TARGET_CHANGED")
ticker:RegisterEvent("PLAYER_ENTERING_WORLD")
ticker:SetScript("OnEvent", function() refresh() end)

SlashCmdList = SlashCmdList or {}
SLASH_FGTARGETBAR1 = "/fgbar"
SlashCmdList["FGTARGETBAR"] = function()
	enabled = not enabled
	say(enabled and "|cff40ff40目标快捷操作条已开启：|r点选目标后，目标头像下方会出现「观察 / 组队 / 交易 / 对话」按钮。" or "|cffffd100目标快捷操作条已隐藏|r（再输入 /fgbar 重新打开）")
	refresh()
end

_G._fgTargetBarRefresh = refresh
