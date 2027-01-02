setfenv(1, DFRL:GetEnv())

local Setup = {
    fixed = {
        shaguCore = false,
        shaguExtras = false,
    },

    addons = {
        ["ShaguTweaks"] = "shagu",
        ["ShaguTweaks-extras"] = "shagu",
    },

    processed = {}
}

--=================
-- SHAGU
--=================
function Setup:ShaguCore()
    local T = ShaguTweaks.T
    ShaguTweaks.mods[T["Hide Errors"]].enable = function() end
    ShaguTweaks.mods[T["Darkened UI"]].enable = function() end
    ShaguTweaks.mods[T["Hide Gryphons"]].enable = function() end
    ShaguTweaks.mods[T["MiniMap Clock"]].enable = function() end
    ShaguTweaks.mods[T["MiniMap Tweaks"]].enable = function() end
    ShaguTweaks.mods[T["MiniMap Square"]].enable = function() end
    ShaguTweaks.mods[T["Movable Unit Frames"]].enable = function() end
    ShaguTweaks.mods[T["Real Health Numbers"]].enable = function() end
    ShaguTweaks.mods[T["Unit Frame Big Health"]].enable = function() end
    ShaguTweaks.mods[T["Reduced Actionbar Size"]].enable = function() end
    ShaguTweaks.mods[T["Unit Frame Class Colors"]].enable = function() end
    ShaguTweaks.mods[T["Unit Frame Health Colors"]].enable = function() end
    ShaguTweaks.mods[T["Unit Frame Class Portraits"]].enable = function() end
end

function Setup:ShaguExtras()
    local T = ShaguTweaks.T
    ShaguTweaks.mods[T["Show Bags"]].enable = function() end
    ShaguTweaks.mods[T["Show Micro Menu"]].enable = function() end
    ShaguTweaks.mods[T["Reagent Counter"]].enable = function() end
    ShaguTweaks.mods[T["Show Energy Ticks"]].enable = function() end
    ShaguTweaks.mods[T["Floating Actionbar"]].enable = function() end
    ShaguTweaks.mods[T["Dragonflight Gryphons"]].enable = function() end
    ShaguTweaks.mods[T["Center Vertical Actionbar"]].enable = function() end
end

function Setup:ShaguBagBorders()
    local mod = ShaguTweaks.mods[ShaguTweaks.T["Item Rarity Borders"]]
    if not mod then return end

    local orig = mod.enable
    mod.enable = function(self)
        orig(self)
        local skip = {
            "CharacterBag0Slot","CharacterBag1Slot",
            "CharacterBag2Slot","CharacterBag3Slot",
            "KeyRingButton"
        }
        for _, name in pairs(skip) do
            local btn = _G[name]
            if btn and btn.ShaguTweaks_border then
                btn.ShaguTweaks_border:Hide()
            end
        end
    end
end

function Setup:ShaguGUI()
    GameMenuButtonAdvancedOptions:Hide()
    GameMenuButtonAdvancedOptions:SetScript("OnClick", nil)
    AdvancedSettingsGUI:Hide()
    AdvancedSettingsGUI.Show = function() end
end

