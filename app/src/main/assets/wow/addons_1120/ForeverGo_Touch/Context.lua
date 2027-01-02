local ns = ForeverGoUI
if not (ns and ns.app) then return end
-- The Spellwheel's main button icon, as the crossbar's X / Square button picks it (Blizzard_GamepadActionBars
-- MainActionBarFrame.lua interactActions / ResolveNonBindableInteract / UpdateInteractIcons / RefreshAttackFlash): the first
-- row that holds wins. Only the icon, the red attack flash and the kind change here (textures, so in combat too); the tap
-- stays the main button's secure macro, and an interact is the Android Use key on INTERACTTARGET (Beacon bit 19).
local Context = {}
ns.Context = Context

local AUTO_ATTACK, AUTO_SHOT = 6603, 75
local CURSOR = [[Interface\Cursor\]]
local PET_GOTO = [[Interface\Icons\Ability_Hunter_Pet_Goto]]

-- v: plain booleans from Context.Read. cursor rows show the "Unable" art out of interact range; cursorUnit rows try the
-- unit's own cursor art first. Native rows 6-10 (attackable target, mouseover, soft enemy, other target, none) differ only in
-- their action, which is our macro; all show the attack icon.
Context.ROWS = {
	{ kind = "petmove", icon = PET_GOTO, when = function(v) return v.petMove end },
	{ kind = "interact", cursor = "LootAll", range = "softInRange", when = function(v) return v.soft and v.softInRange and v.softLoot end },
	{ kind = "interact", cursor = "Interact", range = "softInRange", cursorUnit = "softinteract", when = function(v) return v.soft and v.softInRange end },
	{ kind = "interact", cursor = "LootAll", range = "targetInRange", when = function(v) return v.target and v.targetLoot end },
	{ kind = "interact", cursor = "Interact", range = "targetInRange", cursorUnit = "target", when = function(v) return v.target and v.targetInteract end },
	{ kind = "attack" },
}

-- { kind, icon, cursorUnit }.
function Context.Resolve(v)
	for _, row in ipairs(Context.ROWS) do
		if not row.when or row.when(v) then
			local icon = row.cursor and CURSOR .. (v[row.range] and "" or "Unable") .. row.cursor or row.icon or v.attackIcon
			return { kind = row.kind, icon = icon, cursorUnit = row.cursorUnit }
		end
	end
end

-- In combat these can answer secret values or refuse an addon: either reads as false, so the list falls to the attack icon.
local function read(fn, ...)
	if not fn then return false end

	local ok, v = pcall(fn, unpack(arg or {}))
	if not ok or ns.Slot.Secret(v) then return false end

	return v
end

local function autoShot() return not not read(C_Spell.IsAutoRepeatSpell, AUTO_SHOT) end

function Context.Read()
	return {
		petMove = read(C_PetInfo and C_PetInfo.IsPetOrderMoveToPending),
		soft = read(UnitExists, "softinteract") or read(UnitIsGameObject, "softinteract"),
		softLoot = read(UnitHasLootInteraction, "softinteract"),
		softInRange = read(UnitIsInInteractRange, "softinteract"),
		target = read(UnitExists, "target"),
		targetLoot = read(UnitHasLootInteraction, "target"),
		targetInteract = read(UnitIsInteractable, "target"),
		targetInRange = read(UnitIsInInteractRange, "target"),
		attackIcon = (GetInventoryItemTexture and (GetInventoryItemTexture("player", autoShot() and 18 or 16) or GetInventoryItemTexture("player", 18))) or C_Spell.GetSpellTexture(autoShot() and AUTO_SHOT or AUTO_ATTACK) or [[Interface\Icons\Ability_SteelMelee]],
	}
end

-- Quest steps (Touchbars questAction / questStep, SPTouchBars.lua L560-616; MIT, Straw Dynamics / rollarz). With QuestFrame or
-- GossipFrame open, out of combat and with questSteps on, each tap does one step, read from the open UI at the press: the
-- next quest (available ones, then completed turn-ins, each in display order), then Accept, Continue and Turn in. Events
-- only repaint; nothing is opened, accepted or turned in without a tap. Several rewards wait for the player's pick. Quests
-- accepted or turned in with this NPC are skipped, so a repeatable offered again does not loop. Blizzard frames are only
-- read; their buttons get an insecure :Click() from our own button's PostClick.
local AVAILABLE, ACTIVE = [[Interface\GossipFrame\AvailableQuestIcon]], [[Interface\GossipFrame\ActiveQuestIcon]]
local CAPTION = { quest = "Quest", accept = ACCEPT or "Accept", continue = CONTINUE or "Continue", turnIn = "Turn in", reward = "Reward", wait = "Wait" }
local handled, npc, lastPickedKey, lastPickedAt = {}, nil, nil, 0

