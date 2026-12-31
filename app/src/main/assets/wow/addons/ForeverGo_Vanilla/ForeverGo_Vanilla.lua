-- ForeverGo_Vanilla: Lua 5.0 (WoW 1.12.1 / 1.18.1, Interface 11200) touch helper bar.
-- Strictly Lua 5.0 compatible: no `#t`, no `...`, no `select`, no `string.match`, no `C_*` APIs.

ForeverGoVanillaDB = ForeverGoVanillaDB or {}

local DEFAULTS = {
    shown = 1,
    autoLoot = 1,
    sellJunk = 1,
    scale = 1.0,
    point = "BOTTOM",
    relPoint = "BOTTOM",
    x = 0,
    y = 92,
}

local function ApplyDefaults()
    if not ForeverGoVanillaDB then
        ForeverGoVanillaDB = {}
    end
    for k, v in pairs(DEFAULTS) do
        if ForeverGoVanillaDB[k] == nil then
            ForeverGoVanillaDB[k] = v
        end
    end
end

local function Msg(text)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffForeverGo|r: " .. text)
    end
end

local function IsJunkItemLink(link)
    if not link then return nil end
    if string.find(link, "|cff9d9d9d", 1, 1) then
        return 1
    end
    return nil
end

local function DoAutoLoot()
    if ForeverGoVanillaDB.autoLoot ~= 1 then return end
    local num = GetNumLootItems()
    if not num or num <= 0 then return end
    local i
    for i = 1, num do
        LootSlot(i)
    end
end

local function DoSellJunk()
    if ForeverGoVanillaDB.sellJunk ~= 1 then return end
    local bag, slot, slots, link, sold
    sold = 0
    for bag = 0, 4 do
        slots = GetContainerNumSlots(bag)
        if slots and slots > 0 then
            for slot = 1, slots do
                link = GetContainerItemLink(bag, slot)
                if IsJunkItemLink(link) then
                    UseContainerItem(bag, slot)
                    sold = sold + 1
                end
            end
        end
    end
    if sold > 0 then
        Msg("已自动出售 " .. sold .. " 组灰色物品")
    end
end

local bar = CreateFrame("Frame", "ForeverGoVanillaBar", UIParent)
bar:SetWidth(392)
bar:SetHeight(42)
bar:SetMovable(true)
bar:EnableMouse(true)
bar:SetClampedToScreen(true)
bar:RegisterForDrag("LeftButton")
bar:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
bar:SetBackdropColor(0.05, 0.06, 0.09, 0.78)
bar:SetBackdropBorderColor(0.45, 0.65, 0.90, 0.85)

bar:SetScript("OnDragStart", function()
    if IsShiftKeyDown() then
        this:StartMoving()
    end
end)

bar:SetScript("OnDragStop", function()
    this:StopMovingOrSizing()
    local point, _, relPoint, x, y = this:GetPoint(1)
    if point and relPoint then
        ForeverGoVanillaDB.point = point
        ForeverGoVanillaDB.relPoint = relPoint
        ForeverGoVanillaDB.x = x or 0
        ForeverGoVanillaDB.y = y or 0
    end
end)

local BUTTONS = {
    { label = "目标", fn = function() TargetNearestEnemy() end },
    { label = "协助", fn = function() if UnitExists("target") then AssistUnit("target") end end },
    { label = "攻击", fn = function() AttackTarget() end },
    { label = "跟随", fn = function() if UnitExists("target") then FollowUnit("target") end end },
    { label = "坐下", fn = function() SitOrStand() end },
    { label = "背包", fn = function() ToggleBackpack() end },
    { label = "地图", fn = function() ToggleWorldMap() end },
    { label = "角色", fn = function() ToggleCharacter("PaperDollFrame") end },
}

