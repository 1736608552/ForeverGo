local ns = ForeverGoUI
if not (ns and ns.app) then return end

-- The hub's Spellwheel page (design §2.4). Geometry rows go through Wheel.SetGeo: a refusal (the 4 dp gap guard) keeps the
-- value and shows why under the stepper. The hub is closed in combat; a change made from elsewhere then lays out after it.
local Wheel = ns.Wheel
local LIMITS = Wheel.LIMITS
local HINT = "修改立即生效；战斗中的修改会在战斗结束后生效。"
local SYNC_TEXT = "把动作条上的技能复制到技能轮盘？会替换轮盘对应位置的技能，空动作格不会改动。"

local register

-- mul shows a value scaled (the cluster scale as a percent); steps and limits come from Wheel.LIMITS.
local function stepper(ui, key, label, opts, mul)
	mul = mul or 1
	local limit = LIMITS[key]
	opts.min, opts.max, opts.step = limit[1] * mul, limit[2] * mul, limit[3] * mul
	opts.get = function() return Wheel.GetGeo()[key] * mul end
	opts.set = function(v) return Wheel.SetGeo({ [key] = v / mul }) end

	return ui.Stepper(key, label, opts)
end

local function dp(ui, key, label, desc) return stepper(ui, key, label, { unit = " dp", desc = desc }) end

-- Linking or reset changes which rows exist and clears stale refusals, so the page is built again.
local function setLink(on)
	local ok, why = Wheel.SetGeo({ linkSlots = on })
	if not ok then return ns.Print(why) end

	register()
end

-- Combat can start while the dialog is open, so the sync may still refuse.
local function sync()
	local ok, why = Wheel.SyncBars()
	ns.Print(ok and "轮盘已从你的动作条同步" or why)
end

local function onGrid() return ns.GridEdit ~= nil and ns.Grid.On() end

local function switch(ui) ui.Toggle("wheel", "动作条", { desc = "选择技能轮盘或网格布局，也可在快捷菜单中切换。" }) end

-- What the grid shares with the wheel; the rest of this page shapes the wheel only.
local function buildGrid(ui)
	ui.Section("按钮网格")
	switch(ui)
	ui.Button("分配技能", function() ns.Book.Open() end)
	ui.Info("先点一个网格按钮，再点一个技能", nil, { desc = "再次点同一个按钮可取消" })
	ui.Button("编辑模式", function() ns.EditMode.Enter() end)
	ui.Toggle("wheelHoldMove", "长按移动技能", { desc = "长按显示提示后拖动；关闭此项可直接上下拖动。" })
	ui.Toggle("lockButtons", "锁定技能与快捷按钮", { desc = "即使长按也不能移动动作；按住 Shift 可临时覆盖锁定。" })
end

local function build(_, ui)
	if onGrid() then return buildGrid(ui) end

	ui.Section("技能轮盘")
	switch(ui)
	ui.Button("分配技能", function() ns.Book.Open() end, { parent = "wheel" })
	ui.Info("先点一个轮盘槽位，再点一个技能", nil, { desc = "再次点同一个槽位可取消" })
	ui.Button("撤销上一次轮盘修改", function() Wheel.Undo() ns.Hub.Refresh() end,
		{ disabled = function() if not Wheel.CanUndo() then return "" end end })
	stepper(ui, "scale", "轮盘整组缩放", { unit = "%", fmt = "%.0f" }, 100)
	ui.Button("从动作条同步", function() ns.Confirm(SYNC_TEXT, sync, "同步", CANCEL) end)

	ui.Section("按钮")
	stepper(ui, "mainSize", "主按钮大小", { unit = " dp" })
	ui.Toggle("linkSlots", "内外两排按钮同样大小", { get = function() return Wheel.GetGeo().linkSlots end, set = setLink })
	if Wheel.GetGeo().linkSlots then
		dp(ui, "innerSlot", "技能按钮大小")
	else
		dp(ui, "innerSlot", "内排按钮大小")
		dp(ui, "outerSlot", "外排按钮大小")
	end
	stepper(ui, "innerN", "内排按钮数量", {})
	stepper(ui, "outerN", "外排按钮数量", { desc = "设为 0 可关闭这一排" })
	ui.Toggle("wheelHoldMove", "长按移动轮盘技能", { desc = "长按显示提示后拖动；关闭此项可直接向外拖动。" })
	ui.Toggle("lockButtons", "Lock wheel and quick buttons", { desc = "即使长按也不能移动动作；按住 Shift 可临时覆盖锁定。" })

	ui.Section("按钮形状")
	dp(ui, "innerGap", "主按钮到内排间距", "间距（边缘到边缘）")
	dp(ui, "rowGap", "排与排之间距", "间距（边缘到边缘）")
	stepper(ui, "arcStart", "圆弧起始角", { unit = "°" })
	stepper(ui, "arcSpan", "圆弧跨度", { unit = "°" })
	stepper(ui, "pages", "轮盘页数", { desc = "滑动轮盘切换页数" })

	ui.Section("显示")
	ui.Toggle("wheelFold", "无目标时隐藏内排")
	ui.Toggle("wheelRow3Hide", "无目标时隐藏外排")
	ui.Toggle("wheelEmptyFade", "淡淡显示空槽位")
	ui.Toggle("wheelShadow", "背景阴影", { desc = "在明亮地面上让按钮更清晰" })

	ui.Button("重置轮盘", function()
		Wheel.ResetGeo()
		register()
	end)
end

local SPEC = { title = "技能轮盘", icon = "Interface\\AddOns\\ForeverGo\\Art\\tab_wheel", order = 20, hint = HINT, build = build }
register = function()
	SPEC.title = onGrid() and "按钮网格" or "技能轮盘"
	ns.Hub.AddPage("wheel", SPEC)
end
register()

local was = false
ns.Listen("FWT_GRID", function()
	if onGrid() == was then return end

	was = onGrid()
	register()
end)
