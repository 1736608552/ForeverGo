local ns = ForeverGoUI
if not (ns and ns.app and ns.app.fishing) then return end
-- One line over the cast bar: the skill the game reports, and what was caught and got away since the screen was turned. Nothing is saved,
-- nobody is named. Not drawn while the chat covers its place, or beside Schmendrick Fishing Forever, whose own display says the same.
local Row = ns.FishRow
local U = ns.FISHING_DP
local HEIGHT, OVER = 14, 14

local frame = CreateFrame("Frame", "ForeverGoFishingInfo", UIParent)
frame:SetFrameStrata("LOW")
frame:EnableMouse(false)
frame:Hide()
Row.Info = frame
frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
frame.text:SetPoint("CENTER")

local function wanted() return ns.Fishing() and ns.Session() and Row.Spell() and not ns.FishingOther() end
-- dp it takes from what lies over the cast bar (Hud.lua).
function ns.FishingInfoHeight() return wanted() and HEIGHT or 0 end

local caught, away, open = 0, 0, false
local function paint()
	if not frame:IsShown() then return end

	local name, _, rank, most = GetProfessionInfo((select(4, GetProfessions())))
	frame.text:SetText(("%s %d/%d · %s"):format(name, rank, most, Row.T.counts:format(caught, away)))
end

local function sync()
	frame:SetScale(ns.Dp(1))
	frame:SetSize(U.width - 2 * U.side, HEIGHT)
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, U.cast + ns.UprightExtra() + OVER)
	frame:SetShown(wanted() and not ns.ChatOpen())
	paint()
end
for _, event in ipairs({ "FWT_READY", "FWT_SCREEN", "FWT_ENABLED", "FWT_QUICK", "FWT_CHAT", "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED" }) do ns.Listen(event, sync) end
ns.Listen("FWT_TURN", function() caught, away = 0, 0 end)

-- The game may say twice that the same loot is ready.
ns.Listen("LOOT_READY", function()
	if open or not IsFishingLoot() then return end

	open, caught = true, caught + 1
	paint()
end)
ns.Listen("LOOT_CLOSED", function() open = false end)
ns.Listen("UI_ERROR_MESSAGE", function(_, text)
	if text ~= ERR_FISH_ESCAPED then return end

	away = away + 1
	paint()
end)