local function shown(frame) return frame and frame:IsShown() end

local function ready(button) return shown(button) and button:IsEnabled() end

local function step(caption, icon, extra)
	local s = extra or {}
	s.caption, s.icon = CAPTION[caption], icon

	return s
end

local function syncNpc()
	local guid = read(UnitGUID, "npc") or read(UnitGUID, "questnpc")
	if not guid and UnitName then
		local ok, un = pcall(UnitName, "npc")
		if ok and un then guid = "name:" .. tostring(un) end
	end
	if guid and guid ~= npc then handled, npc = {}, guid end
end

local function questFrameStep()
	if QuestFrame.dialog and shown(QuestFrame.dialog) then return step("wait", ACTIVE) end
	if shown(QuestFrameDetailPanel) then return step("accept", AVAILABLE, { button = QuestFrameAcceptButton }) end
	if shown(QuestFrameProgressPanel) then return step("continue", ACTIVE, { button = QuestFrameCompleteButton }) end
	if shown(QuestFrameRewardPanel) then
		local choices, choice = GetNumQuestChoices(), QuestInfoFrame and QuestInfoFrame.itemChoice or 0
		if choices > 1 and not (choice >= 1 and choice <= choices) then return step("reward", ACTIVE, { pick = true }) end

		return step("turnIn", ACTIVE, { button = QuestFrameCompleteQuestButton })
	end
	if not shown(QuestFrameGreetingPanel) then return step("wait", ACTIVE) end

	for i = 1, GetNumAvailableQuests() do
		-- WoW 1.12.1 uses GetAvailableTitle(index) (no questID return); deduplicate by title.
		local title
		if GetAvailableTitle then title = GetAvailableTitle(i)
		elseif GetAvailableQuestInfo then title = GetAvailableQuestInfo(i) end
		local key = title or i
		if not handled[key] then return step("quest", AVAILABLE, { select = SelectAvailableQuest, value = i, titleKey = key }) end
	end
	for i = 1, GetNumActiveQuests() do
		local title, complete = GetActiveTitle(i)
		local aid = (GetActiveQuestID and GetActiveQuestID(i)) or nil
		local key = (aid and aid ~= 0 and aid) or title or i
		if complete and handled[key] ~= "turned" and handled[title or i] ~= "turned" then
			return step("quest", ACTIVE, { select = SelectActiveQuest, value = i, titleKey = title or key })
		end
	end
end

local function gossipStep()
	for _, quest in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
		local key = quest.title or quest.questID
		if not handled[key] and not handled[quest.questID] then
			return step("quest", AVAILABLE, { select = C_GossipInfo.SelectAvailableQuest, value = quest.index or quest.questID, titleKey = key })
		end
	end
	for _, quest in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
		local key = quest.title or quest.questID
		if quest.isComplete and handled[key] ~= "turned" and handled[quest.questID] ~= "turned" then
			return step("quest", ACTIVE, { select = C_GossipInfo.SelectActiveQuest, value = quest.index or quest.questID, titleKey = key })
		end
	end
end

-- The next step, or nil: no quest UI, in combat, the toggle off, or a gossip with nothing quest-related left (shops, travel).
function Context.QuestStep()
	if InCombatLockdown() or not ns.Get("questSteps") then return end

	local quest = shown(QuestFrame)
	if not quest and not shown(GossipFrame) then return end

	syncNpc()
	local ok, s = pcall(quest and questFrameStep or gossipStep)

	return ok and s or nil
end

local kind, attacking = "attack", false

function Context.Kind() return kind end

local caption, blizzard = nil, false

local function paintCaption(text)
	local main = ns.Wheel.main
	if not (caption or text) or not main.CreateFontString then return end

	if not caption then
		caption = main:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		caption:SetPoint("TOP", main, "BOTTOM", 0, -2)
	end
	caption:SetText(text or "")
end

local paint, polling = nil, false

local function poll()
	polling = false
	paint()
end

