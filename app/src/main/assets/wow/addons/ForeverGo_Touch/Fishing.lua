local ns = ForeverGoUI
if not (ns and ns.app and ns.app.fishing) then return end
-- The fishing mode's one-handed layout, for the game's screen upright (Core ns.Fishing). The app has the switch: it turns the phone and
-- sends FISH_ON or FISH_OFF (Control.lua) once the game's window has its new shape.
-- One big button. The app's Use view lies over it (Beacon.lua) and sends KEY once for each tap. A state driver binds KEY to a cast of
-- Fishing, or, while the player channels, to the game's own Interact with Target. So a tap is one action of the player's, and nothing here
-- casts, reels in, repeats or runs on a timer. Only whether the player channels is known, never the bobber, the splash or a bite.
-- A reel-in the game refuses ("too far") changes nothing: KEY follows the channel, so the next tap reels in again, or casts once it ended.
-- Everything of the wheel and the grid is under ns.Secure, which is hidden meanwhile and never moved: TouchCore, Buttons and GridButtons
-- leave its places alone while ns.Fishing(). Nothing of this is saved.
-- ns.Secure and ours change places in a restricted snippet, so the player gets the wheel back in combat too. The game's own frames
-- (Hud.lua) follow after combat.
local KEY, FISHING = "CTRL-SHIFT-F8", 7620
-- dp of the upright screen, from its bottom edge. The chat's line is under the buttons (Hud.lua).
local L = { fish = 112, small = 44, side = 18, bottom = 68, label = 6 }
L.top = L.bottom + L.fish
ns.FISHING_DP = L

local root = CreateFrame("Frame", "ForeverGoFishing", UIParent, "SecureHandlerStateTemplate")
root:SetAllPoints(UIParent)
root:SetFrameStrata("MEDIUM")
root:Hide()

local Slot = ns.Slot
local fish = CreateFrame("Button", "ForeverGoFishingCast", root, "SecureActionButtonTemplate")
fish.icon = Slot.Skin(fish).icon
fish.icon:SetTexture([[Interface\Icons\Trade_Fishing]])
fish.label = fish:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
ns.Slotless.Release(fish)

-- KEY's cast. On the press only: the release of the tap that reeled in comes when KEY is bound here again, and must not cast.
local cast = CreateFrame("Button", "ForeverGoFishingKey", UIParent, "SecureActionButtonTemplate")
cast:RegisterForClicks("AnyDown")
cast:SetAttribute("useOnKeyDown", true)
cast:SetAttribute("type", "macro")

local leave = CreateFrame("Button", "ForeverGoFishingLeave", root)
leave.icon = Slot.Skin(leave).icon
Slot.Empty(leave, true)
leave.icon:SetTexture([[Interface\Buttons\UI-GroupLoot-Pass-Up]])
leave:RegisterForClicks("LeftButtonUp")
-- The app turns the phone back, as it opens its Quick Menu for the gear's Quick Options.
leave:SetScript("OnClick", ns.BeaconLeave)

local gear = ns.Buttons.Cog("ForeverGoFishingGear", root)

root:SetFrameRef("fish", fish)
root:SetAttribute("key", KEY)
root:SetAttribute("_onstate-line", [[
	local fish = self:GetFrameRef("fish")
	local spell, key = fish:GetAttribute("spell"), self:GetAttribute("key")
	if newstate == "out" then
		self:SetBinding(true, key, "INTERACTTARGET")
	elseif spell then
		self:SetBinding(true, key, "CLICK ForeverGoFishingKey:LeftButton")
	else
		self:ClearBinding(key)
	end
	fish:SetAttribute("type", newstate ~= "out" and spell and "macro" or nil)
]])

-- The parent of our other boxes the layout has no room for (the quests: Quests.lua, Hud.lua). They keep their own places and shown state.
local rest = CreateFrame("Frame", "ForeverGoFishingRest", UIParent, "SecureHandlerBaseTemplate")
rest:SetAllPoints(UIParent)
ns.FishingHides = rest

