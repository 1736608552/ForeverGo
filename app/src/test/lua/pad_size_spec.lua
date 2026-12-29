-- Run from the repo root: /opt/homebrew/bin/lua app/src/test/lua/pad_size_spec.lua
-- The game's size over the app's Virtual pad. The client here does what the phone's logs showed: asked to look at its window it takes
-- the window's size over, but a size it has already loses the 22 rows of a title bar, and comes back when it is asked again.
dofile("app/src/test/lua/guard.lua")
local CORE = "app/src/main/assets/wow/addons/ForeverGo/Core.lua"

local function frame()
	local f = { SetScript = function() end, RegisterEvent = function() end }
	return f
end

-- window and size: { w, h } the window has and the client thinks it has.
local function boot(pad, window, size)
	local calls, later, clock, lines, ns = 0, {}, 100, {}, {}
	SlashCmdList = {}
	UIParent = { GetHeight = function() return 768 end, GetWidth = function() return 768 * size[1] / size[2] end }
	function CreateFrame() return frame() end
	function InCombatLockdown() return false end
	function GetTime() return clock end
	function GetCVar() end
	function GetPhysicalScreenSize() return size[1], size[2] end
	function UpdateWindow()
		calls = calls + 1
		local same = size[1] == window[1] and size[2] == window[2]
		size = { window[1], same and window[2] - 22 or window[2] }
		ns.Fire("DISPLAY_SIZE_CHANGED")
	end
	C_Timer = { After = function(wait, fn) later[#later + 1] = { at = clock + wait, fn = fn } end }

	ForeverGoAppSettings = nil
	assert(loadfile("app/src/test/lua/Settings.lua"))("ForeverGo", ns)
	ForeverGoAppSettings.screen.follows = true
	ForeverGoAppSettings.pad = pad
	assert(loadfile(CORE))("ForeverGo", ns)
	ns.debugOn, ns.Debug, ns.UpdateReload = true, function(_, text) lines[#lines + 1] = text end, function() end

	local game = { ns = ns, lines = lines }
	function game.calls() return calls end
	function game.height() return size[2] end
	function game.window(w, h) window = { w, h } end
	function game.pass(seconds)
		local till = clock + seconds
		while true do
			table.sort(later, function(a, b) return a.at < b.at end)
			if not later[1] or later[1].at > till then break end
			local job = table.remove(later, 1)
			clock = math.max(clock, job.at)
			job.fn()
		end
		clock = till
	end
	return game
end

local PAD = { w = 1342, h = 1074 }

-- A load over the pad with the right size: the game is left alone.
local game = boot(PAD, { 1342, 1074 }, { 1342, 1074 })
game.ns.Fire("PLAYER_LOGIN")
game.pass(5)
assert(game.calls() == 0 and game.height() == 1074, "a right size is not asked for")

-- The app's request comes with the size right already: the rows are back at once, and no reload is asked for.
game.ns.ScreenChanged()
game.pass(5)
assert(game.calls() == 2 and game.height() == 1074, "the title bar's rows are back")
assert(not game.ns.screenWanted, "the pad's size needs no reload")
assert(game.lines[1] == "window looked at, the app asked, size before 1342x1074", game.lines[1])
assert(game.lines[2] == "window looked at, title bar, size before 1342x1052", game.lines[2])
for _ = 1, 4 do game.ns.ScreenChanged() game.pass(3) end
assert(game.height() == 1074, "however often the app asks")

-- A wrong size at the load is taken over with one look.
game = boot(PAD, { 1342, 1074 }, { 1342, 816 })
game.ns.Fire("PLAYER_LOGIN")
game.pass(5)
assert(game.calls() == 1 and game.height() == 1074, "a wrong one is")

-- Back on Touch, where the app may ask more than once.
game = boot({}, { 1766, 816 }, { 1342, 816 })
for _ = 1, 3 do game.ns.ScreenChanged() game.pass(3) end
assert(game.height() == 816, "Touch keeps its height too")

-- A game without the Virtual pad is asked exactly as before.
game = boot(nil, { 1766, 816 }, { 1766, 816 })
game.ns.ScreenChanged()
game.pass(5)
assert(game.calls() == 1, "one look, nothing after it")
game = boot(nil, { 1342, 1074 }, { 1342, 1074 })
game.ns.Fire("PLAYER_LOGIN")
game.pass(5)
assert(game.calls() == 1, "a shape nobody told it about is asked for")

print("pad_size_spec ok")
