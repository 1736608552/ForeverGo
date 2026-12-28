local ns = ForeverGoUI
if not (ns and ns.app and ns.app.fishing) then return end
-- The fishing screen's own small buttons, one row over the stick: the switch (Gear.lua), the lure (Lure.lua) and throw again (Again.lua).
-- They stand in line with the stances and custom buttons, which start right of them (ForeverGo_Touch/Fishing.lua rows). Only upright, never
-- movable, nothing about their place is saved. In a fight they stay as they are; the way back to landscape hides them at once.
-- WIDEST: dp from the row to the spell's name, which hangs under the cast bar.
local COUNT, FISHING, WIDEST = 3, 7620, 32
local U, Slot = ns.FISHING_DP, ns.Slot

local root = CreateFrame("Frame", "ForeverGoFishingRow", UIParent, "SecureHandlerBaseTemplate")
root:SetAllPoints(UIParent)
-- Under every window of the game.
root:SetFrameStrata("LOW")
root:Hide()
local Row = { root = root, buttons = {} }
ns.FishRow = Row

-- As large as the custom buttons beside them.
local function size() return math.min(ns.Buttons.QuickGrid().slot, WIDEST) end
-- dp the row takes from the others', with the space to them.
function ns.FishingRowWidth() return COUNT * (size() + U.gap) + U.gap end

-- As in Spellbook.lua: the client reports one of these locales.
local STRINGS = {
	enUS = { equipAsk = "Equip fishing pole?", equip = "Equip", later = "Not now", backAsk = "Back to your weapons?", back = "Switch", keep = "Keep pole",
		noPole = "No fishing pole", full = "Bags are full", noWeapons = "No weapons to switch to", noLure = "No lures", counts = "%d caught · %d got away" },
	deDE = { equipAsk = "Angel anlegen?", equip = "Anlegen", later = "Nicht jetzt", backAsk = "Zurück zu deinen Waffen?", back = "Wechseln", keep = "Angel behalten",
		noPole = "Keine Angel", full = "Taschen sind voll", noWeapons = "Keine Waffen zum Wechseln", noLure = "Keine Köder", counts = "%d gefangen · %d entwischt" },
	frFR = { equipAsk = "Équiper la canne à pêche ?", equip = "Équiper", later = "Pas maintenant", backAsk = "Reprendre vos armes ?", back = "Changer", keep = "Garder la canne",
		noPole = "Pas de canne à pêche", full = "Les sacs sont pleins", noWeapons = "Aucune arme à reprendre", noLure = "Pas d'appât", counts = "%d pris · %d échappés" },
	esES = { equipAsk = "¿Equipar la caña de pescar?", equip = "Equipar", later = "Ahora no", backAsk = "¿Volver a tus armas?", back = "Cambiar", keep = "Seguir con la caña",
		noPole = "No hay caña de pescar", full = "Las bolsas están llenas", noWeapons = "No hay armas que recuperar", noLure = "No hay cebos", counts = "%d capturados · %d escapados" },
	itIT = { equipAsk = "Equipaggiare la canna da pesca?", equip = "Equipaggia", later = "Non ora", backAsk = "Tornare alle tue armi?", back = "Cambia", keep = "Tieni la canna",
		noPole = "Nessuna canna da pesca", full = "Le borse sono piene", noWeapons = "Nessuna arma da riprendere", noLure = "Nessuna esca", counts = "%d presi · %d scappati" },
	ptBR = { equipAsk = "Equipar a vara de pesca?", equip = "Equipar", later = "Agora não", backAsk = "Voltar às suas armas?", back = "Trocar", keep = "Manter a vara",
		noPole = "Sem vara de pesca", full = "As bolsas estão cheias", noWeapons = "Nenhuma arma para trocar", noLure = "Sem iscas", counts = "%d pescados · %d escaparam" },
	ruRU = { equipAsk = "Взять удочку?", equip = "Взять", later = "Не сейчас", backAsk = "Вернуть оружие?", back = "Сменить", keep = "Оставить удочку",
		noPole = "Нет удочки", full = "Сумки заполнены", noWeapons = "Нет оружия для смены", noLure = "Нет наживки", counts = "поймано %d · сорвалось %d" },
	koKR = { equipAsk = "낚싯대를 착용할까요?", equip = "착용", later = "나중에", backAsk = "무기로 다시 바꿀까요?", back = "바꾸기", keep = "낚싯대 유지",
		noPole = "낚싯대가 없습니다", full = "가방이 가득 찼습니다", noWeapons = "바꿀 무기가 없습니다", noLure = "미끼가 없습니다", counts = "잡음 %d · 놓침 %d" },
	zhCN = { equipAsk = "装备鱼竿？", equip = "装备", later = "暂不", backAsk = "换回武器？", back = "更换", keep = "保留鱼竿",
		noPole = "没有鱼竿", full = "背包已满", noWeapons = "没有可换回的武器", noLure = "没有鱼饵", counts = "钓到 %d · 逃脱 %d" },
	zhTW = { equipAsk = "裝備魚竿？", equip = "裝備", later = "暫不", backAsk = "換回武器？", back = "更換", keep = "保留魚竿",
		noPole = "沒有魚竿", full = "背包已滿", noWeapons = "沒有可換回的武器", noLure = "沒有魚餌", counts = "釣到 %d · 逃脫 %d" },
}
local ALIASES = { enGB = "enUS", esMX = "esES" }
local code = GetLocale and GetLocale() or "enUS"
Row.STRINGS, Row.T = STRINGS, STRINGS[ALIASES[code] or code] or STRINGS.enUS

