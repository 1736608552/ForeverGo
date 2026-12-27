local ns = ForeverGoUI
if not (ns and ns.app and ns.app.fishing) then return end
-- A bite on the player's own line: the app vibrates once, and that is all. Nothing here casts, reels in or presses anything.
-- The bite is noticed from what the game tells addons while the player channels Fishing upright (Button.lua's state "reel"). It leaves the
-- game as one bit of the addon's strip (Beacon.lua), set from the bite until the line is in. With the app's switch off it is never set.
local root = _G.ForeverGoFishing
local out, bitten = false, false

-- Fishing lines are private: only in the saved copy of the log, never in the live strip.
local function log(text) if ns.debugOn then ns.Debug("fishing", text, "I", true) end end

local function bite()
	if not (out and ns.app.fishingBite and ns.Fishing()) or bitten then return end

	bitten = true
	ns.BeaconBite(true)
	log("bite noticed")
end
ns.FishingBite = bite

-- What the game says while a line is out, with the logging on: which of it comes with the splash is read from the saved log.
local EVENTS = {
	"PLAYER_SOFT_INTERACT_CHANGED", "PLAYER_SOFT_TARGET_INTERACTION", "PLAYER_SOFT_ENEMY_CHANGED", "PLAYER_SOFT_FRIEND_CHANGED", "CURSOR_CHANGED",
	"UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "LOOT_READY", "UI_ERROR_MESSAGE",
}
local watcher = CreateFrame("Frame")
watcher:Hide()
local icon = watcher:CreateTexture()
local last, first

local function plain(v) return issecretvalue and issecretvalue(v) and "secret" or tostring(v) end
local function ask(fn, ...)
	if type(fn) ~= "function" then return "-" end
	local ok, v = pcall(fn, ...)
	return ok and plain(v) or "error"
end

-- No GUID and no name: only whether it is still the line's first one.
local function state()
	local guid = ask(UnitGUID, "softinteract")
	if first == nil and guid ~= "nil" then first = guid end
	local drawn = ask(SetUnitCursorTexture, icon, "softinteract", nil, nil, true)
	return ("exists %s any %s same %s object %s icon %s %s %s"):format(ask(UnitExists, "softinteract"), ask(UnitExists, "anyinteract"), guid == "secret" and guid or tostring(guid == first), ask(UnitIsGameObject, "softinteract"), drawn,
		ask(icon.GetAtlas, icon), ask(icon.GetTexture, icon))
end
watcher:SetScript("OnUpdate", function()
	local now = state()
	if now == last then return end

	last = now
	log("state: " .. now)
end)
watcher:SetScript("OnEvent", function(_, event) log("event: " .. event .. ", " .. state()) end)

local function watch(on)
	last, first = nil, nil
	watcher:SetShown(on)
	for _, event in ipairs(EVENTS) do if on then pcall(watcher.RegisterEvent, watcher, event) else pcall(watcher.UnregisterEvent, watcher, event) end end
end

root:HookScript("OnAttributeChanged", function(_, name, line)
	if name ~= "state-line" or (line == "reel") == out then return end

	out = line == "reel"
	if ns.debugOn then
		watch(out)
		log(out and "line out" or ns.app.fishingBite and not bitten and "line in, no bite noticed" or "line in")
	end
	if bitten then ns.BeaconBite(false) end
	bitten = false
end)
