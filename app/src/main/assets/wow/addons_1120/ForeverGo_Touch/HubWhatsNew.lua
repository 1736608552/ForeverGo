local ns = ForeverGoUI
if not (ns and ns.app) then return end

-- The hub's What's new page: one section per version, newest first, one bullet per line. The newest version counts as
-- seen once the page is opened (ns.db.whatsNewSeen); until then spec.badge() is true for the tab's "new" marker. A version
-- with no items is never new.
local NEWS = {
	{ version = "0.7.0", date = "2026-12-30", items = {
		"钓鱼模式：单手竖屏游玩，主按钮变为抛竿/收竿，并附带鱼饵、食物和钓鱼装备按钮。在应用「设置 > 操作 > 额外模式」中开启。",
		"虚拟手柄：上方为游戏画面，下方为屏幕手柄，同样在上方位置开启。",
		"任务追踪框现在可以像其它框体一样在编辑模式中移动。",
		"小队、团队和任务可各自独立成框：在「窗口/HUD」页关闭「小队、团队和任务合并在一个框内」。",
		"幽魂之狼及被天赋改变的法术现在可以从自定义按钮正常施放。",
		"按钮会跟随技能自动升到新等级；若不再拥有该技能、物品或宏，会用红色文字提示。",
		"身上佩戴的饰品现在可以放到按钮上。",
		"自定义齿轮菜单顺序：长按某个菜单项后拖动即可排序。",
		"萨满：图腾拥有独立栏位，长按图腾可更换其它图腾。",
	} },
	{ version = "0.6.0", date = "2026-12-26", items = {
		"网格布局：把每个按钮放到拇指最容易点到的位置。在布局页或编辑模式选择「网格」，原轮盘布局不受影响。",
		"网格最多支持 4 页技能；开启按钮「跨页固定」可让它在每一页保持同一个技能。",
		"想用游戏原生动作条：在技能轮盘页或快捷菜单中关闭「动作条」。",
		"一键打开应用快捷菜单：「快捷选项」就在右侧齿轮菜单列中。",
		"自定义键盘与快捷菜单打开方式：双指、三指或四指点击或按键触发，在应用「设置 > 操作 > 手势」中选择。",
		"编辑模式的轮盘与网格共用一条工具栏，撤销、取消和保存位置固定不变。",
		"圆形或方形按钮：在编辑模式中选择形状。",
		"在合并背包窗口中切换背包：点窗口左上角的小背包图标显示各背包格。",
	} },
	{ version = "0.5.5", date = "2026-12-23", items = {
		"拉近镜头与拉远镜头：法术书「Go 动作」下新增两个镜头按钮。",
	} },
	{ version = "0.5.4", date = "2026-12-22", items = {
		"在手机上游玩不再改动电脑上的游戏设置选项。",
	} },
	{ version = "0.5.3", date = "2026-12-21", items = {
		"长按菜单按钮可打开游戏菜单，「游戏菜单」动作现已生效。",
		"附魔、分解、磨刀石和毒药会同时打开背包与角色面板。",
		"从轮盘点附魔会同时打开旁边的背包。",
		"快捷按钮需长按后才能移动。",
		"返回键可关闭 ForeverGo 法术书。",
		"游戏窗口与设置或法术书重叠时，游戏窗口显示在最前。",
		"宠物框体现在保持在玩家框体下方。",
	} },
	{ version = "0.5.2", date = "2026-12-20", items = {
		"窗口：邮箱、商人、好友和拍卖行底部的标签页现在能完整放进屏幕内。",
		"为装备方案或银行标签选图标时：确定与取消按钮保持在屏幕内。",
		"窗口现在会打开在 Shift、Ctrl、Alt 按键右侧。",
		"窗口缩放现已生效（70%–100%），100% 为适配屏幕的最大尺寸。",
		"在应用中开启调试后，插件会把游戏内发生的事件写入调试报告。",
	} },
	{ version = "0.5.1", date = "2026-12-19", items = {
		"宠物环：长按宠物头像隐藏周围按钮，再次长按恢复显示，每个角色独立记忆。",
		"点按宠物头像或从头像处拖动镜头，现在会直接作用于背后的游戏世界。",
		"银行：修复了导致魔兽世界自身银行窗口被拦截并显示空白的问题。",
		"邮箱：在接近方形的屏幕上打开信件时邮箱会适当缩小，使两者都能完整显示。",
	} },
	{ version = "0.5.0", date = "2026-12-17", items = {
		"技能轮盘：长按技能可移动位置，滑动只翻页不会拿起技能。",
		"打开 ForeverGo 法术书时，先点一个轮盘槽位再点一个技能即可放入；撤销可撤回上一次修改。",
		"技能轮盘页：「从动作条同步」会把动作条上的技能复制到轮盘。",
		"坐骑现在可用于技能轮盘和快捷按钮。",
		"随机偏好坐骑：法术书「Go 动作」下新增按钮。",
		"同名宏现在也可以分别拥有各自的独立按钮。",
		"设置窗口打开期间也能正常重载界面。",
		"按住跳跃键可持续上浮游泳。",
		"编辑模式：开启「竖排布局」可将姿态栏竖直摆放。",
		"背包、世界地图和专业技能窗口不再触发暴雪自定义脚本警告。",
	} },
	{ version = "0.4.0", date = "2026-12-09", items = {
		"插件现与应用程序统一命名为 ForeverGo，原有设置、布局和快捷按钮全部保留。",
		"全新 ForeverGo 设置窗口：可从侧边齿轮栏、应用快捷菜单或 /forevergo 打开。",
		"技能轮盘页：支持整组缩放、主按钮与技能按钮大小、每排数量、间距和 1–4 页设置，按角色分别保存。",
		"布局页：直接在设置窗口内移动、缩放或隐藏 HUD 元素。",
		"按钮与动作页：设置每个按钮的功能，并把技能、物品和宏拖到轮盘上。",
		"小队页：设置小队框体宽度、高度和边框。",
		"目标超出施法距离时，技能按钮会变红提示。",
		"增益与减益图标按手柄布局放在右上角，新获得的光环会短暂显示提示。",
		"手柄模式：镜头随左摇杆方向移动。",
		"在这里修改的设置会被保留：应用不再重置它们，并在关闭游戏前自动保存。",
	} },
}