function Setup:ShaguMetaData()
    return {
        core = {
            ["Auto Dismount"]            = {true, "checkbox", nil, nil, "自动化", 1, "施放坐骑时自动取消坐骑/下坐骑", nil, nil},
            ["Auto Stance"]              = {true, "checkbox", nil, nil, "自动化", 2, "战斗中需要时自动切换姿态/形态", nil, nil},
            ["Enemy Castbars"]           = {true, "checkbox", nil, nil, "施法条与姓名板", 3, "在敌方单位框体上显示施法条", nil, nil},
            ["Nameplate Castbar"]        = {true, "checkbox", nil, nil, "施法条与姓名板", 4, "在敌人姓名板上显示施法条", nil, nil},
            ["Nameplate Scale"]          = {true, "checkbox", nil, nil, "施法条与姓名板", 5, "放大或缩小姓名板的显示比例", nil, nil},
            ["Chat Hyperlinks"]          = {true, "checkbox", nil, nil, "聊天", 6, "启用聊天框中可点击的物品链接", nil, nil},
            ["Chat Tweaks"]              = {true, "checkbox", nil, nil, "聊天", 7, "改善聊天窗口的行为与易用性", nil, nil},
            ["Social Colors"]            = {true, "checkbox", nil, nil, "聊天", 8, "按社交好友等级为名字着色", nil, nil},
            ["Blue Shaman Class Colors"] = {true, "checkbox", nil, nil, "颜色", 9, "使用蓝色作为萨满默认职业颜色", nil, nil},
            ["Nameplate Class Colors"]   = {true, "checkbox", nil, nil, "颜色", 10, "姓名板文字使用职业颜色", nil, nil},
            ["WorldMap Class Colors"]    = {true, "checkbox", nil, nil, "颜色", 11, "地图图标应用职业颜色", nil, nil},
            ["Cooldown Numbers"]         = {true, "checkbox", nil, nil, "战斗", 12, "始终以数字形式显示技能冷却时间", nil, nil},
            ["Debuff Timer"]             = {true, "checkbox", nil, nil, "战斗", 13, "显示当前减益效果的持续时间", nil, nil},
            ["Super WoW Compatibility"]  = {true, "checkbox", nil, nil, "兼容性", 14, "支持为 Super WoW 制作的插件", nil, nil},
            ["Turtle WoW Compatibility"] = {true, "checkbox", nil, nil, "兼容性", 15, "支持乌龟服 (Turtle WoW) 自定义内容", nil, nil},
            ["Equip Compare"]            = {true, "checkbox", nil, nil, "鼠标提示", 16, "在鼠标提示中直接对比装备属性", nil, nil},
            ["Item Rarity Borders"]      = {true, "checkbox", nil, nil, "鼠标提示", 17, "按物品品质为鼠标提示描边", nil, nil},
            ["Tooltip Details"]          = {true, "checkbox", nil, nil, "鼠标提示", 18, "在物品鼠标提示中添加额外信息", nil, nil},
            ["Sell Junk"]                = {true, "checkbox", nil, nil, "商人/售卖", 19, "自动出售所有灰色品质垃圾物品", nil, nil},
            ["Vendor Values"]            = {true, "checkbox", nil, nil, "商人/售卖", 20, "在所有鼠标提示中显示商人收购价", nil, nil},
            ["WorldMap Coordinates"]     = {true, "checkbox", nil, nil, "世界地图", 21, "实时显示鼠标与玩家坐标", nil, nil},
            ["WorldMap Window"]          = {true, "checkbox", nil, nil, "世界地图", 22, "可移动窗口化的世界地图界面", nil, nil},
        },
        extras = {
            ["Bag Item Click"]           = {true, "checkbox", nil, nil, "背包", 1, "在背包中启用右键点击操作", nil, nil},
            ["Bag Search Bar"]           = {true, "checkbox", nil, nil, "背包", 2, "为所有背包添加搜索栏", nil, nil},
            ["Center Text Input Box"]    = {true, "checkbox", nil, nil, "聊天", 3, "将聊天输入框居中显示", nil, nil},
            ["Chat History"]             = {true, "checkbox", nil, nil, "聊天", 4, "在本地保存最近的聊天记录", nil, nil},
            ["Chat Timestamps"]          = {true, "checkbox", nil, nil, "聊天", 5, "为每条聊天消息显示时间戳", nil, nil},
            ["Enable Text Shadow"]       = {true, "checkbox", nil, nil, "聊天", 6, "为聊天文字添加柔和阴影", nil, nil},
            ["Macro Icons"]              = {true, "checkbox", nil, nil, "宏", 7, "在宏列表显示中使用图标", nil, nil},
            ["Macro Tweaks"]             = {true, "checkbox", nil, nil, "宏", 8, "细微改进宏的使用体验", nil, nil},
            ["Enable Raid Frames"]       = {true, "checkbox", nil, nil, "团队框架", 9, "启用完全自定义的团队框架界面", nil, nil},
            ["Hide Party Frames"]        = {true, "checkbox", nil, nil, "团队框架", 10, "始终隐藏默认的小队框体", nil, nil},
            ["Show Dispel Indicators"]   = {true, "checkbox", nil, nil, "团队框架", 11, "视觉标记可驱散的减益效果", nil, nil},
            ["Use As Party Frames"]      = {true, "checkbox", nil, nil, "团队框架", 12, "以团队布局样式显示小队成员", nil, nil},
            ["Show Group Headers"]       = {true, "checkbox", nil, nil, "团队框架", 13, "显示每个团队小队的分组标题", nil, nil},
            ["Show Healing Predictions"] = {true, "checkbox", nil, nil, "团队框架", 14, "显示即将到来的治疗量预估", nil, nil},
            ["Show Combat Feedback"]     = {true, "checkbox", nil, nil, "团队框架", 15, "在血条上显示伤害/治疗反馈", nil, nil},
            ["Show Aggro Indicators"]    = {true, "checkbox", nil, nil, "团队框架", 16, "在团队框架上标记仇恨归属", nil, nil},
            ["Use Compact Layout"]       = {true, "checkbox", nil, nil, "团队框架", 17, "使用更紧凑的框体布局", nil, nil},
            -- ["Show Energy Ticks"]        = {true, "checkbox", nil, nil, "tweaks", 18, "Show energy ticks for the rogue or druid class", nil, nil},
            ["Reveal World Map"]         = {true, "checkbox", nil, nil, "世界地图", 19, "移除世界地图的战争迷雾", nil, nil},
        }
    }