local lastPaintKey = nil
function paint()
	local main = ns.Wheel.main
	local quest = Context.QuestStep()
	local line = not quest and ns.FishingLine and ns.FishingLine()
	-- Picking a reward fires no event: look again until the pick is made or the frame closes.
	if quest and quest.pick and not polling then
		polling = true
		C_Timer.After(0.5, poll)
	end
	local row = quest and { kind = "quest", icon = quest.icon } or line and { kind = "fishing", icon = line.icon } or Context.Resolve(Context.Read())
	-- With Blizzard's interact behind the button, the app must not lay the Interact key over it (Beacon bit 19 is "interact").
	if blizzard and row.kind == "interact" then row.kind = "blizzard" end
	local captionText = quest and quest.caption or line and line.caption
	local unitName = ""
	if row.cursorUnit and UnitName then
		local okn, un = pcall(UnitName, "target")
		if okn then unitName = tostring(un or "") end
	end
	local key = tostring(row.kind) .. "\n" .. tostring(row.icon) .. "\n" .. tostring(row.cursorUnit or "") .. "\n" .. tostring(captionText or "") .. "\n" .. unitName
	if key ~= lastPaintKey then
		lastPaintKey = key
		paintCaption(captionText)
		local ok, set = false, false
		if row.cursorUnit and SetUnitCursorTexture then ok, set = pcall(SetUnitCursorTexture, main.icon, row.cursorUnit, nil, nil, false) end
		if not (ok and set == true) then
			if _fg_set_round_icon then _fg_set_round_icon(main.icon, row.icon) else main.icon:SetTexture(row.icon) end
		end
	end
	ns.Slot.Flash(main, attacking or autoShot())
	if row.kind == kind then return end

	kind = row.kind
	ns.Fire("FWT_CONTEXT", kind)
end
Context.Paint = paint

-- The unit's cursor art exists a frame after these, as native's UpdateInteractIconsNextFrame.
local function paintNext() C_Timer.After(0, paint) end

for _, event in ipairs({ "PLAYER_SOFT_INTERACT_CHANGED", "PLAYER_SOFT_ENEMY_CHANGED", "PLAYER_TARGET_CHANGED", "PLAYER_EQUIPMENT_CHANGED" }) do ns.Listen(event, paintNext) end
for _, event in ipairs({ "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL", "PET_ORDER_MOVE_TO_PENDING_CHANGED" }) do ns.Listen(event, paint) end
ns.Listen("PLAYER_ENTER_COMBAT", function() attacking = true; paint() end)
ns.Listen("PLAYER_LEAVE_COMBAT", function() attacking = false; paint() end)
ns.Listen("UNIT_INVENTORY_CHANGED", function(unit) if unit == "player" then paintNext() end end)

-- 1.12.1 fires no event when a corpse or an NPC comes into reach: sample the Context state while the wheel is up.
do
	local contextPoller = CreateFrame("Frame")
	local contextElapsed = 0
	contextPoller:SetScript("OnUpdate", function(_, elapsed)
		contextElapsed = contextElapsed + (elapsed or 0)
		if contextElapsed < 0.2 then return end
		contextElapsed = 0
		local w = ns.Wheel
		if w and w.main and w.main.IsShown and w.main:IsShown() then paint() end
	end)
end

-- ResyncAttackState.
local function resync()
	attacking = not not read(C_Spell.IsCurrentSpell, AUTO_ATTACK)
	paint()
end
ns.Listen("PLAYER_ENTERING_WORLD", resync)
ns.Listen("FWT_READY", resync)

