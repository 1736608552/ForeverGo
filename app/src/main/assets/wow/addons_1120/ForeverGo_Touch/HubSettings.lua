local ns = ForeverGoUI
if not (ns and ns.app) then return end

-- Hub pages Windows/HUD, Feel and App link. Labels and ranges come from ns.OPTION_ROWS (Options.lua). A row greys while any
-- master above it is off: the parent chain of the app's Touch controls screen (AccountSettingsScreens.kt TOUCH_GROUPS).
-- Launch CVar keys are only stored here: the app writes them to Config.wtf before the next launch (Feel.lua), never SetCVar.

local LAUNCH_NOTE = "下次启动游戏时生效"
local APP_NOTE = "在 ForeverGo 应用内设置：设置 > 触控操作"
local WINDOWS = { "winCharacter", "winSpells", "winMap", "winSocial", "winGroup", "winCollections", "winNpc", "winBank", "winMenus", "winOther" }
local LAUNCH = { feelTargeting = true, feelCamera = true, autoLoot = true, castOnDown = true, bigNameplates = true, hideTutorials = true, combinedBags = true }

local PARENT = { oneWindow = "dockLeft", windowScale = "dockLeft", dim = "dockLeft", dimAlpha = "dim", bigClose = "dockLeft", winSideFit = "dockLeft" }
for _, key in ipairs(WINDOWS) do PARENT[key] = "dockLeft" end
for _, key in ipairs({ "hudTracker", "hudMinimap", "hudBuffs", "hudChat", "hudMicroMenu", "hudOneBox" }) do PARENT[key] = "hud" end
PARENT.questBox, PARENT.combinedBags, PARENT.bagScale, PARENT.chatPreviewLines = "hudTracker", "bags", "bags", "chatPreview"

local APP_ROWS = {
	{ "touch", "触控模式" }, { "addonUi", "触控友好的窗口与 HUD" }, { "uiMode", "界面模式" },
	{ "stick", "移动摇杆" }, { "stickAutoRun", "摇杆自动奔跑" }, { "mic", "语音按钮" },
	{ "keyButtons", "跳跃与使用按钮" }, { "modLatch", "Shift、Ctrl、Alt 修饰键按钮" },
	{ "twoFingerTurn", "双指转动视角" }, { "padHandoff", "连接手柄时隐藏触控控件" }, { "haptics", "震动" },
	{ "padKeyboard", "手柄键盘" }, { "padVoice", "手柄语音" },
}

local OPTION = {}
for _, row in ipairs(ns.OPTION_ROWS) do if row.key then OPTION[row.key] = row end end

local function active(key)
	local parent = PARENT[key]

	return not parent or (not not ns.Get(parent) and active(parent))
end

local function add(ui, key)
	local spec = OPTION[key]
	local opts = { desc = LAUNCH[key] and LAUNCH_NOTE or nil, disabled = PARENT[key] and function() return not active(key) and "" or nil end }
	if spec.kind ~= "slider" then return ui.Toggle(key, spec.label, opts) end

	opts.min, opts.max, opts.step = spec.min, spec.max, spec.step
	if key == "windowScale" then
		opts.min, opts.max, opts.step, opts.unit = spec.min * 100, spec.max * 100, spec.step * 100, "%"
		opts.get, opts.set = function() return ns.Get(key) * 100 end, function(v) return ns.Set(key, v / 100) end
	end
	return ui.Stepper(key, spec.label, opts)
end

-- groups: { { title, key, key, ... }, ... }
local function addGroups(ui, groups)
	for _, group in ipairs(groups) do
		ui.Section(group[1])
		for i = 2, _fg_len(group) do add(ui, group[i]) end
	end
end

local function show(v)
	if type(v) == "boolean" then return v and "开" or "关" end

	return tostring(v)
end

local function save()
	if InCombatLockdown() then return ns.Print("脱离战斗后再保存并重载") end

	-- ReloadUI from a hub button is forbidden on this client; the confirm's secure /reload button is not.
	ns.Confirm("重载界面以保存这些设置？", ReloadUI, RELOADUI or "重载界面", CANCEL)
end

ns.Hub.AddPage("windows", { title = "窗口/HUD", icon = "Interface\\AddOns\\ForeverGo\\Art\\tab_windows", order = 50, hint = "修改立即生效；战斗中会等到战斗结束后生效。", build = function(_, ui)
	addGroups(ui, {
		{ "窗口", "dockLeft", "oneWindow", "windowScale", "dim", "dimAlpha", "bigClose", "winSideFit", "itemMenu" },
		{ "哪些窗口停靠在左侧", unpack(WINDOWS) },
		{ "背包", "bags", "bagScale" },
		{ "HUD 布局", "hud", "hudTracker", "questBox", "hudMinimap", "hudBuffs", "hudChat", "hudMicroMenu", "hudHideBars", "hudUnitFrames", "hudOneBox" },
		{ "聊天", "chatPreview", "chatPreviewLines" },
	})
end })

ns.Hub.AddPage("feel", { title = "手感", icon = "Interface\\AddOns\\ForeverGo\\Art\\tab_feel", order = 70, build = function(_, ui)
	addGroups(ui, {
		{ "界面样式", "touchStyle", "padStyle" },
		{ "操作手感", "feelTargeting", "feelCamera", "autoLoot", "castOnDown", "bigNameplates", "hideTutorials", "combinedBags" },
		{ "移动摇杆", "stickLock" },
	})
	ui.Section("主按钮")
	ui.Toggle("questSteps", "主按钮任务步进", { desc = "任务窗口打开时，点主按钮可逐步接取、继续和交付任务" })
	ui.Toggle("blizzInteract", "使用暴雪自带交互（实验性，1.12 不可用）", { desc = "主按钮模拟按下暴雪手柄交互键（仅官方客户端支持）" })
	ui.Section("震动")
	ui.Toggle("haptics", "战斗、低血量与提醒时震动")
end })

ns.Hub.AddPage("app", { title = "应用连接", icon = "Interface\\AddOns\\ForeverGo\\Art\\tab_app", order = 90, hint = "由 ForeverGo 应用同步的参数，请在应用内修改。", build = function(_, ui)
	local app = ns.app
	local screen = type(app.screen) == "table" and app.screen or {}
	ui.Section("会话状态")
	ui.Info("模式", function() return ns.SessionMode and ns.SessionMode() or ns.Session() and "Touch" or "Controller or desktop" end)
	ui.Info("应用设置版本", function() return string.format(("v%s, stamp %s"), tostring(app.v or 3), tostring(app.stamp or 0)) end)
	ui.Info("屏幕参数", function() return string.format(("%sx%s, %s"), tostring(screen.w or "?"), tostring(screen.h or "?"), tostring(screen.density or "?")) end)
	ui.Info("信标数据", function() return ns.BeaconBits and ns.BeaconBits() or "-" end)

	ui.Section("触控控件")
	for _, row in ipairs(APP_ROWS) do local _, row = _, row; ui.Info(row[2], function() return show(ns.Get(row[1])) end, { desc = APP_NOTE }) end

	ui.Section("保存")
	ui.Info("更改状态", function() return ns.IsDirty() and "尚未保存" or "全部已保存" end, { desc = "重载界面或退出游戏时写入磁盘" })
	ui.Button("保存并重载", save, { disabled = function() return not ns.IsDirty() and "" or nil end })
	ui.Button("重新同步应用设置", function() ns.Fire("FWT_ENABLED", ns.Session()) end)
end })
