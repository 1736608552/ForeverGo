-- Run from the repo root: lua app/src/test/lua/fishing_row_spec.lua
-- The fishing screen's own buttons and the question about the pole: one tap is one action, nothing is equipped or used without one, no item
-- is ever lost, and in landscape nothing of it is left.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
table.insert(world.FILES, "Quests")
table.insert(world.FILES, "Upright")

local FISHING = "Spell 7620"
local function item(id, name, enchant) return ("|cff|Hitem:%d:%s:::::::60:::::::|h[%s]|h|r"):format(id, enchant or "", name) end
local SWORD, SHIELD, STAFF, AXE = item(10, "Sword", 7), item(11, "Shield"), item(12, "Staff"), item(13, "Axe")
local POOR, GOOD = item(20, "Fishing Pole"), item(21, "Big Iron Fishing Pole")
world.items = {
	[11] = { class = 4, sub = 6 }, [12] = { sub = 10, wide = true }, [20] = { sub = 20, wide = true },
	[21] = { sub = 20, wide = true, lines = { { leftText = "Item Level 20" }, { leftText = "Equip: Increased " .. FISHING .. " +20." } } },
}
local SWITCH, ASK, YES, NO = "ForeverGoFishingSwitch", "ForeverGoFishingAsk", "ForeverGoFishingAskYes", "ForeverGoFishingAskNo"
local ns, chords, did, red, refuseOff

local function flat() return { w = 2340, h = 1080, density = 2.8125, heightIn = 2.7, cutout = 34, follows = true } end
local function upright() return { w = 1080, h = 2340, density = 2.8125, heightIn = 5.9, cutout = 0, top = 34, middle = true, rects = {} } end
local function f(name) return world.named[name] end
local function shown(name) return f(name):IsVisible() end
local function tap(name)
	assert(shown(name), name .. " is there")
	did, red = {}, nil
	world.click(f(name))
	return table.concat(did, ", ")
end
local function ids() return tostring(world.idOf(world.worn[16])) .. " " .. tostring(world.idOf(world.worn[17])) end

-- The game's macro commands. Two hands need both slots, and what comes off needs a place in the bags.
local function find(name)
	for bag, list in pairs(world.bags) do for slot = 1, world.sizes[bag] do if list[slot] and list[slot]:find("[" .. name .. "]", 1, true) then return bag, slot end end end
end
local function stow(link)
	for slot = 1, world.sizes[0] do if not world.bags[0][slot] then world.bags[0][slot] = link return true end end