end

function Setup:ApplyShagu()
    if not DFRL.addon1 then return end

    if not self.fixed.shaguCore then
        self:ShaguCore()
        self:ShaguBagBorders()
        self:ShaguGUI()
        self.fixed.shaguCore = true
    end

    if DFRL.addon2 and not self.fixed.shaguExtras then
        self:ShaguExtras()
        self.fixed.shaguExtras = true
    end

    if ShaguTweaks_config then
        if not DFRL.gui.shaguCore then
            DFRL.gui.shaguCoreData = self:ShaguMetaData().core
            DFRL.gui.shaguCore = true
        end

        if DFRL.addon2 and not DFRL.gui.shaguExtras then
            DFRL.gui.shaguExtrasData = self:ShaguMetaData().extras
            DFRL.gui.shaguExtras = true
        end
    else
        local waitFrame = CreateFrame("Frame")
        waitFrame.elapsed = 0
        waitFrame:SetScript("OnUpdate", function()
            this.elapsed = this.elapsed + arg1
            if ShaguTweaks_config or this.elapsed > 2 then
                this:SetScript("OnUpdate", nil)
                if ShaguTweaks_config then
                    if not DFRL.gui.shaguCore then
                        DFRL.gui.shaguCoreData = Setup:ShaguMetaData().core
                        DFRL.gui.shaguCore = true
                    end

                    if DFRL.addon2 and not DFRL.gui.shaguExtras then
                        DFRL.gui.shaguExtrasData = Setup:ShaguMetaData().extras
                        DFRL.gui.shaguExtras = true
                    end
                end
            end
        end)
    end
end

--=================
-- MORE LATER
--=================

--=================
-- INIT
--=================

function Setup:HandleAddon(name)
    if name == "ShaguTweaks" and not (ShaguTweaks and ShaguTweaks.T and ShaguTweaks.mods) then
        return
    end

    local addonType = self.addons[name]
    if addonType == "shagu" then
        self:ApplyShagu()
    end

    self.processed[name] = true
end

function Setup:CheckComplete(f)
    for name, _ in pairs(self.addons) do
        if not self.processed[name] then
            return false
        end
    end
    f:UnregisterEvent("ADDON_LOADED")
    return true
end

function Setup:Init()

    local f = CreateFrame("Frame")
    f:RegisterEvent("ADDON_LOADED")
    f:SetScript("OnEvent", function()
        if event == "ADDON_LOADED" and self.addons[arg1] then
            self:HandleAddon(arg1)
            self:CheckComplete(f)
        end
    end)

    if DFRL.addon1 and ShaguTweaks then
        self:ApplyShagu()
        self.processed["ShaguTweaks"] = true
        self:CheckComplete(f)
    end
end

Setup:Init()