-- Fishing lines are private: only in the saved copy of the log. Items by their number.
function Row.Log(text) if ns.debugOn then ns.Debug("fishing", text, "I", true) end end
function Row.Refuse(text, why)
	Row.Log("refused: " .. why)
	UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1)
end

-- By name, which casts the highest rank the player has; nil without the profession.
function Row.Spell() return GetProfessions and select(4, GetProfessions()) and C_Spell.GetSpellName(FISHING) or nil end

-- Button i of the row, acting once, on the release.
function Row.Button(name, i)
	local button = CreateFrame("Button", name, root, "SecureActionButtonTemplate")
	button.icon = Slot.Skin(button).icon
	ns.Slotless.Release(button)
	Row.buttons[i] = button

	return button
end

local function sync()
	local slot = size()
	for i, button in pairs(Row.buttons) do
		button:SetSize(ns.Dp(slot), ns.Dp(slot))
		Slot.Size(button, ns.Dp(slot))
		button:ClearAllPoints()
		button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", ns.Dp(U.latch + (i - 1) * (slot + U.gap)), ns.Dp(U.row))
	end
	root:SetShown(ns.Fishing() and ns.Session())
end
for _, event in ipairs({ "FWT_READY", "FWT_SCREEN", "FWT_ENABLED", "FWT_QUICK", "PLAYER_ENTERING_WORLD" }) do
	ns.Listen(event, function() ns.AfterCombat("fishing:row", sync) end)
end
-- Behind an open window as faint as the rest of the HUD (Windows.lua).
ns.Listen("FWT_SHEET", function(open)
	local alpha = open and ns.SHEET_ALPHA or 1
	root:SetAlpha(alpha)
	ns.FishRow.Info:SetAlpha(alpha)
end)
-- The app's key for a new shape of the screen, before what Fishing.lua does with it.
SecureHandlerWrapScript(_G.ForeverGoFishingSwap, "OnClick", root, [[
	if button == "FISH_OFF" then control:Hide() end
	local box = control:GetFrameRef("box")
	if box and box:GetAttribute("kind") ~= (button == "FISH_ON" and "enter" or "leave") then box:Hide() end
]])
