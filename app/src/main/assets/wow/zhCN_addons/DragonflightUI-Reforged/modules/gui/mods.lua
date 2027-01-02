DFRL:NewDefaults("Gui-mods", {
    enabled = {true},

})

DFRL:NewMod("Gui-mods", 3, function()
    --=================
    -- SETUP
    --=================
    local Base = DFRL.gui.Base
    local panel = Base.scrollChildren[4]
    local Setup = {
        font = DFRL:GetInfoOrCons("font"),
        grid = DFRL.tools.CreateGrid(panel, 33, 25),

        descFont = nil,
        reloadFont = nil,
        reloadBtn = nil,
        TEXT_SIZE = 14,
        init = false
    }

    function Setup:Modules()
        if not self.init then
            self.descFont = DFRL.tools.CreateFont(panel, self.TEXT_SIZE, "启用或禁用插件功能模块。更改需重载界面后生效。", {0.5, 0.5, 0.5}, "CENTER")
            self.descFont:SetPoint("TOP", panel, "TOP", 0, -60)

            local modules = {}

            for moduleName, _ in pairs(DFRL.modules) do
                if not string.find(string.upper(moduleName), "GUI") then
                    table.insert(modules, moduleName)
                end
            end
            T.GradientLine(panel, "TOP", -20, 2, 400)
            T.GradientLine(panel, "TOP", -400, 2, 400)

            table.sort(modules)

            local row, line, count = 1, 6, 0
            local maxPerRow = 4

            local moduleLabels = {
                ["Bars"] = "动作条",
                ["Bags"] = "背包",
                ["Cast"] = "施法条",
                ["Chat"] = "聊天框",
                ["Map"] = "小地图",
                ["Collector"] = "小地图图标收集",
                ["Menu"] = "游戏主菜单",
                ["Addons"] = "插件管理器",
                ["Micro"] = "微缩菜单",
                ["Ui"] = "界面美化",
                ["Tooltip"] = "鼠标提示",
                ["Talents"] = "天赋面板",
                ["Errors"] = "错误过滤",
                ["Player"] = "玩家框体",
                ["Target"] = "目标框体",
                ["Mini"] = "宠物/小队框体",
                ["PVPIcon"] = "PvP 图标",
                ["Xprep"] = "经验/声望条",
                ["Frames"] = "框体移动网格",
                ["RangeIndicator"] = "技能距离提示",
                ["UpdateNotifier"] = "更新提醒",
            }

            for i = 1, table.getn(modules) do
                if count >= maxPerRow then
                    row = row + 1
                    line = 6
                    count = 0
                end

                local moduleName = modules[i]
                local checkbox = DFRL.tools.CreateCheckbox(nil, nil, moduleName, "enabled", true)
                checkbox.label:SetText(moduleLabels[moduleName] or moduleName)
                self.grid:AddElement(row, line, checkbox)

                line = line + 1
                count = count + 1
            end

            self.reloadFont = DFRL.tools.CreateFont(panel, self.TEXT_SIZE, "更改将在重载界面后生效：", {0.5, 0.5, 0.5}, "CENTER")
            self.reloadFont:SetPoint("CENTER", panel, "CENTER", 12, 60)
            self.reloadBtn = DFRL.tools.CreateButton(panel, "重载界面", 140, 30, true, {1, 0.5, 0.5})
            self.reloadBtn:SetPoint("TOP", self.reloadFont, "BOTTOM", 0, -5)
            self.reloadBtn:SetScript("OnClick", function()
                ReloadUI()
            end)
            self.init = true
        end
    end

    --=================
    -- INIT
    --=================
    function Setup:Run()
        Setup.grid:Init()
        Setup:Modules()
    end

    Setup:Run()
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function() end)
end)