local function BuildButtons()
    local count = table.getn(BUTTONS)
    local btnW = 44
    local gap = 4
    local totalW = count * btnW + (count - 1) * gap + 12
    bar:SetWidth(totalW)

    local i, spec, btn
    for i = 1, count do
        spec = BUTTONS[i]
        btn = CreateFrame("Button", "ForeverGoVanillaBtn" .. i, bar, "UIPanelButtonTemplate")
        btn:SetWidth(btnW)
        btn:SetHeight(28)
        btn:SetPoint("LEFT", bar, "LEFT", 6 + (i - 1) * (btnW + gap), 0)
        btn:SetText(spec.label)
        btn:SetScript("OnClick", spec.fn)
    end
end

local function ApplyLayout()
    bar:ClearAllPoints()
    bar:SetPoint(
        ForeverGoVanillaDB.point or "BOTTOM",
        UIParent,
        ForeverGoVanillaDB.relPoint or "BOTTOM",
        ForeverGoVanillaDB.x or 0,
        ForeverGoVanillaDB.y or 92
    )
    bar:SetScale(ForeverGoVanillaDB.scale or 1.0)
    if ForeverGoVanillaDB.shown == 1 then
        bar:Show()
    else
        bar:Hide()
    end
end

BuildButtons()

local events = CreateFrame("Frame", "ForeverGoVanillaEvents", UIParent)
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("LOOT_OPENED")
events:RegisterEvent("MERCHANT_SHOW")

events:SetScript("OnEvent", function()
    if event == "ADDON_LOADED" and arg1 == "ForeverGo_Vanilla" then
        ApplyDefaults()
        ApplyLayout()
    elseif event == "PLAYER_LOGIN" then
        ApplyDefaults()
        ApplyLayout()
        Msg("1.18.1 触控伴侣已加载（Shift+拖动可移动工具条，输入 /fg 查看命令）")
    elseif event == "LOOT_OPENED" then
        DoAutoLoot()
    elseif event == "MERCHANT_SHOW" then
        DoSellJunk()
    end
end)

SLASH_FOREVERGOVANILLA1 = "/fg"
SlashCmdList["FOREVERGOVANILLA"] = function(raw)
    local cmd = string.lower(raw or "")
    cmd = string.gsub(cmd, "^%s+", "")
    cmd = string.gsub(cmd, "%s+$", "")

    if cmd == "show" then
        ForeverGoVanillaDB.shown = 1
        bar:Show()
        Msg("工具条已显示")
    elseif cmd == "hide" then
        ForeverGoVanillaDB.shown = 0
        bar:Hide()
        Msg("工具条已隐藏")
    elseif cmd == "reset" then
        ForeverGoVanillaDB.point = DEFAULTS.point
        ForeverGoVanillaDB.relPoint = DEFAULTS.relPoint
        ForeverGoVanillaDB.x = DEFAULTS.x
        ForeverGoVanillaDB.y = DEFAULTS.y
        ForeverGoVanillaDB.scale = DEFAULTS.scale
        ForeverGoVanillaDB.shown = 1
        ApplyLayout()
        Msg("工具条位置与缩放已重置")
    elseif cmd == "loot" then
        if ForeverGoVanillaDB.autoLoot == 1 then
            ForeverGoVanillaDB.autoLoot = 0
            Msg("自动拾取：关")
        else
            ForeverGoVanillaDB.autoLoot = 1
            Msg("自动拾取：开")
        end
    elseif cmd == "junk" then
        if ForeverGoVanillaDB.sellJunk == 1 then
            ForeverGoVanillaDB.sellJunk = 0
            Msg("自动卖灰：关")
        else
            ForeverGoVanillaDB.sellJunk = 1
            Msg("自动卖灰：开")
        end
    elseif string.find(cmd, "^scale%s+") then
        local _, _, numStr = string.find(cmd, "^scale%s+([0-9.]+)")
        local n = tonumber(numStr)
        if n and n >= 0.6 and n <= 1.8 then
            ForeverGoVanillaDB.scale = n
            bar:SetScale(n)
            Msg("工具条缩放已设为 " .. n)
        else
            Msg("缩放范围：0.6 ~ 1.8，例如 /fg scale 1.2")
        end
    else
        Msg("命令：/fg show | hide | reset | loot | junk | scale <0.6-1.8>")
    end
end