-- Native event order settles a frame later, as Touchbars' next-frame sampling.
for _, event in ipairs({ "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_FINISHED", "GOSSIP_SHOW", "GOSSIP_CLOSED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
	ns.Listen(event, paintNext)
end
-- Arg order differs between clients: (questID) or (logIndex, questID).
ns.Listen("QUEST_ACCEPTED", function(a, b)
	if lastPickedKey and ((GetTime and GetTime() or 0) - lastPickedAt) < 60 then handled[lastPickedKey] = "accepted" end
	if type(a) == "string" then handled[a] = "accepted" end
	if type(b) == "string" or type(b) == "number" then handled[b] = "accepted" end
	paintNext()
end)
ns.Listen("QUEST_TURNED_IN", function(a, b)
	if lastPickedKey and ((GetTime and GetTime() or 0) - lastPickedAt) < 60 then handled[lastPickedKey] = "turned" end
	if type(a) == "string" or type(a) == "number" then handled[a] = "turned" end
	if type(b) == "string" or type(b) == "number" then handled[b] = "turned" end
	paintNext()
end)
ns.Listen("FWT_SETTING", function(key) if key == "questSteps" then paint() end end)

-- The tap: the main button's macro is cleared for this click only (out of combat), so a step never also attacks or targets.
local main, cleared, prior = ns.Wheel.main, false, nil
local function syncAutoLootCVar()
	if not SetCVar then return end
	local on = ns.Get("autoLoot")
	if on == nil then on = true end
	pcall(SetCVar, "autoLootDefault", on and "1" or "0")
end
ns.Listen("FWT_SETTING", function(key) if key == "autoLoot" then syncAutoLootCVar() end end)
ns.Listen("FWT_READY", syncAutoLootCVar)
syncAutoLootCVar()
if main.HookScript then
	main:HookScript("PreClick", function(self)
		if InCombatLockdown() then return end
		-- For interact as well as quest steps: clear the attack/target macro so tapping the Loot/Interact icon never swings
		-- the weapon or re-targets an enemy underneath the cursor.
		if not (Context.QuestStep() or kind == "interact") then return end

		cleared, prior = true, self:GetAttribute("type")
		self:SetAttribute("type", nil)
	end)
	main:HookScript("PostClick", function(self, mouse, down)
		if not cleared then return end

		cleared = false
		if not InCombatLockdown() then self:SetAttribute("type", prior) end
		if down or (mouse and mouse ~= "LeftButton") then return end

		if kind == "interact" and not Context.QuestStep() then
			if _fg_performInteract then _fg_performInteract() end
			paintNext()
			return
		end

		local s = Context.QuestStep()
		if not s then return end

		if s.select then
			if s.titleKey then lastPickedKey, lastPickedAt = s.titleKey, (GetTime and GetTime() or 0) end
			s.select(s.value)
		elseif ready(s.button) then
			local okc = s.button.Click and pcall(s.button.Click, s.button, "LeftButton")
			if not okc then
				local fn = s.button.__fg_scripts and s.button.__fg_scripts["OnClick"]
				if fn then pcall(fn, s.button, "LeftButton") end
			end
		elseif s.pick then ns.Print("Choose a reward, then tap again to turn the quest in.") end
		paintNext()
	end)
end

-- Experimental (blizzInteract): the tap clicks Blizzard's gamepad Interact button (Blizzard_GamepadActionBars
-- SetupNonBindableInteract: topBar.Right.ActionButton1, named ...TopBarActionButton5) from the main button's secure macro, so
-- its InteractUnit / AttackTarget run untainted. "*macrotext1" outranks the "macrotext" Wheel's ctx snippet writes, so Wheel.lua
-- stays as it is; the Context icon stays ours. A mouse or touch click acts only on release (SecureActionButton_OnClick), so
-- press and release both go in that one macro: Blizzard's hold click handler reads it as a tap (its 0.5 s hold-to-loot is lost).
local BLIZZARD_ADDON, BLIZZARD_BUTTON = "Blizzard_GamepadActionBars", "GamepadMainActionBarFramePageUnitTopCenteredAnchorTopBarActionButton5"
Context.BLIZZARD_MACRO = string.format(("/click %s LeftButton 1\n/click %s LeftButton 0"), BLIZZARD_BUTTON, BLIZZARD_BUTTON)

local function applyBlizzard()
	if not main.SetAttribute then return end
	if InCombatLockdown() then return ns.AfterCombat("context:blizzard", applyBlizzard) end

	local on = not not ns.Get("blizzInteract")
	local addons = C_AddOns
	if on and addons and not addons.IsAddOnLoaded(BLIZZARD_ADDON) then pcall(addons.LoadAddOn, BLIZZARD_ADDON) end
	local ready = on and _G[BLIZZARD_BUTTON] ~= nil
	if on and not ready then ns.Print("Blizzard interact is not available on this client; the ForeverGo button stays as it is.") end
	blizzard = ready
	main:SetAttribute("*macrotext1", ready and Context.BLIZZARD_MACRO or nil)
	paint()
end

ns.Listen("FWT_READY", function() if ns.Get("blizzInteract") then applyBlizzard() end end)
ns.Listen("FWT_SETTING", function(key) if key == "blizzInteract" then applyBlizzard() end end)
