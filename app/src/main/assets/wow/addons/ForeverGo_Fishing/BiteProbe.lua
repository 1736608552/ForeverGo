local ns = ForeverGoUI
if not (ns and ns.debugOn and ns.app and ns.app.fishing) then return end
-- A measurement for test builds, with the logging on only: how loud the game's new sounds are while the player's line is out. It writes to
-- the saved log and tells nothing else: no bite, no vibration. Out before a release unless the owner wants bites found this way.
-- Sounds are numbered in the order they start. A sound at volume 0, stopped at once, gives the newest number; those since the last look are the game's.
local root = _G.ForeverGoFishing
local EVERY, NEW_MAX, LINES_MAX, STEP = 0.1, 40, 60, 0.02
local QUIET = SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856
local probe = CreateFrame("Frame")
probe:Hide()
local began, base, newest, waited, lines, peaks

-- Does this client know the lures of Lure.lua?
local known = {}
for _, id in ipairs({ 6533, 7307, 6532, 291005, 6530, 6811, 259846, 6529, 268880 }) do known[#known + 1] = id .. " " .. tostring(C_Item.DoesItemExistByID(id)) end
ns.Debug("fishing", "lures: " .. table.concat(known, ", "), "I", true)

-- Does the game's own gamepad rumble reach the app while touch is the input? The app's half is in its log (WinHandler).
local function rumble()
	local ok, err = pcall(C_GamePad.SetVibration, "Low", 1)
	ns.Debug("fishing", ("rumble sent: ok %s %s, gamepad on %s"):format(tostring(ok), tostring(err), tostring(C_GamePad.IsEnabled())), "I", true)
end

local function log(text)
	lines = lines + 1
	if lines <= LINES_MAX then ns.Debug("fishing", ("sound at %.2f: %s"):format(GetTime() - began, text), "I", true) end
end

local function number(fn, ...)
	local ok, a, b = pcall(fn, ...)
	if not ok then return nil, "error" end
	local v = b or a
	if issecretvalue and issecretvalue(v) then return nil, "secret" end
	return tonumber(v), type(v)
end

local function look()
	local now, kind = number(PlaySound, QUIET, "Master", false, false, nil, 0)
	if not now then
		log("no number, got " .. kind)
		return probe:Hide()
	end

	pcall(StopSound, now)
	if not newest then base = now end
	for n = math.max((newest or now) + 1, now - NEW_MAX), now - 1 do peaks[n] = 0 end
	newest = now
	for n, peak in pairs(peaks) do
		local volume = number(C_Sound.GetSoundScaledVolume, n)
		if not volume then
			peaks[n] = nil
		elseif volume > peak + STEP then
			peaks[n] = volume
			log(("number +%.0f, volume %.3f"):format(n - base, volume))
		end
	end
end
probe:SetScript("OnUpdate", function(_, elapsed)
	waited = waited + elapsed
	if waited < EVERY then return end

	waited = 0
	look()
end)

root:HookScript("OnAttributeChanged", function(_, name, line)
	if name ~= "state-line" or (line == "reel") == probe:IsShown() then return end
	if line ~= "reel" then
		pcall(C_GamePad.StopVibration)
		return probe:Hide()
	end

	began, base, newest, waited, lines, peaks = GetTime(), nil, nil, 0, 0, {}
	log(("all %s effects %s master %s effects volume %s"):format(tostring(GetCVar("Sound_EnableAllSound")), tostring(GetCVar("Sound_EnableSFX")), tostring(GetCVar("Sound_MasterVolume")), tostring(GetCVar("Sound_SFXVolume"))))
	rumble()
	probe:Show()
end)
