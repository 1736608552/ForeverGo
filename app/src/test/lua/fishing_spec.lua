-- Run from the repo root: lua app/src/test/lua/fishing_spec.lua
-- The fishing mode: one button, one action a tap and nothing by itself, the layout on an upright screen, and every saved place and every
-- frame of the wheel and the grid as it was afterwards, in a fight too.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
table.insert(world.FILES, "Quests")

-- A quest with an item: its secure button locks the box in a fight, as in the game.
C_QuestLog = {
	GetNumQuestWatches = function() return 1 end, GetQuestIDForQuestWatchIndex = function() return 11 end, GetLogIndexForQuestID = function(id) return id end,
	GetInfo = function(id) return { title = "Boars", level = 5, questID = id } end, GetQuestObjectives = function() return { { text = "3/8 Boar slain" } } end,
	IsComplete = function() return false end,
}
GetQuestLogSpecialItemInfo = function() return "|Hitem:555|h[Rod]|h", 134400, 1, false end
GetQuestLogSpecialItemCooldown = function() return 0, 0, 1 end

-- Galaxy S26: 2340x1080, the game 1360x628 of it, and the same phone upright.
local function flat() return { w = 2340, h = 1080, density = 2.8125, heightIn = 2.7, cutout = 34, follows = true } end
local function upright() return { w = 1080, h = 2340, density = 2.8125, heightIn = 5.9, cutout = 0, top = 34, rects = {} } end
local KEY = "CTRL-SHIFT-F8"
local cvars, profession, chords, ns