local swap = CreateFrame("Button", "ForeverGoFishingSwap", UIParent, "SecureHandlerClickTemplate")
swap:RegisterForClicks("AnyDown")
swap:SetFrameRef("fishing", root)
swap:SetFrameRef("buttons", ns.Secure)
swap:SetFrameRef("rest", rest)
swap:SetAttribute("_onclick", [[
	local fishing, buttons, rest = self:GetFrameRef("fishing"), self:GetFrameRef("buttons"), self:GetFrameRef("rest")
	local live = buttons:GetAttribute("session") == 1
	if button == "FISH_ON" and live then
		buttons:Hide()
		rest:Hide()
		fishing:Show()
	else
		fishing:Hide()
		rest:Show()
		if live then buttons:Show() end
	end
]])
swap:HookScript("PostClick", function() ns.ScreenChanged() end)

local function known() return GetProfessions ~= nil and select(4, GetProfessions()) ~= nil end

local function paint()
	local out = root:GetAttribute("state-line") == "out"
	fish.label:SetText(not fish:GetAttribute("spell") and "Learn Fishing first" or out and "Reel in" or "Fish")
	fish.icon:SetDesaturated(not fish:GetAttribute("spell"))
end
root:HookScript("OnAttributeChanged", function(_, name) if name == "state-line" then paint() end end)

-- By name, which casts the highest rank the player has. Interact with Target takes a selected target before the bobber, so the cast
-- clears it, but not in a fight, where the player needs it.
local function learn()
	local spell = known() and C_Spell.GetSpellName(FISHING) or nil
	if spell ~= fish:GetAttribute("spell") then
		local macro = spell and "/cleartarget [nocombat]\n/cast " .. spell or nil
		fish:SetAttribute("spell", spell)
		fish:SetAttribute("macrotext", macro)
		cast:SetAttribute("macrotext", macro)
		root:SetAttribute("state-line", root:GetAttribute("state-line") or "in")
	end
	paint()
end

-- Its own measures, not ns.Dp's: in combat the frames change places before the game has its new size, and can't be laid out any more.
local function layout()
	local screen = ns.app.screen
	local unit = UIParent:GetHeight() * screen.density / math.max(screen.w, screen.h)
	local function put(button, size, point, x, y, inset)
		button:SetSize(size * unit, size * unit)
		Slot.Size(button, size * unit, inset)
		button:ClearAllPoints()
		button:SetPoint(point, UIParent, point, x * unit, y * unit)
	end
	local middle = L.bottom + (L.fish - L.small) / 2
	put(fish, L.fish, "BOTTOM", 0, L.bottom)
	put(leave, L.small, "BOTTOMLEFT", L.side, middle, 0.22)
	put(gear, L.small, "BOTTOMRIGHT", -L.side, middle, gear.iconInset)
	fish.label:SetPoint("BOTTOM", fish, "TOP", 0, L.label * unit)
end

-- The UI was loaded in the mode, so the buttons were made with an upright screen's measures. Back from it they get a UI load of their own.
local loadedUpright = ns.Fishing()

local function sync()
	local on = ns.Session() and ns.Fishing()
	if loadedUpright and not ns.Fishing() then
		ns.screenWanted = true
		ns.UpdateReload()
	end
	layout()
	learn()
	root:SetShown(on)
	rest:SetShown(not on)
	ns.FishingFeel(on)
	if ns.BeaconRefresh then ns.BeaconRefresh() end
end

-- The button while it is there to tap: Beacon.lua, and the gear for the menu column (Buttons.lua).
function ns.FishingButton() if root:IsShown() then return fish end end
function ns.FishingGear() if root:IsShown() then return gear end end

-- FishingFeel's and the driver's: out of combat only, like all of it.
RegisterStateDriver(root, "line", "[channeling] out; in")
root:HookScript("OnShow", function() ns.BeaconRefresh() end)
root:HookScript("OnHide", function() ns.BeaconRefresh() end)
for _, event in ipairs({ "FWT_READY", "FWT_SCREEN", "FWT_ENABLED", "PLAYER_ENTERING_WORLD" }) do
	ns.Listen(event, function() ns.AfterCombat("fishing", sync) end)
end
for _, event in ipairs({ "SKILL_LINES_CHANGED", "SPELLS_CHANGED" }) do
	ns.Listen(event, function() ns.AfterCombat("fishing:learn", learn) end)
end
