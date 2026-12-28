local ns = ForeverGoUI
if not (ns and ns.debugOn and ns.app and ns.app.fishing) then return end
-- Two one-off questions for a test build, with the logging on only. Out before a release.
local function log(text) ns.Debug("fishing", text, "I", true) end

-- Does this client know the lures of Lure.lua?
local known = {}
for _, id in ipairs({ 6533, 7307, 6532, 291005, 6530, 6811, 259846, 6529, 268880 }) do known[#known + 1] = id .. " " .. tostring(C_Item.DoesItemExistByID(id)) end
log("lures: " .. table.concat(known, ", "))

-- Does the game's own gamepad rumble reach the app while touch is the input? The app's half is in its log (WinHandler).
ns.Listen("UNIT_SPELLCAST_CHANNEL_START", function(unit)
	if unit ~= "player" or not ns.Fishing() then return end

	local ok, err = pcall(C_GamePad.SetVibration, "Low", 1)
	log(("rumble sent: ok %s %s, gamepad on %s"):format(tostring(ok), tostring(err), tostring(C_GamePad.IsEnabled())))
end)
ns.Listen("UNIT_SPELLCAST_CHANNEL_STOP", function(unit) if unit == "player" then pcall(C_GamePad.StopVibration) end end)
