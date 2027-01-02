local ns = ForeverGoUI
if not (ns and ns.app) then return end

-- The hub's Buttons page (design §2.4): every button by cluster (Spellwheel cluster, quick buttons, pet ring). Tapping one opens
-- its card at the top: size (its element scale), visible, and what it does. Quick buttons change their action and can be removed;
-- Bags and the target buttons can run a spell or macro instead of their own (Buttons.SetButtonAction). The app's keys are moved
-- and sized in Edit Mode, the quick button grid on the Layout page. The hub is closed in combat; every change lands out of combat.
local Buttons = ns.Buttons
local HINT = "点按一个按钮来修改它。"
local DOES = {
	menu = "打开菜单", stance = "姿态与形态", totems = "你的图腾，长按可更换。", pet = "宠物技能与动作",
	["key:JUMP"] = "跳跃", ["key:MIC"] = "语音聊天",
}

local selected, register

local function cluster(id, def)
	if ns.Fixed(def) then return nil end
	if id == "pet" then return "pet" end
	if string.match(id, "^quick:") then return "quick" end
	if def.link == "wheel" or string.match(id, "^key:") then return "wheel" end
end

local function defOf(id)
	for _, def in ipairs(ns.Elements()) do if def.id == id then return def end end
end

local function select(id)
	selected = id
	register()
end

local function quickCount() return ns.char and ns.char.quick.n or 0 end

local function actionName(entry)
	if not entry then return "空" end

	local kind, id = entry.kind, entry.id
	if kind == "spell" then return entry.name or "Spell" end
	if kind == "item" then return GetItemInfo and GetItemInfo(id) or "物品" end

	return entry.name or tostring(id)
end

-- Our spellbook as a picker: a tap there runs apply(item) and comes back here.
local function pick(def, apply)
	ns.Actions.Pick(def.name, function(item)
		apply(item)
		ns.Hub.Open("buttons")
	end)
	ns.Book.Open()
end

local function placeQuick(i) return function(item) Buttons.SetQuick(i, ns.Slotless.FromBook(item)) end end

local function setPlace(id, key, value)
	local place = ns.Place(id)
	place[key] = value
	ns.SetPlace(id, place)
end

local function onGrid() return ns.GridEdit ~= nil and ns.Grid.On() end

local function card(ui, def)
	local id = def.id
	ui.Section(def.name)
	if string.match(id, "^key:") then
		ui.Info("功能", function() return DOES[id] or "" end, { desc = "应用按键：在布局页移动和调整大小" })
		return ui.Button("关闭", function() select(nil) end)
	end

	if not (onGrid() and ns.Grid.Has(id)) then
		ui.Stepper("button:scale", "大小", {
			min = def.minScale * 100, max = def.maxScale * 100, step = 5, unit = "%", fmt = "%.0f",
			get = function() return (ns.Place(id).scale or 1) * 100 end, set = function(v) setPlace(id, "scale", v / 100) end,
		})
		ui.Toggle("button:visible", "显示/隐藏", {
			get = function() return ns.Place(id).visible ~= false end, set = function(v) setPlace(id, "visible", v) end,
			disabled = id == "menu" and function() return "打开此菜单的方式" end or nil,
		})
	end

	local i = tonumber(string.match(id, "^quick:(%d+)$"))
	if i then
		ui.Info("动作", function() return actionName(Buttons.QuickEntry(i)) end)
		ui.Button("修改动作", function() pick(def, placeQuick(i)) end)
		ui.Button("移除按钮", function()
			if ns.RemoveQuick(i) then select(nil) end
		end)
	elseif Buttons.Customizable(id) then
		ui.Info("动作", function()
			local cfg = Buttons.ButtonAction(id)
			return cfg and cfg.name or "独立配置"
		end)
		ui.Button("选择法术或宏", function()
			pick(def, function(item)
				local cfg = ns.Actions.Describe(item)
				if cfg then Buttons.SetButtonAction(id, cfg) end
			end)
		end)
		ui.Button("使用它自身的动作", function() Buttons.SetButtonAction(id, nil) end, { disabled = function() return not Buttons.ButtonAction(id) and "" or nil end })
	else
		ui.Info("功能", function() return DOES[id] or "" end)
	end
	ui.Button("关闭", function() select(nil) end)
end

local function list(ui, kind)
	for _, def in ipairs(ns.Elements()) do local _, def = _, def;
		local id = def.id
		if cluster(id, def) == kind then ui.Button(def.name, function() select(id) end) end
	end
end

local function buildPet(ui)
	ui.Section("宠物")
	ui.Toggle("petCluster", "宠物环")
	list(ui, "pet")
end

local function build(_, ui)
	local def = selected and defOf(selected)
	local kind = def and cluster(selected, def)
	if kind and not (onGrid() and kind == "quick") then card(ui, def) end

	ui.Section(onGrid() and "按钮" or "技能轮盘区域")
	list(ui, "wheel")
	if onGrid() then
		ui.Info("", nil, { desc = "技能与快捷按钮的添加、缩放和移除在编辑模式中完成。" })
		return buildPet(ui)
	end

	ui.Section("快捷按钮")
	ui.Toggle("quickButtons", "快捷按钮")
	ui.Stepper("quickCount", "数量", {
		min = 0, max = Buttons.MAX_QUICK, parent = "quickButtons", get = quickCount,
		set = function(v)
			local ok = v > quickCount() and ns.AddQuick() or v < quickCount() and ns.RemoveQuick(quickCount())
			if not ok then return false, "暂不" end

			register()
		end,
	})
	list(ui, "quick")
	buildPet(ui)
end

local SPEC = { title = "按钮", icon = "Interface\\AddOns\\ForeverGo\\Art\\tab_buttons", order = 30, hint = HINT, build = build }
register = function() ns.Hub.AddPage("buttons", SPEC) end
register()

local was = false
ns.Listen("FWT_GRID", function()
	if onGrid() == was then return end

	was = onGrid()
	register()
end)
