local ns = ForeverGoUI
if not (ns and ns.app and ns.app.fishing) then return end
-- The switch between the weapons and the fishing pole, and the question about it when the fishing screen comes and goes.
--
-- Only a tap equips: the switch and the question's first button run the same macro, written out of a fight. Main hand and off hand only.
-- What they held is saved per character right before the pole goes on (ns.char.fishGear: main, off = item links, on = the pole was seen
-- worn, keep = the player said no on leaving) and forgotten once both are back, or when the player puts on something else.
-- In a fight normal code can't write a macro, so a tap there turns the switch to its other macro in restricted code.
local Row = ns.FishRow
local T, root, log = Row.T, Row.root, Row.Log
local MAIN, OFF, WEAPON, POLE = 16, 17, 2, 20
local POLE_ICON, WEAPON_ICON = [[Interface\Icons\INV_Fishingpole_02]], [[Interface\Icons\INV_Sword_04]]

local function worn(slot) return GetInventoryItemLink("player", slot) end
local function idOf(link) return link and tonumber(link:match("item:(%d+)")) end

-- An item with its enchant, gems and suffix. What follows in a link changes with the player's level.
local FIELDS = "item" .. (":[^:|]*"):rep(7)
local function key(link) return link and (link:match(FIELDS) or link:match("item:%d+")) end

local function isPole(link)
	if not link then return false end

	local class, sub = select(6, C_Item.GetItemInfoInstant(idOf(link)))
	return class == WEAPON and sub == POLE
end

function Row.PoleOn() return isPole(worn(MAIN)) end

local function scan(each)
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info then each(info.hyperlink, bag, slot) end
		end
	end
end

-- The Fishing a pole gives, by its tooltip: "Equip: ... Fishing ... 20", or "+20 Fishing".
local function bonus(bag, slot)
	local data, best = C_TooltipInfo.GetBagItem(bag, slot), 0
	local onEquip, name = ITEM_SPELL_TRIGGER_ONEQUIP, Row.Spell()
	for _, line in ipairs(data and data.lines or {}) do
		local text = line.leftText or ""
		local n = onEquip and text:find(onEquip, 1, true) and text:match("%d+") or name and text:find(name, 1, true) and text:match("%+(%d+)")
		best = math.max(best, tonumber(n) or 0)
	end

	return best
end

local function findPole()
	local best, most
	scan(function(link, bag, slot)
		if not isPole(link) then return end

		local gives = bonus(bag, slot)
		if not best or gives > most then best, most = link, gives end
	end)

	return best
end

-- A bag for anything, not a quiver.
local function freeSlot()
	for bag = 0, NUM_BAG_SLOTS or 4 do
		local free, family = C_Container.GetContainerNumFreeSlots(bag)
		if free > 0 and (family or 0) == 0 then return true end
	end

	return false
end

-- used: the places in the bags that are taken, for a macro that runs right away: it names the exact place, so of two alike each hand gets
-- its own. Without it by name: what is in which place may change before the tap.
local function equip(slot, link, used)
	if not link then return nil end

	local place
	if used then
		scan(function(one, bag, at)
			local here = bag .. " " .. at
			if place or used[here] or key(one) ~= key(link) then return end

			place, used[here] = here, true
		end)
	end
	local name = link:match("%[(.-)%]")
	return ("/equipslot %d %s"):format(slot, place or name and name ~= "" and name or "item:" .. idOf(link))