local function text(v, depth)
	if type(v) ~= "table" then return tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = tostring(k) end
	table.sort(keys)
	for _, k in ipairs(keys) do out[#out + 1] = k .. "=" .. text(v[k] == nil and v[tonumber(k)] or v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end
local function saved() return text(ForeverGoCharDB) .. text(ForeverGoDB) end

local function copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = copy(x) end
	return out
end
local function boot(char, fishing, screen, db)
	cvars, chords, profession = {}, {}, 4
	C_CVar = { SetTempCVar = function(name, v) cvars[name] = v end, RemoveTempCVar = function(name) cvars[name] = nil end }
	GetProfessions = function() return nil, nil, nil, profession end
	GetCurrentKeyBoardFocus, UpdateWindow = function() end, function() end
	SetOverrideBindingClick = function(_, _, key, target, button) chords[key] = { target, button } end
	SetOverrideBinding = function() end
	RegisterAttributeDriver = nil
	ns = world.boot({
		char = char, db = db, forms = 3, fishing = fishing, screen = screen or flat(), pixels = screen and { screen.w, screen.h } or { 1360, 628 },
		screens = fishing and { screen and flat() or upright() } or nil, core = { "Control", "Beacon" },
		setup = function(n) n.Hub = { Open = function() end, Close = function() end, IsOpen = function() return false end } end,
	})
	return ns
end
-- The app's key: what is bound to it runs, a click binding on its frame.
local function chord(key)
	local target = assert(chords[key], key)
	world.click(world.named[target[1]], target[2])
end
local function turn(on)
	world.resize(on and 628 or 1360, on and 1360 or 628)
	chord(on and "CTRL-SHIFT-F6" or "CTRL-SHIFT-F7")
end
local function channel(on) world.channeling = on world.update() world.check() end

-- The game's end of KEY: what a press and its release do, by the binding of that moment. did: every action, in order.
local CAST, REEL = "CLICK ForeverGoFishingKey:LeftButton", "INTERACTTARGET"
local did, tooFar = {}, false
local MACRO = {
	["/cleartarget"] = function() if world.target then did[#did + 1] = "clear" world.setTarget(false) end end,
	["/cast"] = function(spell) did[#did + 1] = "cast " .. spell channel(true) end,
}
local function phase(down)
	local bound = world.bindings[KEY]
	local name, mouse = (bound or ""):match("^CLICK (.+):(.+)$")
	if name then
		local f, wanted = world.named[name], false
		for _, click in ipairs(f.clicks) do wanted = wanted or click == (down and "AnyDown" or "AnyUp") or click == mouse .. (down and "Down" or "Up") end
		if not wanted or f.attrs.useOnKeyDown ~= down then return end

		assert(f.attrs.type == "macro")
		for line in f.attrs.macrotext:gmatch("[^\n]+") do
			local command, rest = line:match("^(%S+)%s*(.*)$")
			local plain = rest:gsub("^%[nocombat%]%s*", "")
			if plain == rest or not world.combat then MACRO[command](plain) end
		end
	elseif bound == REEL and down then
		-- A selected target comes before the bobber.
		did[#did + 1] = world.target and "talk" or tooFar and "too far" or "reel in"
		if did[#did] == "reel in" then channel(false) end
	end
end
-- One tap: what it did. held: seconds between the press and the release.
local function tap(held)
	did = {}
	phase(true)
	for _ = 1, held or 0 do world.tick(1) end
	phase(false)
	return table.concat(did, ", ")
end
local function shown(name) return world.named[name]:IsVisible() end
local function feel() return tostring(cvars.SoftTargetInteract) .. " " .. tostring(cvars.SoftTargetInteractArc) .. " " .. tostring(cvars.SoftTargetInteractRange) end
-- The strips are laid out for each screen, and the mode's own frames are hidden. A tooltip goes where it is shown.
local function snapshot() return world.snapshot(function(name) return name:find("Fishing") or name:find("Beacon") or name:find("Tip") or name:find("Tooltip") end) end
local function same(a, b, what)
	for name, line in pairs(a) do assert(b[name] == line, ("%s: %s\n%s\n--\n%s"):format(what, name, line, tostring(b[name]))) end
end

local function gridChar()
	return { mode = "grid", buttonPlaces = 4, quickSeed = 1, quick = { n = 0, slotless = 1 }, wheelSets = { v = 1, migrated = 1 },
		grid = { v = 3, pages = 2, sets = { [1] = { { kind = "spell", id = 101, name = "Spell 101" } } } } }
end
local function wheelChar() return { layout = { ["key:STICK"] = nil, wheel = { point = "BOTTOMRIGHT", x = 100, y = 130, scale = 1.1, visible = true } } } end

-- The setting off: none of it is there.
boot(wheelChar(), nil)
assert(not world.named.ForeverGoFishing and not ns.FishingButton and not chords["CTRL-SHIFT-F6"] and not ns.Fishing(), "nothing without the setting")
assert(world.named.ForeverywhereTouchMenuRailParent.parent == ns.Secure)

for what, char in pairs({ wheel = wheelChar, grid = gridChar }) do
	boot(char(), true)
	assert(not shown("ForeverGoFishing") and ns.Secure:IsVisible(), what .. ": a game starts without it")
	assert(feel() == "nil nil nil")
	-- The game's picture is a rounded share of the phone's.
	world.resize(1360, 628)
	local before, places = saved(), snapshot()

	turn(true)
	assert(ns.Fishing() and shown("ForeverGoFishingCast") and not ns.Secure:IsVisible(), what .. ": the layout is up, the buttons are gone")
	assert(not shown("ForeverywhereTouchMenu") and shown("ForeverGoFishingGear") and shown("ForeverGoFishingLeave"))
	assert(saved() == before, what .. ": nothing saved going in")
	assert(feel() == "3 2 40")

	-- In the lower third, in the middle, and each button takes its tap.
	local W, H = ns.Screen()
	for _, name in ipairs({ "ForeverGoFishingCast", "ForeverGoFishingLeave", "ForeverGoFishingGear" }) do
		local l, t, r, b = world.rect(world.named[name])
		assert(l >= 0 and r <= W and t >= H * 2 / 3 and b <= H, name .. " in the lower third")
		assert(world.at((l + r) / 2, (t + b) / 2) == world.named[name], name .. " takes taps")
	end
	local l, _, r = world.rect(world.named.ForeverGoFishingCast)
	assert(math.abs((l + r) / 2 - W / 2) < 0.01)

	-- The game's frames stay on the screen and over the buttons.
	local rects, top = ns.HudRects(), H - ns.Dp(ns.FISHING_DP.top)
	for _, key in ipairs({ "player", "target", "focus", "minimap", "buff", "debuff", "tracker", "party", "cast", "loot", "chat" }) do
		local box = rects[key]
		assert(box.l >= 0 and box.r <= W + 0.01 and box.t >= 0 and box.b <= H, what .. ": " .. key .. " on the screen")
		if key ~= "chat" then assert(box.b <= top + 0.01, key .. " over the buttons") end
	end
	assert(rects.player.t > ns.Dp(34) and rects.minimap.t > ns.Dp(34), "under the camera")
	assert(rects.player.r <= rects.minimap.l and rects.buff.l >= rects.player.r)

	-- The beacon gives the app the button's place, and says the same whatever happens to the line.
	local function beacon() return ns.BeaconBits() .. " " .. table.concat(ns.BeaconV2.Payload(), ",") end
	local payload = ns.BeaconV2.Payload()
	assert(payload[1] == 12 and ns.BeaconBits():sub(20, 20) == "1")
	assert(math.abs((payload[2] * 256 + payload[3]) / 65535 - l / W) < 0.001)

	-- One key: it casts, and while the player channels it is the game's own Interact with Target. Each is one action of the client's.
	assert(world.bindings[KEY] == CAST)
	local cast, quiet = world.named.ForeverGoFishingCast, beacon()
	assert(cast.attrs.type == "macro" and cast.attrs.macrotext == "/cleartarget [nocombat]\n/cast Spell 7620" and cast.attrs.useOnKeyDown == false and #cast.clicks == 1)
	channel(true)
	assert(world.bindings[KEY] == "INTERACTTARGET" and cast.attrs.type == nil, "a tap on the button itself never casts over the line")
	assert(beacon() == quiet, "the app does not learn about the line")
	-- Time alone does nothing, with the finger down or not.
	local bound = text(world.bindings)
	world.down = true
	for _ = 1, 40 do world.tick(1) end
	world.down = false
	assert(text(world.bindings) == bound and beacon() == quiet)
	channel(false)
	assert(world.bindings[KEY] == CAST)

	-- A tap is one action. The release after a reel-in comes with KEY back on the cast, and a finger that stays down adds nothing.
	for _, held in ipairs({ 0, 10 }) do
		assert(tap(held) == "cast Spell 7620" and world.bindings[KEY] == REEL, what)
		assert(tap(held) == "reel in" and world.bindings[KEY] == CAST, what .. ": the release does not cast")
	end
	phase(false)
	assert(#did == 1 and world.bindings[KEY] == CAST, "a release alone does nothing")

	-- A selected target is cleared by the cast, so the next tap takes the fish.
	world.setTarget(true)
	assert(tap() == "clear, cast Spell 7620" and not world.target and tap() == "reel in", what .. ": a target does not take the reel-in")

	-- In a fight the target stays, and the button still works.
	world.setTarget(true)
	world.fight(true)
	assert(tap() == "cast Spell 7620" and world.target and world.bindings[KEY] == REEL)
	world.setTarget(false)
	assert(tap() == "reel in" and world.bindings[KEY] == CAST)
	world.fight(false)

	-- The bobber is too far: the next tap tries again, and casts once the line is in.
	tooFar = true
	assert(tap() == "cast Spell 7620" and tap() == "too far" and world.bindings[KEY] == REEL)
	tooFar = false
	assert(tap() == "reel in")
	tooFar = true
	assert(tap() == "cast Spell 7620" and tap() == "too far")
	channel(false)
	tooFar = false
	assert(tap() == "cast Spell 7620" and tap() == "reel in", what .. ": never dead")

	-- Two minutes without a tap, with the line in and out.
	for _, out in ipairs({ false, true }) do
		channel(out)
		did = {}
		local before = text(world.bindings)
		for _ = 1, 120 do world.tick(1) end
		assert(#did == 0 and text(world.bindings) == before and world.channeling == out, "nothing by itself")
	end
	channel(false)

	-- Out by the button: the app is asked, as by the gear's Quick Options.
	local leaves = ns.BeaconV2.Payload()[11]
	world.click(world.named.ForeverGoFishingLeave)
	assert(ns.BeaconV2.Payload()[11] == leaves + 1 and shown("ForeverGoFishingCast"), "the app turns the phone, not the addon")

	-- The menu column, from the layout's own gear, inside the screen.
	world.click(world.named.ForeverGoFishingGear)
	assert(ns.railOpen and shown("ForeverywhereTouchRailQuickOptions"), "the gear's column opens")
	local sl, st, sr, sb = world.rect(world.named.ForeverywhereTouchMenuRailScroll)
	assert(sl >= 0 and sr <= W and st >= 0 and sb <= H)
	world.click(world.named.ForeverGoFishingGear)
	assert(not ns.railOpen)
	ns.EditMode.Enter()
	assert(not ns.EditMode.IsOpen(), "no Edit Mode for the hidden buttons")

	turn(false)
	assert(not shown("ForeverGoFishing") and ns.Secure:IsVisible() and feel() == "nil nil nil", what .. ": all back")
	assert(saved() == before, what .. ": saved data unchanged, byte for byte")
	same(places, snapshot(), what .. " afterwards")

	-- A fight: the buttons change places at once, both ways, and nothing is blocked.
	turn(true)
	world.fight(true)
	assert(shown("ForeverGoFishingLeave"))
	turn(false)
	assert(not shown("ForeverGoFishing") and ns.Secure:IsVisible(), "the wheel is back in the fight")
	same({ main = places.ForeverywhereTouchWheelMain }, { main = snapshot().ForeverywhereTouchWheelMain }, "main")
	world.fight(false)
	same(places, snapshot(), what .. " after the fight")
	world.fight(true)
	turn(true)
	assert(shown("ForeverGoFishingCast") and not ns.Secure:IsVisible())
	world.fight(false)
	turn(false)
	same(places, snapshot(), what .. " after a fight that began it")
	assert(saved() == before)

	-- A UI load in the mode, then out of it: that asks for another one, and then all is as after a load without the mode.
	local mine, account = copy(ForeverGoCharDB), copy(ForeverGoDB)
	local grid = text(mine.grid)
	boot(copy(mine), true, nil, copy(account))
	local plain = saved()
	boot(copy(mine), true, upright(), copy(account))
	assert(shown("ForeverGoFishingCast") and not ns.Secure:IsVisible(), "still there after a UI load")
	assert(not ns.reloadWanted)
	turn(false)
	assert(ns.Secure:IsVisible() and not shown("ForeverGoFishing") and ns.reloadWanted, "out of it, with a UI load to come")
	assert(text(ForeverGoCharDB.grid) == grid, "the grid is never touched")
	mine, account = copy(ForeverGoCharDB), copy(ForeverGoDB)
	account.layoutDiag = { account.layoutDiag[1] }
	boot(mine, true, nil, account)
	assert(saved() == plain, what .. ": a UI load in the mode leaves nothing of it")
end

-- The Quest box, in the left column, moved by the player and hidden in Edit Mode: gone in the mode, and as it was after it, in a fight too.
local QUESTS = "ForeverywhereTouchQuests"
for what, place in pairs({ column = false, moved = { point = "TOPLEFT", x = 300, y = -120, h = 90 }, hidden = { visible = false, v = 2 } }) do
	local char = wheelChar()
	char.layout.quests = place or nil
	boot(char, true)
	world.resize(1360, 628)
	local before = saved()
	local function spot() return text({ world.rect(world.named[QUESTS]) }) end
	local at, visible = spot(), what ~= "hidden"
	local function back(msg) assert(shown(QUESTS) == visible and spot() == at and saved() == before, what .. ": the quests are back " .. msg) end
	back("at the start")
	if what == "moved" then assert(math.abs(world.rect(world.named[QUESTS]) - ns.Dp(300)) < 1, "at the player's place") end
	turn(true)
	assert(not shown(QUESTS), what .. ": no quests in the mode")
	-- News from the game while it is hidden.
	world.fire("QUEST_LOG_UPDATE")
	ns.HudChrome()
	assert(not shown(QUESTS), what .. ": still none")
	turn(false)
	back("afterwards")
	turn(true)
	world.fight(true)
	turn(false)
	back("in the fight")
	turn(true)
	assert(not shown(QUESTS), what .. ": gone in the fight")
	world.fight(false)
	turn(false)
	back("after the fight")
end

-- In a group the mode shows the party, also with the quests picked, and leaves the pick alone.
local grouping = IsInGroup
IsInGroup = function() return true end
boot(wheelChar(), true)
ns.char.hudTab = "quests"
ns.HudChrome()
local tabs = ns.HudTabs.frame()
assert(shown(QUESTS) and tabs:IsVisible())
turn(true)
assert(not shown(QUESTS) and not tabs:IsVisible() and ns.char.hudTab == "quests")
turn(false)
assert(shown(QUESTS) and tabs:IsVisible() and ns.char.hudTab == "quests")
IsInGroup = grouping

-- A character that can't fish.
boot(wheelChar(), true)
profession = nil
world.fire("SKILL_LINES_CHANGED")
turn(true)
local cast = world.named.ForeverGoFishingCast
assert(cast.label.text == "Learn Fishing first" and cast.attrs.type == nil and world.bindings[KEY] == nil and tap() == "")
profession = 4
world.fire("SKILL_LINES_CHANGED")
assert(cast.label.text == "Fish" and cast.attrs.type == "macro" and tap() == "cast Spell 7620")

-- Nothing in the file runs on a timer or looks at the bobber, the sound or the loot.
local source = assert(io.open("app/src/main/assets/wow/addons/ForeverGo_Touch/Fishing.lua")):read("a"):gsub("%-%-[^\n]*", "")
for _, word in ipairs({ "OnUpdate", "C_Timer", "NewTicker", "softinteract", "SOUND", "UNIT_SPELLCAST", "LOOT", "Click%(" }) do assert(not source:find(word), word) end

io.write("fishing_spec ok\n")