end
local function wide(link) return link and (world.items[world.idOf(link)] or {}).wide end
local function equipped(slot) world.fire("PLAYER_EQUIPMENT_CHANGED", slot) end
local COMMANDS = {
	["/stopcasting"] = function() did[#did + 1] = "stop" world.channeling = false world.update() end,
	["/cast"] = function(spell) did[#did + 1] = "cast " .. spell world.channeling = spell world.update() end,
	["/equipslot"] = function(rest)
		local slot, name = rest:match("^(%d+) (.+)$")
		slot = tonumber(slot)
		did[#did + 1] = "equip " .. slot .. " " .. name
		local bag, at = name:match("^(%d+) (%d+)$")
		bag, at = tonumber(bag), tonumber(at)
		if bag then did[#did] = "equip " .. slot .. " " .. world.bags[bag][at]:match("%[(.-)%]") else bag, at = find(name) end
		if not bag or slot == 17 and (wide(world.worn[16]) or refuseOff) then return end

		local link, off = world.bags[bag][at], slot == 16 and wide(world.bags[bag][at]) and world.worn[17]
		world.bags[bag][at] = world.worn[slot]
		if off and not stow(off) then world.bags[bag][at] = link return end
		world.worn[slot] = link
		if off then world.worn[17] = nil equipped(17) end
		equipped(slot)
		world.fire("BAG_UPDATE_DELAYED")
	end,
}
function world.macro(line)
	local command, rest = line:match("^(%S+)%s*(.*)$")
	COMMANDS[command](rest)
end

function world.item(what, target) did[#did + 1] = ("use %s on %s"):format(what, target) end

local function boot(spec)
	world.enchant, world.counts, world.usable = nil, spec.counts or {}, {}
	chords, did, red, refuseOff = {}, {}, nil, false
	world.worn, world.bags, world.sizes = { [16] = spec.main, [17] = spec.off }, { [0] = spec.bag or {} }, { [0] = spec.size or 16 }
	C_CVar = { SetTempCVar = function() end, RemoveTempCVar = function() end }
	GetProfessions = function() return nil, nil, nil, 4 end
	GetCurrentKeyBoardFocus, UpdateWindow = function() end, function() end
	SetOverrideBindingClick = function(_, _, key, target, button) chords[key] = { target, button } end
	SetOverrideBinding = function() end
	RegisterAttributeDriver = nil
	local up = spec.upright
	ns = world.boot({
		char = spec.char or { layout = { wheel = { point = "BOTTOMRIGHT", x = 100, y = 130, scale = 1.1, visible = true } } }, forms = spec.forms or 3, fishing = spec.fishing ~= false,
		screen = up and upright() or flat(), pixels = up and { 1080, 2340 } or { 1360, 628 }, screens = { up and flat() or upright() }, core = { "Control", "Beacon" },
		setup = function(n) n.Hub = { Open = function() end, Close = function() end, IsOpen = function() return false end } end,
	})
	function UIErrorsFrame:AddMessage(text) red = text end
	return ns
end
local function turn(on)
	world.resize(on and 628 or 1360, on and 1360 or 628)
	local target = chords[on and "CTRL-SHIFT-F6" or "CTRL-SHIFT-F7"]
	world.click(f(target[1]), target[2])
end
local function icon() return f(SWITCH).fwtSlot.icon:GetTexture() end
local function minutes() for _ = 1, 120 do world.tick(1) end end

-- Without the setting nothing of it is there.
boot({ main = SWORD, bag = { GOOD }, fishing = false })
assert(not f(SWITCH) and not f(ASK))

-- The whole way: the question, the best pole, the switch, and the question on leaving.
boot({ main = SWORD, off = SHIELD, bag = { POOR, GOOD, AXE } })
assert(not shown(SWITCH) and not shown(ASK) and ids() == "10 11", "nothing in landscape")
turn(true)
assert(shown(SWITCH) and shown(ASK) and f(ASK).text:GetText() == "Equip fishing pole?" and ids() == "10 11" and #did == 0, "asks, and equips nothing")
minutes()
assert(shown(ASK) and ids() == "10 11" and #did == 0, "nothing by itself")
assert(tap(YES) == "equip 16 Big Iron Fishing Pole" and ids() == "21 nil" and not shown(ASK), "the pole with the most Fishing")
assert(ns.char.fishGear.main == SWORD and ns.char.fishGear.off == SHIELD and ns.char.fishGear.on and icon() == "item10")
assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and ids() == "10 11" and not ns.char.fishGear, "both back, and forgotten")
assert(not shown(ASK), "not asked again in the same visit")
assert(tap(SWITCH) == "equip 16 Big Iron Fishing Pole" and ids() == "21 nil")
turn(false)
assert(not shown(SWITCH) and shown(ASK) and f(ASK).text:GetText() == "Back to your weapons?" and ids() == "21 nil", "asks in landscape")
assert(tap(YES) == "equip 16 Sword, equip 17 Shield" and ids() == "10 11" and not shown(ASK) and not ns.char.fishGear)
minutes()
assert(not shown(ASK) and find("Axe") and find("Fishing Pole") and find("Big Iron Fishing Pole"), "everything is still there")

-- Not now, Keep pole, and no question about it at the next login.
turn(true)
assert(tap(NO) == "" and not shown(ASK) and ids() == "10 11")
world.fire("BAG_UPDATE_DELAYED")
assert(not shown(ASK))
tap(SWITCH)
turn(false)
assert(tap(NO) == "" and not shown(ASK) and ids() == "21 nil" and ns.char.fishGear.main == SWORD)
local function again(char) boot({ main = world.worn[16], off = world.worn[17], bag = world.bags[0], char = char }) end
again(ns.char)
assert(not shown(ASK) and ns.char.fishGear, "kept")
-- The next visit asks again, and the pole is on, so not on entering.
turn(true)
assert(not shown(ASK))
turn(false)
assert(shown(ASK))
-- The game closes with the pole on: asked once after the next login, until it is answered.
again(ns.char)
assert(shown(ASK) and f(ASK).attrs.kind == "leave")
world.fire("PLAYER_ENTERING_WORLD")
assert(tap(YES) == "equip 16 Sword, equip 17 Shield" and ids() == "10 11")
world.fire("PLAYER_ENTERING_WORLD")
assert(not shown(ASK))

-- In a fight: there and back and there again, without a blocked call.
boot({ main = SWORD, off = SHIELD, bag = { GOOD } })
turn(true)
world.fight(true)
assert(shown(ASK), "a fight leaves the open question")
assert(tap(YES) == "equip 16 Big Iron Fishing Pole" and ids() == "21 nil" and not shown(ASK))
assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and ids() == "10 11")
assert(tap(SWITCH) == "equip 16 Big Iron Fishing Pole" and ids() == "21 nil" and ns.char.fishGear.off == SHIELD)
turn(false)
assert(not shown(SWITCH) and not shown(ASK), "gone at once, asked after the fight")
world.fight(false)
assert(shown(ASK) and tap(YES) == "equip 16 Sword, equip 17 Shield" and ids() == "10 11")
-- The mode begins in a fight, and ends in one with its question open.
world.fight(true)
turn(true)
assert(not shown(ASK) and not shown(SWITCH))
world.fight(false)
assert(shown(ASK) and shown(SWITCH))
world.fight(true)
turn(false)
assert(not shown(ASK), "the open question goes with its screen")
world.fight(false)
assert(not shown(ASK))

-- No room for the off hand: nothing moves. One free place is enough. A two-hander needs none.
boot({ main = SWORD, off = SHIELD, bag = { GOOD }, size = 1 })
turn(true)
assert(tap(YES) == "" and red == "Bags are full" and ids() == "10 11" and not ns.char.fishGear)
world.sizes[0] = 2
world.fire("BAG_UPDATE_DELAYED")
assert(tap(SWITCH) ~= "" and ids() == "21 nil")
boot({ main = STAFF, bag = { GOOD }, size = 1 })
turn(true)
assert(tap(SWITCH) ~= "" and ids() == "21 nil" and not shown(ASK), "the switch answers the question")
assert(tap(SWITCH) == "equip 16 Staff" and ids() == "12 nil" and not ns.char.fishGear)

-- No pole, and a pole with nothing to go back to.
boot({ main = SWORD, bag = { AXE } })
turn(true)
assert(not shown(ASK) and tap(SWITCH) == "" and red == "No fishing pole" and ids() == "10 nil")
boot({ main = GOOD, bag = { AXE } })
turn(true)
assert(not shown(ASK) and tap(SWITCH) == "" and red == "No weapons to switch to" and ids() == "21 nil")
turn(false)
assert(not shown(ASK))

-- Bare hands.
boot({ bag = { GOOD } })
turn(true)
assert(tap(YES) ~= "" and ids() == "21 nil" and not ns.char.fishGear)

-- Another weapon by hand: the saved ones are forgotten.
boot({ main = SWORD, off = SHIELD, bag = { GOOD, AXE } })
turn(true)
tap(YES)
world.macro("/equipslot 16 Axe")
assert(ids() == "13 nil" and not ns.char.fishGear)
turn(false)
assert(not shown(ASK) and ids() == "13 nil")

-- The game refuses the off hand: the next tap is for it alone.
boot({ main = SWORD, off = SHIELD, bag = { GOOD, AXE } })
turn(true)
tap(YES)
refuseOff = true
tap(SWITCH)
assert(ids() == "10 nil" and ns.char.fishGear.off == SHIELD and icon() == "item11")
refuseOff = false
assert(tap(SWITCH) == "equip 17 Shield" and ids() == "10 11" and not ns.char.fishGear)

-- A saved weapon is sold: forgotten once, and the other one still goes back.
tap(SWITCH)
local bag, slot = find("Sword")
world.bags[bag][slot] = nil
world.fire("BAG_UPDATE_DELAYED")
assert(not ns.char.fishGear.main and ns.char.fishGear.off == SHIELD)
bag, slot = find("Shield")
world.bags[bag][slot] = nil
world.fire("BAG_UPDATE_DELAYED")
assert(not ns.char.fishGear and tap(SWITCH) == "" and red == "No weapons to switch to")

-- Two of the same weapon: each hand takes its own from its own place. One of them sold: only the other one is still wanted.
boot({ main = SWORD, off = SWORD, bag = { GOOD, AXE } })
turn(true)
tap(YES)
local exact = {}
local macro = world.macro
world.macro = function(line) exact[#exact + 1] = line macro(line) end
tap(SWITCH)
world.macro = macro
assert(exact[1]:match("^/equipslot 16 %d+ %d+$") and exact[2]:match("^/equipslot 17 %d+ %d+$") and exact[1]:sub(14) ~= exact[2]:sub(14), "two places")
assert(not f(SWITCH).attrs.macrotext:find("%d+ %d+ %d+"), "by name while it waits")
assert(ids() == "10 10" and not ns.char.fishGear, ids())
tap(SWITCH)
bag, slot = find("Sword")
world.bags[bag][slot] = nil
world.fire("BAG_UPDATE_DELAYED")
assert(ns.char.fishGear.main == SWORD and not ns.char.fishGear.off)
assert(tap(SWITCH) == "equip 16 Sword" and ids() == "10 nil" and not ns.char.fishGear)

-- The player reaches a new level with the pole on: the links change, the weapons are the same.
boot({ main = SWORD, off = SHIELD, bag = { GOOD } })
turn(true)
tap(YES)
for at, link in pairs(world.bags[0]) do world.bags[0][at] = link:gsub(":60:", ":61:") end
world.fire("BAG_UPDATE_DELAYED")
assert(ns.char.fishGear.main and tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and not ns.char.fishGear, "levelled up")

-- The lure: the strongest one the character can use, on the pole, once a tap.
local LURE, KEYCAST = "ForeverGoFishingLure", "ForeverGoFishingKey"
local function grey() return f(LURE).attrs.type == nil end
local function swipe() local cd for _, one in ipairs(world.frames) do if one.kind == "Cooldown" and one.parent == f(LURE) then cd = one end end return cd end
boot({ main = SWORD, bag = { GOOD }, counts = { [6533] = 1, [291005] = 2, [6530] = 3, [268880] = 1 } })
C_Item.GetItemSpell = function(id) return "Lure", id * 10 end
local drawn
swipe().SetCooldown = function(_, from, lasts) drawn = { from, lasts } end
swipe().Clear = function() drawn = nil end
turn(true)
assert(grey() and tap(LURE) == "" and red == "No fishing pole", "not on a weapon")
tap(YES)
world.usable[6533] = false
world.fire("SKILL_LINES_CHANGED")
assert(tap(LURE) == "use item:291005 on 16" and not red)
world.usable[6533] = nil
world.fire("SKILL_LINES_CHANGED")
assert(tap(LURE) == "use item:6533 on 16")
-- Fish waits while it is being put on, and never longer.
for _, stop in ipairs({ "UNIT_SPELLCAST_STOP", "PLAYER_REGEN_DISABLED", "FWT_TURN" }) do
	world.fire("UNIT_SPELLCAST_START", "player", "guid", 777)
	world.fire("UNIT_SPELLCAST_START", "party1", "guid", 65330)
	assert(tap(KEYCAST) == "cast " .. FISHING)
	world.channeling = false
	world.update()
	world.fire("UNIT_SPELLCAST_START", "player", "guid", 65330)
	assert(tap(KEYCAST) == "", "a tap on Fish does nothing")
	world.fire("UNIT_SPELLCAST_STOP", "party1")
	assert(tap(KEYCAST) == "")
	world.fire(stop, "player")
	assert(tap(KEYCAST) == "cast " .. FISHING, "after " .. stop)
	world.channeling = false
	world.update()
end
-- With one on: none is used, and the game's cooldown has the time left.
world.enchant = { enchantID = 266, remainingTimeMs = 120000, hasExpirationTime = true }
world.fire("WEAPON_ENCHANT_CHANGED")
assert(tap(LURE) == "" and not red and drawn[2] == 300 and math.abs(drawn[1] + 300 - (world.now + 120)) < 0.01)
world.enchant = nil
world.fire("WEAPON_ENCHANT_CHANGED")
assert(not drawn and not grey())
world.fight(true)
assert(tap(LURE) == "" and not red, "not in a fight")
world.fight(false)
world.counts = {}
world.fire("BAG_UPDATE_DELAYED")
assert(grey() and tap(LURE) == "" and red == "No lures")
-- The hat works from the head only: from the bags the tap would put it on.
world.counts = { [259846] = 1, [6529] = 1 }
world.fire("BAG_UPDATE_DELAYED")
assert(tap(LURE) == "use item:6529 on 16")
world.worn[1] = item(259846, "Wide-Brimmed Fishing Hat")
world.fire("PLAYER_EQUIPMENT_CHANGED", 1)
assert(tap(LURE) == "use 1 on 16")

-- Throw again: there while the line is out, in a fight too, and one tap throws once.
local AGAIN = "ForeverGoFishingAgain"
boot({ main = GOOD })
assert(not shown(AGAIN))
turn(true)
assert(not shown(AGAIN))
for _, fight in ipairs({ false, true }) do
	if fight then world.fight(true) end
	world.channeling = "Hearthstone"
	world.update()
	assert(not shown(AGAIN))
	world.channeling = FISHING
	world.update()
	assert(tap(AGAIN) == "stop, cast " .. FISHING and shown(AGAIN))
	did = {}
	minutes()
	assert(#did == 0)
	world.channeling = false
	world.update()
	assert(not shown(AGAIN))
end
world.fight(false)
world.channeling = FISHING
turn(false)
assert(not shown(AGAIN), "not in landscape, with the line out")

-- The info line.
local INFO = "ForeverGoFishingInfo"
local function line() return shown(INFO) and f(INFO).text:GetText() or nil end
local fishing = true
IsFishingLoot = function() return fishing end
ERR_FISH_ESCAPED = "Your fish got away!"
GetProfessionInfo = function(i) assert(i == 4) return "Fishing", 1, 143, 150 end
boot({ main = GOOD })
local function catch() world.fire("LOOT_READY") world.fire("LOOT_READY") world.fire("LOOT_CLOSED") end
catch()
assert(not line())
local plain = ns.HudRects().loot.b
turn(true)
assert(line() == "Fishing 143/150 · 0 caught · 0 got away", line())
catch() catch()
world.fire("UI_ERROR_MESSAGE", 1, ERR_FISH_ESCAPED)
world.fire("UI_ERROR_MESSAGE", 1, "Something else")
fishing = false
catch()
fishing = true
assert(line() == "Fishing 143/150 · 2 caught · 1 got away", line())
local rects, _, top, _, bottom = ns.HudRects(), world.rect(f(INFO))
assert(bottom <= rects.cast.t + 0.01 and top >= rects.loot.b and top >= rects.party.b and top >= rects.tracker.b and rects.errors.b < top, "over the cast bar, under the loot window and the rest")
assert(world.at(select(1, world.rect(f(INFO))) + 5, (top + bottom) / 2) == nil, "a tap goes through it")
turn(false)
assert(not line() and ns.HudRects().loot.b == plain)
turn(true)
assert(line() == "Fishing 143/150 · 0 caught · 0 got away", "from zero each time")
-- Away while the chat covers its place.
world.click(f(chords["CTRL-SHIFT-F9"][1]), chords["CTRL-SHIFT-F9"][2])
assert(ns.ChatOpen() and not line())
world.click(f(chords["CTRL-SHIFT-F9"][1]), chords["CTRL-SHIFT-F9"][2])
assert(line())
-- The other fishing addon has a display and soft targets of its own; our buttons work beside it.
local feel
world.addons = { SchmendrickFishingForever = true }
boot({ main = SWORD, bag = { GOOD } })
C_CVar.SetTempCVar = function(name) if name:find("SoftTarget") then feel = name end end
turn(true)
assert(not line() and not feel and shown(SWITCH) and tap(YES) ~= "")
world.addons = nil

-- Their places: in line, clear of the stick, the wheel, the stances and the custom buttons, and a tap reaches them.
for _, forms in ipairs({ 0, 3, 7 }) do
	for _, n in ipairs({ 0, 2, 6 }) do
		local list = {}
		for i = 1, n do list[i] = { kind = "spell", id = 100 + i, name = "Spell " .. 100 + i } end
		boot({ main = SWORD, bag = { GOOD }, forms = forms, char = { quickSeed = 1, quick = { n = n, v = 3, slotless = 1, list = list }, wheelSets = { v = 1, migrated = 1 }, layout = {} } })
		turn(true)
		world.channeling = FISHING
		world.update()
		local boxes, W, H = {}, ns.Screen()
		local L = ns.FISHING_DP
		for i = 1, 3 do
			local button = ns.FishRow.buttons[i]
			do
				local l, t, r, b = world.rect(button)
				assert(l >= ns.Dp(L.latch) - 0.01 and b <= H - ns.Dp(L.wheel) and t >= H - ns.Dp(L.controls), "over the stick and the wheel, under the cast bar")
				assert(world.at((l + r) / 2, (t + b) / 2) == button)
				boxes[#boxes + 1] = { l, t, r, b }
			end
		end
		for i = 1, forms do boxes[#boxes + 1] = { world.rect(f("ForeverywhereTouchStance" .. i)) } end
		for i = 1, n do boxes[#boxes + 1] = { world.rect(f("ForeverywhereTouchQuick" .. i)) } end
		boxes[#boxes + 1] = { world.rect(f(ASK)) }
		assert(#boxes == forms + n + 4)
		for i, a in ipairs(boxes) do
			assert(a[1], ("%d stances, %d buttons: %d has no place"):format(forms, n, i))
			assert(a[1] >= 0 and a[3] <= W + 0.01)
			for j = i + 1, #boxes do
				local b = boxes[j]
				assert(a[3] <= b[1] + 0.01 or b[3] <= a[1] + 0.01 or a[4] <= b[2] + 0.01 or b[4] <= a[2] + 0.01, ("%d stances, %d buttons: %d and %d"):format(forms, n, i, j))
			end
		end
	end
end

-- Behind an open window as faint as the wheel.
ns.SHEET_ALPHA = 0.25
for _, open in ipairs({ true, false }) do
	ns.Fire("FWT_SHEET", open)
	for _, frame in ipairs({ ns.FishRow.root, f(INFO) }) do assert(frame:GetAlpha() == (open and ns.SHEET_ALPHA or 1), "faint: " .. tostring(open)) end
end

-- Any window of the game lies over them.
for _, name in ipairs({ SWITCH, LURE, AGAIN, ASK, YES, INFO }) do assert(f(name):GetFrameStrata() == "LOW", name) end

-- Every language has every text.
for code, texts in pairs(ns.FishRow.STRINGS) do for key in pairs(ns.FishRow.STRINGS.enUS) do assert(texts[key], code .. ": " .. key) end end

-- Nothing runs by itself, looks at the bobber or the sound, or moves items other than by equipping them. BiteProbe measures sounds, in a logging build only.
for _, name in ipairs(world.FISHING) do
	if name ~= "Button" and name ~= "Bite" and name ~= "BiteProbe" then
		local source = assert(io.open("app/src/main/assets/wow/addons/ForeverGo_Fishing/" .. name .. ".lua")):read("a"):gsub("%-%-[^\n]*", "")
		for _, word in ipairs({ "OnUpdate", "C_Timer", "NewTicker", "softinteract", "SOUND", "PlaySound", "EquipItemByName", "PickupContainerItem", "PickupInventoryItem", "UseContainerItem", "DeleteCursorItem", "UseInventoryItem", "Binding", "EnableKeyboard" }) do
			assert(not source:find(word), name .. ": " .. word)
		end
	end
end

io.write("fishing_row_spec ok\n")