end
local function weapons(main, off, used)
	local lines = {}
	lines[1] = equip(MAIN, main, used)
	lines[#lines + 1] = equip(OFF, off, used)
	return #lines > 0 and table.concat(lines, "\n") or nil
end

local function forget(why)
	log(why)
	ns.char.fishGear = nil
end

-- What the saved weapons are worth after a change of what is worn. In a fight too: it only reads.
local function settle()
	local saved = ns.char and ns.char.fishGear
	if not saved then return end

	local main, off = worn(MAIN), worn(OFF)
	if isPole(main) then saved.on = true return end
	if not saved.on then return end

	local mainBack, offBack = key(main) == key(saved.main), key(off) == key(saved.off)
	if mainBack and offBack then return forget("weapons are back") end
	if main and not mainBack or off and not offBack then forget("other weapons put on by hand, saved ones forgotten") end
end

-- Sold, banked or mailed.
local function dropGone()
	local saved = ns.char and ns.char.fishGear
	if not (saved and saved.on) then return end

	local have, any = {}, false
	local function count(link) have[key(link)] = (have[key(link)] or 0) + 1 end
	scan(function(link)
		count(link)
		any = true
	end)
	-- Bags the client has not read yet.
	if not any then return end

	for _, slot in ipairs({ MAIN, OFF }) do if worn(slot) then count(worn(slot)) end end
	for _, hand in ipairs({ "main", "off" }) do
		local link = saved[hand]
		local left = link and have[key(link)] or 0
		if link and left == 0 then
			log(("saved %s hand %s is no longer in the bags, forgotten"):format(hand, idOf(link)))
			saved[hand] = nil
		elseif link then
			have[key(link)] = left - 1
		end
	end
	if not (saved.main or saved.off) then ns.char.fishGear = nil end
end

local switch = Row.Button("ForeverGoFishingSwitch", 1)
root:SetFrameRef("switch", switch)

-- The question. Our own frame with the look of ns.Confirm, but its buttons are secure. LOW: under every window of the game.
local BOX = { w = 248, h = 104, pad = 14, button = 106, high = 36, up = 356 }
local box = CreateFrame("Frame", "ForeverGoFishingAsk", UIParent, "SecureHandlerBaseTemplate")
box:Hide()
box:SetFrameStrata("LOW")
box:SetFrameLevel(300)
box:EnableMouse(true)
box:SetSize(BOX.w, BOX.h)
CreateFrame("Frame", nil, box, "DialogBorderDarkTemplate"):SetAllPoints()
box.text = box:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
box.text:SetPoint("TOP", 0, -BOX.pad - 4)
box.text:SetWidth(BOX.w - 2 * BOX.pad)
root:SetFrameRef("box", box)

local function choice(name, side)
	local button = CreateFrame("Button", name, box, "UIPanelButtonTemplate, SecureActionButtonTemplate")
	ns.Slotless.Release(button)
	button:SetSize(BOX.button, BOX.high)
	button:SetPoint(side < 0 and "BOTTOMLEFT" or "BOTTOMRIGHT", box, side < 0 and "BOTTOMLEFT" or "BOTTOMRIGHT", -side * BOX.pad, BOX.pad)
	return button
end
local yes, no = choice("ForeverGoFishingAskYes", -1), choice("ForeverGoFishingAskNo", 1)

-- now: what a tap puts on, "pole" or "weapons"; nil and why when it can't. The other macro waits for a tap in a fight.
-- used: see equip, for the tap that comes right now.
local why
local function arm(used)
	local main, off = worn(MAIN), worn(OFF)
	local saved, on = ns.char.fishGear, isPole(main)
	local now, pole, back
	why = nil
	if on then
		pole, back = main, saved and weapons(saved.main, saved.off, used)
		if back then now = "weapons" else why = "noWeapons" end
	elseif saved and saved.on then
		-- The game took one hand and refused the other: the next tap is for that one.
		now, pole, back = "weapons", findPole(), weapons(not main and saved.main, not off and saved.off, used)
	else
		pole, back = findPole(), weapons(main, off)
		if not pole then why = "noPole" elseif main and off and not freeSlot() then why = "full" else now = "pole" end
	end
	switch:SetAttribute("now", now)
	switch:SetAttribute("pole", equip(MAIN, pole, used))
	switch:SetAttribute("weapons", back)
	for _, button in ipairs({ switch, yes }) do
		button:SetAttribute("type", now and "macro" or nil)
		button:SetAttribute("macrotext", now and switch:GetAttribute(now) or nil)
	end

	return pole
end

-- What a tap will put on.
local function paint()
	local saved, on = ns.char and ns.char.fishGear, isPole(worn(MAIN))
	local link = saved and (on and (saved.main or saved.off) or saved.on and (not worn(MAIN) and saved.main or saved.off))
	switch.icon:SetTexture(link and C_Item.GetItemIconByID(idOf(link)) or on and WEAPON_ICON or POLE_ICON)
	switch.icon:SetDesaturated(switch:GetAttribute("now") == nil)
end

-- "enter" or "leave" while there is something to ask.
local function question()
	if not ns.Session() then return nil end

	local saved, on = ns.char.fishGear, isPole(worn(MAIN))
	if ns.Fishing() then return not on and findPole() and "enter" or nil end
	return on and saved and saved.on and not saved.keep and "leave" or nil
end

local function place()
	box:SetScale(ns.Dp(1))
	box:ClearAllPoints()
	if ns.Fishing() then box:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, BOX.up + ns.UprightExtra()) else box:SetPoint("CENTER", UIParent, "CENTER", 0, 40) end
