DFRL:NewDefaults("Gui-shag", {
    enabled = {true},

})

DFRL:NewMod("Gui-shag", 3, function()
    local Base = DFRL.gui.Base
    local panel = Base.scrollChildren[5]
    local Setup = {
        font = DFRL:GetInfoOrCons("font"),

        metadata = {},
        checkboxes = {},
        descriptionLabels = {},
        headers = {},

        DESCRIPTION_FONT_SIZE = 15,
        HEADER_TOP_SPACING = 40,
        HEADER_BOTTOM_SPACING = 25,
        CHECKBOX_ROW_SPACING = 45,
        MODULE_SPACING = 25,
    }

    local f = CreateFrame("Frame")
    f:RegisterEvent("VARIABLES_LOADED")
    f:SetScript("OnEvent", function()
        if DFRL.gui.shaguCore == true or DFRL.gui.shaguExtras == true then
            Setup:MetaData()
            Setup:Elements()
        else
            local waitFrame = CreateFrame("Frame")
            waitFrame.elapsed = 0
            waitFrame:SetScript("OnUpdate", function()
                this.elapsed = this.elapsed + arg1
                if (DFRL.gui.shaguCore == true or DFRL.gui.shaguExtras == true) or this.elapsed > 3 then
                    this:SetScript("OnUpdate", nil)
                    if DFRL.gui.shaguCore == true or DFRL.gui.shaguExtras == true then
                        Setup:MetaData()
                        Setup:Elements()
                    end
                end
            end)
        end
    end)

    function Setup:MetaData()
        if DFRL.gui.shaguCoreData then
            for elementName, valueTable in pairs(DFRL.gui.shaguCoreData) do

                self.metadata[elementName] = {
                    elementType = valueTable[2],
                    elementTypeMeta = valueTable[3],
                    category = valueTable[5],
                    categoryIndex = valueTable[6],
                    description = valueTable[7],
                    extraDescription = valueTable[8],
                    module = "core"
                }
            end
        end

        if DFRL.gui.shaguExtrasData then
            for elementName, valueTable in pairs(DFRL.gui.shaguExtrasData) do

                self.metadata[elementName] = {
                    elementType = valueTable[2],
                    elementTypeMeta = valueTable[3],
                    category = valueTable[5],
                    categoryIndex = valueTable[6],
                    description = valueTable[7],
                    extraDescription = valueTable[8],
                    module = "extras"
                }
            end
        end

        local count = 0
        for _ in pairs(self.metadata) do
            count = count + 1
        end


    end

    function Setup:Elements()


        local groups = {}

        for key, data in pairs(self.metadata) do
            local module = data.module or "other"
            local cat = data.category or "Other"


            if not groups[module] then groups[module] = {} end
            if not groups[module][cat] then groups[module][cat] = {} end

            table.insert(groups[module][cat], {key = key, data = data})
        end

        local yPos = 65

        local moduleOrder = {"core", "extras"}

        local zhNames = {
            ["Auto Dismount"] = "自动下马",
            ["Auto Stance"] = "自动姿态",
            ["Enemy Castbars"] = "敌方施法条",
            ["Nameplate Castbar"] = "姓名板施法条",
            ["Nameplate Scale"] = "姓名板缩放",
            ["Chat Hyperlinks"] = "聊天链接",
            ["Chat Tweaks"] = "聊天增强",
            ["Social Colors"] = "好友颜色",
            ["Blue Shaman Class Colors"] = "蓝萨满色",
            ["Nameplate Class Colors"] = "姓名板职业色",
            ["WorldMap Class Colors"] = "地图职业色",
            ["Cooldown Numbers"] = "冷却数字",
            ["Debuff Timer"] = "减益计时",
            ["Super WoW Compatibility"] = "SuperWoW兼容",
            ["Turtle WoW Compatibility"] = "乌龟服兼容",
            ["Equip Compare"] = "装备对比",
            ["Item Rarity Borders"] = "品质边框",
            ["Tooltip Details"] = "提示详情",
            ["Sell Junk"] = "自动卖垃圾",
            ["Vendor Values"] = "售价显示",
            ["WorldMap Coordinates"] = "地图坐标",
            ["WorldMap Window"] = "窗口化地图",
            ["Bag Item Click"] = "背包右键",
            ["Bag Search Bar"] = "背包搜索栏",
            ["Center Text Input Box"] = "输入框居中",
            ["Chat History"] = "聊天记录",
            ["Chat Timestamps"] = "聊天时间戳",
            ["Enable Text Shadow"] = "文字阴影",
            ["Macro Icons"] = "宏图标",
            ["Macro Tweaks"] = "宏增强",
            ["Enable Raid Frames"] = "启用团队框体",
            ["Hide Party Frames"] = "隐藏默认小队",
            ["Show Dispel Indicators"] = "驱散提示",
            ["Use As Party Frames"] = "团队布局小队",
            ["Show Group Headers"] = "显示分组标题",
            ["Show Healing Predictions"] = "治疗预估",
            ["Show Combat Feedback"] = "战斗数值反馈",
            ["Show Aggro Indicators"] = "仇恨提示",
            ["Use Compact Layout"] = "紧凑布局",
            ["Reveal World Map"] = "全亮地图",
        }

        for _, module in pairs(moduleOrder) do
            if groups[module] then

                local moduleTitle = module == "core" and "ShaguTweaks" or "ShaguTweaks Extras"
                local moduleHeader = DFRL.tools.CreateCategoryHeader(panel, moduleTitle, nil, 300, 50, 30)
                moduleHeader:SetPoint("TOP", panel, "TOP", -200, -yPos)
                yPos = yPos + self.HEADER_TOP_SPACING + self.HEADER_BOTTOM_SPACING

                local categoryNames = {}
                for categoryName in pairs(groups[module]) do
                    table.insert(categoryNames, categoryName)
                end
                table.sort(categoryNames)

                for _, category in pairs(categoryNames) do
                    local elements = groups[module][category]

                table.sort(elements, function(a, b)
                    return (a.data.categoryIndex or 999) < (b.data.categoryIndex or 999)
                end)
                local header = DFRL.tools.CreateCategoryHeader(panel, category)
                header:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -yPos)
                self.headers[category] = header
                yPos = yPos + self.HEADER_TOP_SPACING + self.HEADER_BOTTOM_SPACING

                for i, element in pairs(elements) do

                    -- create description label on left
                    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    desc:SetFont((STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"), self.DESCRIPTION_FONT_SIZE, "OUTLINE")
                    desc:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -yPos)
                    desc:SetText(element.data.description or element.key)
                    desc:SetTextColor(.9, .9, .9)
                    self.descriptionLabels[element.key] = desc

                    -- create checkbox on right
                    local cb = DFRL.tools.CreateShaguCheckbox(panel, "DFRL_Shagu_" .. element.key, element.key, zhNames[element.key] or element.key)
                    cb:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -150, -yPos)
                    self.checkboxes[element.key] = cb
                    yPos = yPos + self.CHECKBOX_ROW_SPACING
                end

                    yPos = yPos + self.MODULE_SPACING
                end
            elseif module == "extras" and not DFRL.gui.shaguExtrasData then
                local txt = panel:CreateFontString(nil, "OVERLAY")
                txt:SetFont((STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"), 24, "OUTLINE")
                txt:SetPoint("TOP", panel, "TOP", 10, -yPos-50)
                txt:SetText("未安装 SHAGUTWEAKS EXTRAS\n安装后可解锁更多扩展选项")
                txt:SetTextColor(1, 0.5, 0.5)
                local f3 = CreateFrame("Frame")
                f3.t = 0
                f3:SetScript("OnUpdate", function()
                    this.t = this.t + arg1
                    if this.t >= 0.5 then
                        txt:SetAlpha(txt:GetAlpha() > 0.5 and 0.3 or 1)
                        this.t = 0
                    end
                end)
            end
        end
    end
end)