local GAP, INDENT = 4, 8
local EMPTY = "此版本暂无更新说明。"

local WhatsNew = { NEWS = NEWS }
ns.WhatsNew = WhatsNew

function WhatsNew.IsNew()
	local top = NEWS[1]
	if not (top and ns.db and _fg_len(top.items) > 0) then return false end

	return ns.db.whatsNewSeen ~= top.version
end

-- A wrapped text block at the page's cursor; the hub's Info row is one line high.
local function note(page, text)
	local fs = page.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	fs:SetJustifyH("LEFT")
	fs:SetWidth(page.content:GetWidth() - 2 * INDENT)
	fs:SetText(text)
	fs:SetPoint("TOPLEFT", INDENT, -page.y)
	page.y = page.y + fs:GetStringHeight() + 2 * GAP
	page.content:SetHeight(page.y)
end

local function build(page, ui)
	for _, entry in ipairs(NEWS) do
		local date = entry.date ~= "" and entry.date
		ui.Section(date and entry.version .. " · " .. date or entry.version)
		for _, item in ipairs(entry.items) do note(page, "• " .. item) end
		if _fg_len(entry.items) == 0 then note(page, EMPTY) end
	end
	if NEWS[1] then ns.db.whatsNewSeen = NEWS[1].version end
end

ns.Hub.AddPage("whatsnew", { title = "更新说明", icon = "Interface\\AddOns\\ForeverGo\\Art\\tab_whatsnew", order = 80, hint = "近期 ForeverGo 版本的改动记录。", badge = WhatsNew.IsNew, build = build })