end

local function refresh()
	if not ns.char or not (ns.Fishing() or ns.char.fishGear or box:IsShown()) then return end

	arm()
	paint()
	if box:IsShown() and question() ~= box:GetAttribute("kind") then box:Hide() end
end

-- Asked once for each change of the screen, and once after a UI load in landscape: the game may have been closed with the pole on.
local due, entered = not ns.Fishing(), false
local function ask()
	refresh()
	if not (due and entered) then return end

	due = false
	local kind = question()
	if not kind then return end

	local enter = kind == "enter"
	box:SetAttribute("kind", kind)
	box.text:SetText(enter and T.equipAsk or T.backAsk)
	yes:SetText(enter and T.equip or T.back)
	no:SetText(enter and T.later or T.keep)
	arm()
	place()
	box:Show()
	log("asked: " .. kind)
end

local function before()
	if not InCombatLockdown() then arm({}) end
	local now = switch:GetAttribute("now")
	if not now then return Row.Refuse(T[why], why) end

	local main, off = worn(MAIN), worn(OFF)
	if now == "pole" and not isPole(main) then
		ns.char.fishGear = (main or off) and { main = main, off = off } or nil
		log(("pole on, saved main %s, off %s"):format(tostring(idOf(main)), tostring(idOf(off))))
	elseif now == "weapons" then
		log("weapons back")
	end
end

-- Back to names: the next tap may come in a fight.
local function after()
	if not InCombatLockdown() then arm() end
	paint()
end

local SWAPPED = [[
	control:GetFrameRef("box"):Hide()
	local switch = control:GetFrameRef("switch")
	local now = switch:GetAttribute("now")
	if not PlayerInCombat() or not now then return end
	now = now == "pole" and "weapons" or "pole"
	local macro = switch:GetAttribute(now)
	if not macro then return end
	switch:SetAttribute("now", now)
	switch:SetAttribute("macrotext", macro)
]]
for _, button in ipairs({ switch, yes }) do
	button:SetScript("PreClick", before)
	button:HookScript("PostClick", after)
	SecureHandlerWrapScript(button, "OnClick", root, "return nil, true", SWAPPED)
end
SecureHandlerWrapScript(no, "OnClick", root, "return nil, true", [[control:GetFrameRef("box"):Hide()]])
no:HookScript("PostClick", function()
	local saved = ns.char.fishGear
	if saved and not ns.Fishing() then saved.keep = true end
end)

local function later() ns.AfterCombat("fishing:gear", refresh) end
ns.Listen("PLAYER_EQUIPMENT_CHANGED", function(slot)
	if slot ~= MAIN and slot ~= OFF then return end

	settle()
	paint()
	later()
end)
ns.Listen("BAG_UPDATE_DELAYED", function()
	ns.AfterCombat("fishing:bags", function()
		dropGone()
		refresh()
	end)
end)

-- A swap the game refused leaves something saved with the weapons still on.
local function tidy()
	settle()
	local saved = ns.char and ns.char.fishGear
	if saved and not saved.on then forget("the pole never went on") end
end
ns.Listen("FWT_TURN", function()
	due = true
	tidy()
	if ns.char and ns.char.fishGear then ns.char.fishGear.keep = nil end
end)
ns.Listen("PLAYER_ENTERING_WORLD", function()
	entered = true
	tidy()
	ns.AfterCombat("fishing:ask", ask)
end)
for _, event in ipairs({ "FWT_READY", "FWT_SCREEN", "FWT_ENABLED" }) do ns.Listen(event, function() ns.AfterCombat("fishing:ask", ask) end) end
