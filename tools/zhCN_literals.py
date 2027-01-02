# -*- coding: utf-8 -*-
"""User-visible Simplified Chinese string table for the ForeverGo 1.12.1 four-addon port.

Applied at string-token level (never rewrites identifiers or comments) by tools/port_addons_1120.py,
plus a couple of deterministic locale-selector overrides so zhCN is used on enUS Turtle WoW binaries.
"""

FG_ZHCN_MAP = {
    # ---- Options.lua headers & OPTION_ROWS ----
    "Touch mode": "触控模式",
    "Touch interface (everything below)": "触控界面（包含下方所有选项）",
    "Game windows": "游戏窗口",
    "Dock windows on the left, scaled": "窗口停靠在左侧并缩放",
    "One window at a time": "每次只开一个窗口",
    "Window scale": "窗口缩放",
    "Dim behind the docked window": "停靠窗口背后变暗",
    "Dim strength": "变暗程度",
    "Bigger close targets": "加大关闭按钮区域",
    "Character and inspect": "角色与查看",
    "Spellbook, talents, trainer": "法术书、天赋、训练师",
    "World map and quest log": "世界地图与任务日志",
    "Friends, guild, communities": "好友、公会、社区",
    "Group finder": "组队查找",
    "Collections, journal, achievements": "收藏、日志、成就",
    "Vendors, quests, mail, trade": "商人、任务、邮箱、交易",
    "Bank and auction house": "银行与拍卖行",
    "Game menu, options, popups": "游戏菜单、选项、弹窗",
    "Other windows": "其它窗口",
    "Bags": "背包",
    "Dock bags on the left": "背包停靠在左侧",
    "One combined bag": "合并为一个背包",
    "Bag scale": "背包缩放",
    "Game HUD": "游戏 HUD",
    "Use the touch HUD layout": "使用触控 HUD 布局",
    "Move the objective tracker": "移动任务追踪框",
    "Use the ForeverGo quest box": "使用 ForeverGo 任务追踪框",
    "Move the minimap": "移动小地图",
    "Move buffs and debuffs": "移动增益与减益图标",
    "Move the chat window": "移动聊天框",
    "Move the micro menu and bags bar": "移动微缩菜单和背包栏",
    "Chat": "聊天",
    "Fold chat to a short preview": "折叠聊天为简短预览",
    "Preview lines": "预览行数",
    "Extras": "附加选项",
    "Window-open beacon pixel": "窗口状态指示像素（调试用）",
    "Spellwheel and buttons": "技能轮盘与按钮",
    "Action bars": "动作条",
    "Hide the 1st row (inner 5) with no target": "无目标时隐藏第 1 排（内侧 5 格）",
    "Hide the 2nd row (outer 7) with no target": "无目标时隐藏第 2 排（外侧 7 格）",
    "Show empty slots faintly": "淡淡显示空槽位",
    "Hold to move wheel spells": "长按移动轮盘技能",
    "Quick buttons": "快捷按钮",
    "Lock the wheel and quick buttons": "锁定轮盘和快捷按钮",
    "Pet button ring": "宠物按钮环",
    "Touch interface": "触控界面",
    "Hide the stock action bars": "隐藏原生动作条",
    "Place player, target and cast bar": "摆放玩家、目标框和施法条",
    "Group party, raid and quests in one box": "小队、团队和任务合并在一个框内",
    "Shrink wide windows to fit the dock": "超宽窗口自动缩小以适配停靠",
    "Large item menu": "放大物品菜单",
    "Mouse interface style while touching": "触控时启用鼠标界面样式",
    "Gamepad interface style with a controller": "手柄时启用手柄界面样式",
    "Game feel": "操作手感",
    "Touch-friendly targeting and interaction": "触控友好的选目标与交互",
    "Direct camera (no smoothing)": "镜头直转（无平滑）",
    "Auto loot": "自动拾取",
    "Cast on press": "按下即施放",
    "Lock the stick in place": "锁定摇杆位置",
    "Large nameplates": "大号姓名板",
    "Hide tutorial pop-ups": "隐藏教学弹窗",
    "On": "开",
    "Off": "关",

    # ---- HubSettings.lua / Hub*.lua ----
    "Applies next time the game starts": "下次启动游戏时生效",
    "Set in the ForeverGo app: Settings > Touch controls": "在 ForeverGo 应用内设置：设置 > 触控操作",
    "Touch-friendly windows and HUD": "触控友好的窗口与 HUD",
    "UI mode": "界面模式",
    "Movement stick": "移动摇杆",
    "Stick auto-run": "摇杆自动奔跑",
    "Voice button": "语音按钮",
    "Jump and Use buttons": "跳跃与使用按钮",
    "Shift, Ctrl and Alt buttons": "Shift、Ctrl、Alt 修饰键按钮",
    "Two-finger turn": "双指转动视角",
    "Hide controls with a controller": "连接手柄时隐藏触控控件",
    "Vibration": "震动",
    "Controller keyboard": "手柄键盘",
    "Controller voice": "手柄语音",
    "Save & reload after combat": "脱离战斗后再保存并重载",
    "Reload the UI to save these settings?": "重载界面以保存这些设置？",
    "Windows/HUD": "窗口/HUD",
    "Changes apply now; in combat they wait until it ends.": "修改立即生效；战斗中会等到战斗结束后生效。",
    "Windows": "窗口",
    "Which windows dock": "哪些窗口停靠在左侧",
    "HUD": "HUD 布局",
    "Interface style": "界面样式",
    "Main button": "主按钮",
    "Quest steps": "主按钮任务步进",
    "With a quest window open, the main button opens, accepts and turns in quests one tap at a time": "任务窗口打开时，点主按钮可逐步接取、继续和交付任务",
    "Use Blizzard interact (experimental)": "使用暴雪自带交互（实验性，1.12 不可用）",
    "The main button presses Blizzard's controller Interact button": "主按钮模拟按下暴雪手柄交互键（仅官方客户端支持）",
    "Vibration for combat, low health and alerts": "战斗、低血量与提醒时震动",
    "Feel": "手感",
    "App link": "应用连接",
    "What the ForeverGo app sent. Change these in the app.": "由 ForeverGo 应用同步的参数，请在应用内修改。",
    "Session": "会话状态",
    "Mode": "模式",
    "App settings": "应用设置版本",
    "Screen": "屏幕参数",
    "Beacon": "信标数据",
    "Touch controls": "触控控件（应用同步）",
    "Save": "保存",
    "Changes": "更改状态",
    "Not saved yet": "尚未保存",
    "All saved": "全部已保存",
    "Written to disk on a reload or logout": "重载界面或退出游戏时写入磁盘",
    "Save & reload": "保存并重载",
    "Re-sync with the app": "重新同步应用设置",
    "Touch-friendly settings": "触控设置",
    "Party": "小队",
    "What's new": "更新说明",
    "Layout": "布局",
    "Buttons": "按钮",
    "Spellwheel": "技能轮盘",
    "This page comes in a later ForeverGo update.": "此页面将在后续版本更新中提供。",
    "Settings open out of combat": "设置面板需在非战斗状态下打开",
    "Resume ForeverGo settings": "继续 ForeverGo 设置",
    "Resume settings: /ftui": "继续设置：/ftui",
    "Changes apply now; in combat they apply after combat.": "修改立即生效；战斗中的修改会在战斗结束后生效。",
    "Undo last wheel change": "撤销上一次轮盘修改",
    "Copy the spells on your action bars to the Spellwheel? They replace the spells in the same places on the wheel. Empty bar slots change nothing.": "把动作条上的技能复制到技能轮盘？会替换轮盘对应位置的技能，空动作格不会改动。",
    "Assign spells": "分配技能",
    "The spellwheel or the grid. Also in the quick menu.": "选择技能轮盘或网格布局，也可在快捷菜单中切换。",
    "Grid layout": "网格布局",
    "Wheel layout": "轮盘布局",
    "Button grid": "按钮网格",
    "Grid": "网格",
    "Wheel": "轮盘",
    "Global": "全局",
    "Its own": "独立配置",
    "Tap a grid button, then a spell": "先点一个网格按钮，再点一个技能",
    "Tap a wheel slot, then a spell": "先点一个轮盘槽位，再点一个技能",
    "Tap the same grid button again to cancel.": "再次点同一个网格按钮可取消",
    "Tap the same button again to cancel.": "再次点同一个按钮可取消",
    "Tap the same slot again to cancel.": "再次点同一个槽位可取消",
    "Hold to move spells": "长按移动技能",
    "Hold for the tooltip, then drag. Turn off for drags up or down.": "长按显示提示后拖动；关闭此项可直接上下拖动。",
    "Hold for the tooltip, then drag. Turn off for outward drags.": "长按显示提示后拖动；关闭此项可直接向外拖动。",
    "Lock spell and quick buttons": "锁定技能与快捷按钮",
    "Blocks moving actions even after a hold. Shift overrides the lock.": "即使长按也不能移动动作；按住 Shift 可临时覆盖锁定。",
    "Main button size": "主按钮大小",
    "Same size for both rows": "内外两排按钮同样大小",
    "Spell button size": "技能按钮大小",
    "Inner row size": "内排按钮大小",
    "Outer row size": "外排按钮大小",
    "Cluster scale": "轮盘整组缩放",
    "Inner row buttons": "内排按钮数量",
    "Outer row buttons": "外排按钮数量",
    "0 turns the row off": "设为 0 可关闭这一排",
    "Gap, edge to edge": "间距（边缘到边缘）",
    "Main to inner row": "主按钮到内排间距",
    "Between rows": "排与排之间距",
    "Shape": "按钮形状",
    "Arc start": "圆弧起始角",
    "Arc span": "圆弧跨度",
    "Pages": "轮盘页数",
    "Swipe the wheel to turn them": "滑动轮盘切换页数",
    "Display": "显示",
    "Background shadow": "背景阴影",
    "Helps the buttons read on bright ground": "在明亮地面上让按钮更清晰",
    "Hide inner row with no target": "无目标时隐藏内排",
    "Hide outer row with no target": "无目标时隐藏外排",
    "Sync": "同步",
    "Sync from Action Bars": "从动作条同步",
    "Spellwheel synced from your action bars": "轮盘已从你的动作条同步",
    "Tap a button to change it.": "点按一个按钮来修改它。",
    "Tap a row to change it. Changes apply now.": "点按一行进行修改，立即生效。",
    "Spells and quick buttons are added, sized and removed in Edit Mode.": "技能与快捷按钮的添加、缩放和移除在编辑模式中完成。",
    "Spellwheel cluster": "技能轮盘区域",
    "Remove button": "移除按钮",
    "Change action": "修改动作",
    "Action": "动作",
    "Does": "功能",
    "Size": "大小",
    "Visible": "显示/隐藏",
    "Choose spell or macro": "选择法术或宏",
    "Empty": "空",
    "Item": "物品",
    "How many": "数量",
    "Not now": "暂不",
    "Use its own action": "使用它自身的动作",
    "Change in the ForeverGo app": "在 ForeverGo 应用内修改",
    "The app's key: move and size it on the Layout page": "应用按键：在布局页移动和调整大小",
    "The way to this menu": "打开此菜单的方式",
    "Opens the menu": "打开菜单",
    "Spell button": "技能按钮",
    "Jump": "跳跃",
    "Voice chat": "语音聊天",
    "Pet": "宠物",
    "Pet ring": "宠物环",
    "Your pet's actions": "宠物技能与动作",
    "Your stances and forms": "姿态与形态",
    "Your totems. Hold one to change it.": "你的图腾，长按可更换。",
    "Reset wheel": "重置轮盘",
    "Blizzard Edit Mode": "暴雪原生编辑模式",
    "Edit Mode": "编辑模式",
    "Touch controls": "触控控件",
    "Move, scale or hide any touch button. Tap one on screen to change just that one.": "移动、缩放或隐藏任意触控按钮；点屏幕上的某个按钮可单独调整它。",
    "Edit the HUD": "编辑 HUD",
    "Reset menu order": "重置菜单顺序",
    "Reset whole layout": "重置全部布局",
    "Moved buttons keep their place": "已移动的按钮保持原位",
    "Each has its own spells and their places. The first Grid starts as a copy of your wheel.": "每个布局拥有独立技能与位置，第一个网格初始为当前轮盘的副本。",
    "Reset every touch button to its default place, size and visibility?": "把所有触控按钮恢复为默认位置、大小和可见性？",
    "Quick button size": "快捷按钮大小",
    "Quick button gap": "快捷按钮间距",
    "Undo": "撤销",
    "Cancel": "取消",
    "Remove": "移除",
    "Sticky": "跨页固定",
    "Edit UI": "编辑界面",
    "Reload UI": "重载界面",
    "Copy from character": "从角色复制",

    # ---- What's New strings ----
    "What's new in recent ForeverGo versions.": "近期 ForeverGo 版本的更新内容。",
    "Changes in recent ForeverGo versions.": "近期 ForeverGo 版本的改动记录。",
    "No notes for this version yet.": "此版本暂无更新说明。",

    # ---- Buttons.lua PANELS / ns.Element names ----
    "Menu": "菜单",
    "Character": "角色",
    "Spellbook": "法术书",
    "Professions": "专业技能",
    "Game Menu": "游戏菜单",
    "Collections": "收藏",
    "Shop": "商城",
    "Achievements": "成就",
    "Adventure Guide": "冒险指南",
    "Quick Options": "快捷选项",
    "Fishing mode": "钓鱼模式",
    "Pet attack": "宠物攻击",
    "Stances": "姿态/形态",
    "Vertical layout": "竖排布局",
    "Lock stick": "锁定摇杆",
    "Quick button ": "快捷按钮 ",
    "Player frame": "玩家框体",
    "Target frame": "目标框体",
    "Focus frame": "焦点框体",
    "Minimap": "小地图",
    "Buffs": "增益效果",
    "Debuffs": "减益效果",
    "XP bar": "经验条",
    "Cast bar": "施法条",
    "Loot window": "拾取窗口",
    "Leave vehicle": "离开载具",
    "Party frames": "小队框体",
    "Raid frames": "团队框体",
    "Background": "背景",
    "Faded edges": "边缘渐变",
    "Quest box": "任务追踪框",
    "Group frames": "团队/小队框体",
    "Group frames size": "小队/团队框体大小",
    "Party and raid frames": "小队与团队框体",
    "Group frames in the ForeverGo HUD. Their style and width come from Blizzard Edit Mode.": "ForeverGo HUD 中的小队框体，其样式和宽度由暴雪编辑模式决定。",
    "Show group frame details": "显示小队框体详情",
    "Help": "帮助",
    "Open ForeverGo settings": "打开 ForeverGo 设置",

    # ---- Context / Fishing / Misc visible strings ----
    "Fish": "钓鱼",
    "Reel in": "收竿",
    "Tap to type": "点按输入聊天",
    "Game Menu: press Back in combat.": "游戏菜单：战斗中请点返回键。",
    "Blizzard interact is not available on this client; the ForeverGo button stays as it is.": "当前客户端不支持暴雪自带交互，ForeverGo 主按钮保持原样。",
    "Choose a reward, then tap again to turn the quest in.": "请先选择任务奖励，再点一次主按钮交付任务。",
    "One button had no room on the grid. In Edit Mode, tap an empty place to add it.": "有一个按钮在网格上没位置了；请在编辑模式中点空白处添加它。",
    "This action could not be placed.": "无法放置该动作。",
    "Put down what you're holding first": "请先放下手里正在拿取的东西",
    "Every spell button is in use. Remove one in Edit Mode first.": "所有技能按钮都已占用，请先进入编辑模式移除一个。",
    "Target enemy": "选中敌人",
    "Target friend": "选中友方",
    "Target nearest enemy": "选中最近敌人",
    "Target nearest friend": "选中最近友方",
    "Target yourself": "选中自己",
    "Target party member 1": "选中小队成员 1",
    "Target party member 2": "选中小队成员 2",
    "Target party member 3": "选中小队成员 3",
    "Target party member 4": "选中小队成员 4",
    "Set focus": "设为焦点",
    "Target focus": "选中焦点",
    "Assist target": "协助攻击目标",
    "Clear target": "清除目标",
    "Ping": "Ping 标记",
    "Mark next (skull, cross, square... clear)": "依次换标记（骷髅、叉、方块…清除）",
    "Start attack": "开始攻击",
    "Stop attack": "停止攻击",
    "Stop casting": "打断施法",
    "Cancel (stop cast, ground target, target)": "取消（打断施法/地面目标/当前目标）",
    "Best healing potion": "最佳治疗药水",
    "Best mana potion": "最佳法力药水",
    "Best bandage": "最佳绷带",
    "Best grenade": "最佳手雷/炸弹",
    "Pet follow": "宠物跟随",
    "Pet stay": "宠物停留",
    "Pet passive": "宠物被动",
    "Pet defensive": "宠物防御",
    "Pet aggressive": "宠物主动",
    "Pet assist": "宠物协助",
    "Extra action button": "额外动作按钮",
    "Backpack": "背包",
    "Talents": "天赋",
    "Map & Quest Log": "地图与任务日志",
    "Guild & Communities": "公会与社区",
    "Adventure guide": "冒险指南",
    "Calendar": "日历",
    "Game menu": "游戏菜单",
    "Random favorite mount": "随机偏好坐骑",
    "Dismount": "下坐骑",
    "Wave": "挥手",
    "Thank": "感谢",
    "Cheer": "欢呼",
    "Dance": "跳舞",
    "Bow": "鞠躬",
    "Hello": "打招呼",
    "Toggle FPS": "显示/隐藏帧数",
    "Sort bags": "整理背包",
    "Eat & drink": "进食与饮水",
    "Quest item": "任务物品",
    "Track nearest quest": "追踪最近任务",
    "Ready check": "团队就位确认",
    "Pull countdown (5 s)": "开怪倒计时（5 秒）",
    "Minimap zoom": "小地图缩放",
    "Zoom in": "镜头拉近",
    "Zoom out": "镜头拉远",
    "Movement": "移动动作",
    "Misc": "杂项动作",
    "Sit": "坐下",
    "Stand": "站起",
    "Clear raid marker": "清除团队标记",
    "Raid marker ": "团队标记 ",
}


FG_ZHCN_MAP["Master"] = None
FG_ZHCN_MAP.pop("Master", None)
FG_ZHCN_MAP.pop("Close", None)
for _k, _v in {
    "Totems": "图腾",
    "Inner row": "内排按钮",
    "Outer row": "外排按钮",
    "Target buttons": "目标选择按钮",
    "Page dots": "分页圆点",
    "Stays where you put it.": "固定在你摆放的位置。",
    "Follows the left column until moved.": "未移动前跟随左列布局。",
    "Sync after combat": "战斗结束后再同步",
    "Your action bars are empty": "你的动作条是空的",
    "Hold the item to use, equip or sell": "长按物品可使用、装备或出售",
    "Link in chat": "发送到聊天链接",
    "Preview": "试穿预览",
    "Split stack": "拆分堆叠",
    "Compare": "物品对比",
    "Untrack quest": "取消追踪任务",
    "Track quest": "追踪任务",
    "Pick up": "拿起物品",
}.items():
    FG_ZHCN_MAP[_k] = _v

FG_ZHCN_MAP["Fishing mode: play upright with one hand, with Fishing on the main button and more buttons for lures, food and your fishing gear. Turn it on in the app under Settings, Controls, Extra modes."] = "钓鱼模式：单手竖屏游玩，主按钮变为抛竿/收竿，并附带鱼饵、食物和钓鱼装备按钮。在应用「设置 > 操作 > 额外模式」中开启。"
FG_ZHCN_MAP["Virtual pad: the game above, an on-screen controller below. Turn it on in the same place."] = "虚拟手柄：上方为游戏画面，下方为屏幕手柄，同样在上方位置开启。"
FG_ZHCN_MAP["Move the Quest box in Edit Mode, like the other boxes."] = "任务追踪框现在可以像其它框体一样在编辑模式中移动。"
FG_ZHCN_MAP["Party, raid and quests can have a box each: turn off Group party, raid and quests in one box on the Windows/HUD page."] = "小队、团队和任务可各自独立成框：在「窗口/HUD」页关闭「小队、团队和任务合并在一个框内」。"
FG_ZHCN_MAP["Ghost Wolf and other spells that a talent changes should work from your buttons again."] = "幽魂之狼及被天赋改变的法术现在可以从自定义按钮正常施放。"
FG_ZHCN_MAP["A button follows its spell to a new rank. If you no longer have the spell, item or macro on it, a red message says so."] = "按钮会跟随技能自动升到新等级；若不再拥有该技能、物品或宏，会用红色文字提示。"
FG_ZHCN_MAP["The trinkets you wear can go on a button."] = "身上佩戴的饰品现在可以放到按钮上。"
FG_ZHCN_MAP["Put the gear's menu in your order: hold an entry, then drag it."] = "自定义齿轮菜单顺序：长按某个菜单项后拖动即可排序。"
FG_ZHCN_MAP["Shamans: your totems have their own bar. Hold a totem to choose another one."] = "萨满：图腾拥有独立栏位，长按图腾可更换其它图腾。"
FG_ZHCN_MAP["Grid layout: put every button where your thumbs reach. Choose Grid on the Layout page or in Edit Mode. Your wheel stays as it is."] = "网格布局：把每个按钮放到拇指最容易点到的位置。在布局页或编辑模式选择「网格」，原轮盘布局不受影响。"
FG_ZHCN_MAP["The grid has up to 4 pages of spells. Make a button Sticky to keep its spell on every page."] = "网格最多支持 4 页技能；开启按钮「跨页固定」可让它在每一页保持同一个技能。"
FG_ZHCN_MAP["Play with the game's own action bars: turn off Action bars on the Spellwheel page or in the quick menu."] = "想用游戏原生动作条：在技能轮盘页或快捷菜单中关闭「动作条」。"
FG_ZHCN_MAP["Open the app's quick menu with one tap: Quick Options is in the gear's column."] = "一键打开应用快捷菜单：「快捷选项」就在右侧齿轮菜单列中。"
FG_ZHCN_MAP["Open the keyboard and the quick menu your way: a tap with 2, 3 or 4 fingers, or a button. Choose it in the app under Settings, Controls, Gestures."] = "自定义键盘与快捷菜单打开方式：双指、三指或四指点击或按键触发，在应用「设置 > 操作 > 手势」中选择。"
FG_ZHCN_MAP["Edit Mode has one bar for the wheel and the grid, with Undo, Cancel and Save always in the same place."] = "编辑模式的轮盘与网格共用一条工具栏，撤销、取消和保存位置固定不变。"
FG_ZHCN_MAP["Round or square buttons: pick the shape in Edit Mode."] = "圆形或方形按钮：在编辑模式中选择形状。"
FG_ZHCN_MAP["Change your bags from the combined bag window: tap the small bag at its top left to show the bag slots."] = "在合并背包窗口中切换背包：点窗口左上角的小背包图标显示各背包格。"
FG_ZHCN_MAP["Zoom in and Zoom out: two new camera buttons under Go actions in the spellbook."] = "拉近镜头与拉远镜头：法术书「Go 动作」下新增两个镜头按钮。"
FG_ZHCN_MAP["Playing on the phone no longer changes your game options on the PC."] = "在手机上游玩不再改动电脑上的游戏设置选项。"
FG_ZHCN_MAP["Hold the menu button to open the game menu. The Game menu action works now."] = "长按菜单按钮可打开游戏菜单，「游戏菜单」动作现已生效。"
FG_ZHCN_MAP["Enchants, Disenchant, stones and poisons open your bags and character screen."] = "附魔、分解、磨刀石和毒药会同时打开背包与角色面板。"
FG_ZHCN_MAP["Enchanting from the wheel opens your bags beside it."] = "从轮盘点附魔会同时打开旁边的背包。"
FG_ZHCN_MAP["Quick buttons move only after a hold."] = "快捷按钮需长按后才能移动。"
FG_ZHCN_MAP["Back closes the ForeverGo spellbook."] = "返回键可关闭 ForeverGo 法术书。"
FG_ZHCN_MAP["A game window opened over the settings or the spellbook is in front."] = "游戏窗口与设置或法术书重叠时，游戏窗口显示在最前。"
FG_ZHCN_MAP["The pet frame stays under your player frame."] = "宠物框体现在保持在玩家框体下方。"
FG_ZHCN_MAP["Windows: the tabs at the bottom of the mailbox, merchant, friends and auction house now fit on the screen."] = "窗口：邮箱、商人、好友和拍卖行底部的标签页现在能完整放进屏幕内。"
FG_ZHCN_MAP["Picking an icon for an equipment set or a bank tab: Okay and Cancel stay on the screen."] = "为装备方案或银行标签选图标时：确定与取消按钮保持在屏幕内。"
FG_ZHCN_MAP["Windows open to the right of the Shift, Ctrl and Alt keys."] = "窗口现在会打开在 Shift、Ctrl、Alt 按键右侧。"
FG_ZHCN_MAP["Window scale works now, from 70% to 100%. 100% is the largest size that fits."] = "窗口缩放现已生效（70%–100%），100% 为适配屏幕的最大尺寸。"
FG_ZHCN_MAP["With Debugging on in the app, the addon adds what happens in the game to the debug report."] = "在应用中开启调试后，插件会把游戏内发生的事件写入调试报告。"
FG_ZHCN_MAP["Pet ring: hold your pet's portrait to hide the buttons around it. Hold it again to bring them back. Each character remembers its own choice."] = "宠物环：长按宠物头像隐藏周围按钮，再次长按恢复显示，每个角色独立记忆。"
FG_ZHCN_MAP["A tap on your pet's portrait, or a camera drag that starts there, now goes to the world behind it."] = "点按宠物头像或从头像处拖动镜头，现在会直接作用于背后的游戏世界。"
FG_ZHCN_MAP["Bank: we fixed what made WoW block its own bank window and leave it empty."] = "银行：修复了导致魔兽世界自身银行窗口被拦截并显示空白的问题。"
FG_ZHCN_MAP["Mail: on a nearly square screen, the mailbox gets smaller while a letter is open, so both fit."] = "邮箱：在接近方形的屏幕上打开信件时邮箱会适当缩小，使两者都能完整显示。"
FG_ZHCN_MAP["Spellwheel: hold a spell to move it. Swipes turn the page without picking one up."] = "技能轮盘：长按技能可移动位置，滑动只翻页不会拿起技能。"
FG_ZHCN_MAP["With the ForeverGo spellbook open, tap a wheel slot, then a spell to put it there. Undo takes back the last change."] = "打开 ForeverGo 法术书时，先点一个轮盘槽位再点一个技能即可放入；撤销可撤回上一次修改。"
FG_ZHCN_MAP["Spellwheel page: Sync from Action Bars copies the spells on your action bars to the wheel."] = "技能轮盘页：「从动作条同步」会把动作条上的技能复制到轮盘。"
FG_ZHCN_MAP["Mounts work on the Spellwheel and on quick buttons."] = "坐骑现在可用于技能轮盘和快捷按钮。"
FG_ZHCN_MAP["Random favorite mount: a new button under Go actions in the spellbook."] = "随机偏好坐骑：法术书「Go 动作」下新增按钮。"
FG_ZHCN_MAP["Macros that share a name can each have their own button."] = "同名宏现在也可以分别拥有各自的独立按钮。"
FG_ZHCN_MAP["Reload works while this window is open."] = "设置窗口打开期间也能正常重载界面。"
FG_ZHCN_MAP["Hold Jump to swim up."] = "按住跳跃键可持续上浮游泳。"
FG_ZHCN_MAP["Edit Mode: turn on Vertical layout to stand the stance bar upright."] = "编辑模式：开启「竖排布局」可将姿态栏竖直摆放。"
FG_ZHCN_MAP["Bags, World Map and Professions no longer bring up Blizzard's custom script warning."] = "背包、世界地图和专业技能窗口不再触发暴雪自定义脚本警告。"
FG_ZHCN_MAP["The addon is now called ForeverGo, like the app. Your settings, layout and quick buttons came along."] = "插件现与应用程序统一命名为 ForeverGo，原有设置、布局和快捷按钮全部保留。"
FG_ZHCN_MAP["New ForeverGo settings window: open it from the side rail, the app's quick menu, or /forevergo."] = "全新 ForeverGo 设置窗口：可从侧边齿轮栏、应用快捷菜单或 /forevergo 打开。"
FG_ZHCN_MAP["Spellwheel page: cluster scale, main and spell button size, buttons per row, gaps and 1 to 4 pages, saved per character."] = "技能轮盘页：支持整组缩放、主按钮与技能按钮大小、每排数量、间距和 1–4 页设置，按角色分别保存。"
FG_ZHCN_MAP["Layout page: move, scale and hide HUD elements right in the settings window."] = "布局页：直接在设置窗口内移动、缩放或隐藏 HUD 元素。"
FG_ZHCN_MAP["Buttons and Actions pages: set what each button does and drag spells, items and macros onto the wheel."] = "按钮与动作页：设置每个按钮的功能，并把技能、物品和宏拖到轮盘上。"
FG_ZHCN_MAP["Party page: party frame width, height and border."] = "小队页：设置小队框体宽度、高度和边框。"
FG_ZHCN_MAP["Spell buttons turn red when your target is out of range."] = "目标超出施法距离时，技能按钮会变红提示。"
FG_ZHCN_MAP["Buffs and debuffs sit top right like the controller layout, and a new aura shows its tooltip for a few seconds."] = "增益与减益图标按手柄布局放在右上角，新获得的光环会短暂显示提示。"
FG_ZHCN_MAP["Controller mode: the camera follows the left stick."] = "手柄模式：镜头随左摇杆方向移动。"
FG_ZHCN_MAP["Settings you change here are kept: the app no longer resets them, and it saves before closing the game."] = "在这里修改的设置会被保留：应用不再重置它们，并在关闭游戏前自动保存。"
FG_ZHCN_MAP["Targeting"] = "目标选择"
FG_ZHCN_MAP[' (hidden)'] = '（已隐藏）'
FG_ZHCN_MAP['Change'] = '修改'
FG_ZHCN_MAP["You can't edit the HUD in combat."] = '战斗中不能编辑 HUD。'
FG_ZHCN_MAP['Unsaved layout kept: tap Edit Mode to finish it.'] = '有未保存的布局修改：请再点一次编辑模式完成或放弃。'
FG_ZHCN_MAP["Combat"] = "战斗动作"
FG_ZHCN_MAP["Misc"] = "杂项"

# Captions drawn under the main button for quest steps (enUS binaries define ACCEPT etc. in English).
FG_CONTEXT_CAPTION_OLD = 'local CAPTION = { quest = "Quest", accept = ACCEPT or "Accept", continue = CONTINUE or "Continue", turnIn = "Turn in", reward = "Reward", wait = "Wait" }'
FG_CONTEXT_CAPTION_NEW = 'local CAPTION = { quest = "任务", accept = "接受", continue = "继续", turnIn = "交付", reward = "选奖励", wait = "稍候" }'


def _unescape_lit(raw):
    if raw.startswith("[["):
        return raw[2:-2]
    q = raw[0]
    body = raw[1:-1]
    out = []
    i = 0
    while i < len(body):
        c = body[i]
        if c == "\\" and i + 1 < len(body):
            n = body[i + 1]
            mp = {"n": "\n", "t": "\t", "r": "\r", "\\": "\\", '"': '"', "'": "'"}
            out.append(mp.get(n, "\\" + n if n not in mp else n))
            i += 2
        else:
            out.append(c)
            i += 1
    return "".join(out)


def _quote_lua(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "\\r") + '"'


def _apply_v28_parity_fixes(text, addon_name):
    if addon_name != "ForeverGo_Touch":
        return text
    text = text.replace('local function addPortrait()\n\tlocal nine = hub.NineSlice\n\tif NineSliceUtil and NineSliceUtil.ApplyLayoutByName then NineSliceUtil.ApplyLayoutByName(nine, "PortraitFrameTemplate") end', 'local function addPortrait()\n\tlocal nine = hub.NineSlice\n\tif nine and NineSliceUtil and NineSliceUtil.ApplyLayoutByName then pcall(NineSliceUtil.ApplyLayoutByName, nine, "PortraitFrameTemplate") end\n', 1)
    text = text.replace('\tlocal body = bg:CreateTexture(nil, "BACKGROUND", nil, 1)\n\tbody:SetAtlas("bank-frame-background")\n\tbody:SetHorizTile(true)\n\tbody:SetVertTile(true)\n\tbody:SetAllPoints()\n\tbody:SetAlpha(0.5)\n\tbody:SetDesaturation(0.6)', '\tlocal body = bg:CreateTexture(nil, "BACKGROUND", nil, 1)\n\tbody:SetTexture([[Interface\\Buttons\\WHITE8X8]])\n\tbody:SetVertexColor(0.15, 0.12, 0.09, 0.96)\n\tbody:SetAllPoints()\n\tlocal insetBg = hub:CreateTexture(nil, "BORDER")\n\tinsetBg:SetTexture([[Interface\\Buttons\\WHITE8X8]])\n\tinsetBg:SetVertexColor(0.06, 0.05, 0.04, 0.92)\n', 1)
    text = text.replace('local function build()\n\tif hub then return end', 'local function build()\n\tif hub and column and scroll then return end\n\tif hub then pcall(hub.Hide, hub) end\n\tfor _, page in pairs(pages) do\n\t\tif page.content then pcall(page.content.Hide, page.content) end\n\t\tpage.content = nil\n\tend\n\tcurrent = nil\n\thub, layer, scroll, column = nil, nil, nil, nil\n\tfor i = 1, table.getn(tabs) do tabs[i] = nil end\n', 1)
    text = text.replace('local function layoutTabs()\n\tlocal list = sorted()', 'local function layoutTabs()\n\tif not column or not hub then return end\n\tlocal list = sorted()\n', 1)
    text = text.replace('\tregistered = true\n\tSettings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(page, page.name))', '\tlocal okC, cat = pcall(Settings.RegisterCanvasLayoutCategory, page, page.name)\n\tif not okC or not cat then return end\n\tlocal okA = pcall(Settings.RegisterAddOnCategory, cat)\n\tif okA then registered = true end\nend', 1)
    text = text.replace('local function onRowDown(row)\n\tpressAt, moved = GetTime(), false\n\tpaintTitle(row, true)\nend\n\nlocal function onRowUp(row, button)\n\tpaintTitle(row)', 'local function onRowDown(row)\n\t_fg_qDown = true\n\tpressAt, moved = GetTime(), false\n\tpaintTitle(row, true)\nend\n\nlocal function onRowUp(row, button)\n\t_fg_qDown = false\n\tpaintTitle(row)\n', 1)
    text = text.replace('local _fg_qDown = false\nif scroll.EnableMouse then scroll:EnableMouse(true) end', 'if scroll.EnableMouse then scroll:EnableMouse(true) end', 1)
    text = text.replace('\tlocal down = _fg_qDown\n\tif not (down and (drag or scroll:IsMouseOver())) then drag = nil return end', '\tlocal down = _fg_qDown\n\tif down and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then\n\t\t_fg_qDown, down = false, false\n\tend\n\tif not (down and (drag or scroll:IsMouseOver())) then drag = nil return end', 1)
    text = text.replace('-- questBox: Blizzard\'s tracker is parked on a hidden parent (restoreChrome brings it back) and the quest box takes the rect.\nlocal function parkTracker(frame)\n\tif trackerClip and UnregisterStateDriver then UnregisterStateDriver(trackerClip, "visibility") end\n\tif trackerClip and trackerClip.Hide then trackerClip:Hide() end\n\tif not frame or (ns.CanTouch and not ns.CanTouch(frame)) then return end\n\n\tcaptureChrome(frame)\n\ttrackerHider = trackerHider or CreateFrame("Frame")\n\ttrackerHider:Hide()\n\tframe:SetParent(trackerHider)\nend\n\nlocal function placeTracker(rect)\n\tlocal frame = ObjectiveTrackerFrame\n\tlocal on = ns.On("hud") and ns.On("hudTracker") and not editModeOpen()', '-- questBox: Blizzard\'s tracker is parked on a hidden parent (restoreChrome brings it back) and the quest box takes the rect.\n-- On 1.12.1 the stock tracker is QuestWatchFrame (often reparented by DragonflightUI into DFRL_questframe), not ObjectiveTrackerFrame.\nlocal function fgTrackerFrames()\n\tlocal out = {}\n\tlocal first = ObjectiveTrackerFrame or _G.QuestWatchFrame\n\tif first then out[_fg_len(out) + 1] = first end\n\tlocal dq = _G.DFRL_questframe\n\tif dq and dq ~= first then out[_fg_len(out) + 1] = dq end\n\treturn out\nend\n\nlocal function fgWantTrackerHidden()\n\treturn ns.On("hud") and ns.On("hudTracker") and ns.On("questBox") and not editModeOpen()\nend\n\nlocal function parkTracker(frame)\n\tif trackerClip and UnregisterStateDriver then UnregisterStateDriver(trackerClip, "visibility") end\n\tif trackerClip and trackerClip.Hide then trackerClip:Hide() end\n\ttrackerHider = trackerHider or CreateFrame("Frame")\n\ttrackerHider:Hide()\n\tlocal list = fgTrackerFrames()\n\tif frame and ns.CanTouch and not ns.CanTouch(frame) then\n\t\t-- Still hide conflicting external trackers if our main one is untouchable\n\tend\n\tfor _, f in ipairs(list) do\n\t\tcaptureChrome(f)\n\t\tif f.HookScript and not f._fgTrackSuppressHooked then\n\t\t\tf._fgTrackSuppressHooked = true\n\t\t\tf:HookScript("OnShow", function(self)\n\t\t\t\tif fgWantTrackerHidden() then self:Hide() end\n\t\t\tend)\n\t\tend\n\t\tif f.SetParent and (not ns.CanTouch or ns.CanTouch(f)) then pcall(f.SetParent, f, trackerHider) end\n\t\tif f.Hide then pcall(f.Hide, f) end\n\tend\nend\n\nlocal function restoreParkedTrackers(anchors)\n\tfor _, f in ipairs({ ObjectiveTrackerFrame or _G.QuestWatchFrame, _G.DFRL_questframe }) do\n\t\tif f then restoreChrome(f, anchors and true or false) end\n\tend\nend\n\nlocal function placeTracker(rect)\n\tlocal frame = ObjectiveTrackerFrame or _G.QuestWatchFrame\n\tlocal on = ns.On("hud") and ns.On("hudTracker") and not editModeOpen()', 1)
    text = text.replace('\t\tif _G.Minimap and not _G.ForeverGoMiniMapBar then\n\t\t\tlocal bar = CreateFrame("Frame", "ForeverGoMiniMapBar", UIParent)\n\t\t\tbar:SetWidth(86); bar:SetHeight(24)\n\t\t\tbar:SetFrameStrata("MEDIUM"); bar:SetFrameLevel(_G.Minimap:GetFrameLevel() + 10)\n\t\t\tbar:SetPoint("TOP", _G.Minimap, "BOTTOM", 0, -2)\n\t\t\tlocal function mkMiniBtn(name, icon, ox, fn)\n\t\t\t\tlocal mb = CreateFrame("Button", name, bar)\n\t\t\t\tmb:SetWidth(24); mb:SetHeight(24)\n\t\t\t\tmb:SetPoint("CENTER", bar, "CENTER", ox, 0)\n\t\t\t\tlocal mbg = mb:CreateTexture(nil, "BACKGROUND")\n\t\t\t\tmbg:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\slot_disc]])\n\t\t\t\tmbg:SetVertexColor(0.08, 0.06, 0.05, 0.92)\n\t\t\t\tmbg:SetAllPoints(mb)\n\t\t\t\tlocal mring = mb:CreateTexture(nil, "OVERLAY")\n\t\t\t\tmring:SetTexture([[Interface\\AddOns\\ForeverGo\\Art\\slot_ring]])\n\t\t\t\tmring:SetAllPoints(mb)\n\t\t\t\tlocal mic = mb:CreateTexture(nil, "ARTWORK")\n\t\t\t\tmic:SetPoint("TOPLEFT", mb, "TOPLEFT", 2, -2)\n\t\t\t\tmic:SetPoint("BOTTOMRIGHT", mb, "BOTTOMRIGHT", -2, 2)\n\t\t\t\tif _fg_set_round_icon then _fg_set_round_icon(mic, icon) else mic:SetTexture(icon) end\n\t\t\t\tmb:SetScript("OnClick", fn)\n\t\t\t\treturn mb\n\t\t\tend\n\t\t\tmkMiniBtn("ForeverGoMiniMapBtn", [[Interface\\Icons\\INV_Scroll_03]], -28, function()\n\t\t\t\tif ToggleWorldMap then ToggleWorldMap() end\n\t\t\tend)\n\t\t\tmkMiniBtn("ForeverGoMiniLFTBtn", [[Interface\\Icons\\INV_Helmet_03]], 0, function()\n\t\t\t\tif LFT_Toggle then pcall(LFT_Toggle)\n\t\t\t\telseif _G.DFRLLFTMicroButton and _G.DFRLLFTMicroButton.Click then pcall(_G.DFRLLFTMicroButton.Click, _G.DFRLLFTMicroButton)\n\t\t\t\telseif ToggleLFGParentFrame then ToggleLFGParentFrame() end\n\t\t\tend)\n\t\t\tmkMiniBtn("ForeverGoMiniPvPBtn", [[Interface\\Icons\\INV_BannerPVP_02]], 28, function()\n\t\t\t\tif ShowTWBGQueueMenu then pcall(ShowTWBGQueueMenu)\n\t\t\t\telseif _G.DFRLPvPMicroButton and _G.DFRLPvPMicroButton.Click then pcall(_G.DFRLPvPMicroButton.Click, _G.DFRLPvPMicroButton)\n\t\t\t\telseif ToggleCharacter then ToggleCharacter("HonorFrame") end\n\t\t\tend)\n', '\t\tif _G.Minimap and not _G.ForeverGoMiniMapBar then\n\t\t\tlocal mmw = (_G.Minimap.GetWidth and _G.Minimap:GetWidth()) or 140\n\t\t\tlocal bw, bh, gap = 46, 26, 6\n\t\t\tlocal totalW = bw * 3 + gap * 2\n\t\t\tlocal bar = CreateFrame("Frame", "ForeverGoMiniMapBar", UIParent)\n\t\t\tbar:SetWidth(totalW); bar:SetHeight(bh + 4)\n\t\t\tbar:SetFrameStrata("MEDIUM"); bar:SetFrameLevel(_G.Minimap:GetFrameLevel() + 10)\n\t\t\tbar:SetPoint("TOP", _G.Minimap, "BOTTOM", -6, -6)\n\t\t\tbar:EnableMouse(false)\n\t\t\tlocal function mkMiniBtn(name, label, ox, tipText, fn)\n\t\t\t\tlocal mb = CreateFrame("Button", name, bar)\n\t\t\t\tmb:SetWidth(bw); mb:SetHeight(bh)\n\t\t\t\tmb:SetPoint("CENTER", bar, "CENTER", ox, 0)\n\t\t\t\tmb:EnableMouse(true)\n\t\t\t\tlocal mbg = mb:CreateTexture(nil, "BACKGROUND")\n\t\t\t\tmbg:SetTexture([[Interface\\Buttons\\WHITE8X8]])\n\t\t\t\tmbg:SetVertexColor(0.12, 0.09, 0.06, 0.94)\n\t\t\t\tmbg:SetAllPoints(mb)\n\t\t\t\t-- Simple crisp 4-edge frame\n\t\t\t\tlocal _b1 = mb:CreateTexture(nil, "OVERLAY"); _b1:SetTexture([[Interface\\Buttons\\WHITE8X8]]); _b1:SetVertexColor(0.82, 0.62, 0.24, 1); _b1:SetPoint("TOPLEFT"); _b1:SetPoint("TOPRIGHT"); _b1:SetHeight(2)\n\t\t\t\tlocal _b2 = mb:CreateTexture(nil, "OVERLAY"); _b2:SetTexture([[Interface\\Buttons\\WHITE8X8]]); _b2:SetVertexColor(0.82, 0.62, 0.24, 1); _b2:SetPoint("BOTTOMLEFT"); _b2:SetPoint("BOTTOMRIGHT"); _b2:SetHeight(2)\n\t\t\t\tlocal _b3 = mb:CreateTexture(nil, "OVERLAY"); _b3:SetTexture([[Interface\\Buttons\\WHITE8X8]]); _b3:SetVertexColor(0.82, 0.62, 0.24, 1); _b3:SetPoint("TOPLEFT"); _b3:SetPoint("BOTTOMLEFT"); _b3:SetWidth(2)\n\t\t\t\tlocal _b4 = mb:CreateTexture(nil, "OVERLAY"); _b4:SetTexture([[Interface\\Buttons\\WHITE8X8]]); _b4:SetVertexColor(0.82, 0.62, 0.24, 1); _b4:SetPoint("TOPRIGHT"); _b4:SetPoint("BOTTOMRIGHT"); _b4:SetWidth(2)\n\t\t\t\tlocal mt = mb:CreateFontString(nil, "OVERLAY")\n\t\t\t\tmt:SetFont(STANDARD_TEXT_FONT or "Fonts\\\\FRIZQT__.TTF", 12, "OUTLINE")\n\t\t\t\tmt:SetPoint("CENTER", mb, "CENTER", 0, 0)\n\t\t\t\tmt:SetTextColor(1, 0.88, 0.55)\n\t\t\t\tmt:SetText(label)\n\t\t\t\tmb:SetScript("OnEnter", function() GameTooltip:SetOwner(mb, "ANCHOR_BOTTOMLEFT"); GameTooltip:SetText(tipText); GameTooltip:Show() end)\n\t\t\t\tmb:SetScript("OnLeave", function() GameTooltip:Hide() end)\n\t\t\t\tmb:SetScript("OnClick", fn)\n\t\t\t\treturn mb\n\t\t\tend\n\t\t\tmkMiniBtn("ForeverGoMiniMapBtn", "地图", -(bw + gap), "打开世界地图", function()\n\t\t\t\tif ToggleWorldMap then ToggleWorldMap() end\n\t\t\tend)\n\t\t\tmkMiniBtn("ForeverGoMiniLFTBtn", "组队", 0, "查找组队 / 副本队列", function()\n\t\t\t\tif LFT_Toggle then pcall(LFT_Toggle)\n\t\t\t\telseif _G.DFRLLFTMicroButton and _G.DFRLLFTMicroButton.Click then pcall(_G.DFRLLFTMicroButton.Click, _G.DFRLLFTMicroButton)\n\t\t\t\telseif ToggleLFGParentFrame then ToggleLFGParentFrame() end\n\t\t\tend)\n\t\t\tmkMiniBtn("ForeverGoMiniPvPBtn", "战场", bw + gap, "战场 / PvP 排队", function()\n\t\t\t\tif ShowTWBGQueueMenu then pcall(ShowTWBGQueueMenu)\n\t\t\t\telseif _G.DFRLPvPMicroButton and _G.DFRLPvPMicroButton.Click then pcall(_G.DFRLPvPMicroButton.Click, _G.DFRLPvPMicroButton)\n\t\t\t\telseif ToggleCharacter then ToggleCharacter("HonorFrame") end\n\t\t\tend)\n', 1)
    if 'insetBg:ClearAllPoints()' not in text:
        text = text.replace('\tlocal inset = CreateFrame("Frame", nil, hub, "InsetFrameTemplate")\n\tinset:SetPoint("TOPLEFT", INSET, -TOP)\n\tinset:SetPoint("BOTTOMRIGHT", -INSET, INSET)', '\tlocal inset = CreateFrame("Frame", nil, hub, "InsetFrameTemplate")\n\tinset:SetPoint("TOPLEFT", INSET, -TOP)\n\tinset:SetPoint("BOTTOMRIGHT", -INSET, INSET)\n\tinsetBg:ClearAllPoints()\n\tinsetBg:SetPoint("TOPLEFT", inset, "TOPLEFT", 2, -2)\n\tinsetBg:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -2, 2)\n', 1)
    if 'local _fg_qDown = false' not in text:
        text = text.replace('local pressAt, moved, drag = 0, false, nil', 'local pressAt, moved, drag = 0, false, nil\nlocal _fg_qDown = false', 1)
    if 'restoreParkedTrackers(false)' not in text:
        text = text.replace('\tif boxed and ns.On("questBox") then return parkTracker(frame) end', '\tif boxed and ns.On("questBox") then return parkTracker(frame) end\n\trestoreParkedTrackers(false)', 1)
    if 'restoreParkedTrackers(true)' not in text:
        text = text.replace('\tif ObjectiveTrackerFrame then restoreChrome(ObjectiveTrackerFrame, true) end', '\tif ObjectiveTrackerFrame then restoreChrome(ObjectiveTrackerFrame, true) end\n\trestoreParkedTrackers(true)', 1)
    return text


def apply_zhCN_literals(text, addon_name, tokenize_fn):
    # Force built-in STRINGS zhCN tables on enUS Turtle WoW binaries.
    if addon_name == "ForeverGo_Touch":
        text = text.replace(
            'local code = locale or (GetLocale and GetLocale()) or "enUS"\n\treturn STRINGS[ALIASES[code] or code] or STRINGS.enUS',
            'local code = "zhCN"\n\treturn STRINGS.zhCN',
            1,
        )
        text = text.replace("local T = Book.Strings()", 'local T = Book.Strings("zhCN")', 1)
    elif addon_name == "ForeverGo_Fishing":
        text = text.replace(
            'local code = GetLocale and GetLocale() or "enUS"',
            'local code = "zhCN"',
            1,
        )

    # Main button quest captions (Context.lua).
    text = text.replace(FG_CONTEXT_CAPTION_OLD, FG_CONTEXT_CAPTION_NEW, 1)
    text = text.replace('{ header = "Master" }', '{ header = "总开关" }', 1)
    text = text.replace('ui.Button("Close",', 'ui.Button("关闭",')

    # Pickup/interact chain:
    # - When ClassicAPI is loaded into WoW.exe (_fg_isClassicAPI()), restore upstream's exact bit19 rule so
    #   Android lays its transparent USE overlay over the main button and sends CTRL-SHIFT-F1, which native
    #   SetOverrideBinding maps to native INTERACTTARGET (C_PlayerInteractionManager.InteractUnit("anyinteract")).
    #   When a window (e.g. loot frame) is open, Android hides USE by itself and clicks fall to Context PostClick.
    # - Pure 1.12 without ClassicAPI: keep v26 behavior (USE overlay only for fishing), because 1.12 has no
    #   INTERACTTARGET / softinteract and Android's chord otherwise lands on nothing.
    if addon_name == "ForeverGo":
        text = text.replace(
            'and (kind == "interact" or kind == "fishing" or not ns.Context and select(2, pcall(UnitExists, "softinteract")) == true))',
            'and (kind == "fishing" or (_fg_isClassicAPI and _fg_isClassicAPI() and (kind == "interact" or (not ns.Context and select(2, pcall(UnitExists, "softinteract")) == true)))))',
            1,
        )

    if addon_name == "ForeverGo_Touch":
        # Rail OnUpdate: use pure rect hit test (mouse capture by a child button makes IsMouseOver unreliable),
        # extend touch-drag idle window to 1.5s now that IsMouseButtonDown is tracked natively by Compat.
        text = text.replace(
            "\tlocal down = realDown or (_fg_railDown and (now - _fg_railMoveT) < 0.35)\n",
            "\tlocal down = realDown or (_fg_railDown and (now - _fg_railMoveT) < 1.5)\n",
            1,
        )
        text = text.replace(
            "\tapi.RailTrack(down, scroll:IsMouseOver(), y)\nend)",
            "\tlocal sl, sr, st, sb = scroll:GetLeft(), scroll:GetRight(), scroll:GetTop(), scroll:GetBottom()\n"
            "\tlocal over = false\n"
            "\tif sl and sr and st and sb then\n"
            "\t\tlocal k = (scroll:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)\n"
            "\t\tover = x >= sl * k and x <= sr * k and y >= sb * k and y <= st * k\n"
            "\tend\n"
            "\tapi.RailTrack(down, over, y)\nend)",
            1,
        )
        # Entry buttons forward mouse wheel (and two-finger scroll) to rail scroll.
        text = text.replace(
            'onRelease(button)\n\tbutton:HookScript("OnMouseDown", function(_, mouse) if mouse == "RightButton" then startLift(spec.id) end end)',
            'onRelease(button)\n\tbutton:EnableMouseWheel(true)\n\tbutton:SetScript("OnMouseWheel", function(_, delta)\n\t\tapi.RailScrollTo((scroll:GetVerticalScroll() or 0) - (delta or 0) * ns.Dp(RAIL.size + RAIL.gap))\n\tend)\n\tbutton:HookScript("OnMouseDown", function(_, mouse) if mouse == "RightButton" then startLift(spec.id) end end)',
            1,
        )


        # GoActions: 1.12 MinimapZoomIn / MinimapZoomOut fallback (Minimap.ZoomIn is a retail field).
        if 'local zoom = secureButton("ForeverGoMinimapZoom", "click")' in text and "_fg_112_minimap_zoom" not in text:
            a = text.index('zoom:SetScript("PreClick", function(self, _, down)')
            b = text.index('ns.Listen("PLAYER_ENTERING_WORLD"', a)
            new_zoom = (
                '-- _fg_112_minimap_zoom\n'
                'zoom:SetScript("PreClick", function(self, _, down)\n'
                '\tif down or InCombatLockdown() then return end\n'
                '\tlocal zIn = (Minimap and Minimap.ZoomIn) or _G.MinimapZoomIn\n'
                '\tlocal zOut = (Minimap and Minimap.ZoomOut) or _G.MinimapZoomOut\n'
                '\tif not zIn or not zOut then return end\n'
                '\tlocal level, levels = call(Minimap.GetZoom, Minimap), call(Minimap.GetZoomLevels, Minimap)\n'
                '\tif level and levels then\n'
                '\t\tif level >= levels - 1 then zoomingIn = false elseif level <= 0 then zoomingIn = true end\n'
                '\telse\n'
                '\t\tzoomingIn = not zoomingIn\n'
                '\tend\n'
                '\tself:SetAttribute("clickbutton", zoomingIn and zIn or zOut)\n'
                'end)\n'
            )
            text = text[:a] + new_zoom + text[b:]
            text = text.replace(
                'if not InCombatLockdown() and Minimap and Minimap.ZoomIn and not zoom:GetAttribute("clickbutton") then zoom:SetAttribute("clickbutton", Minimap.ZoomIn) end',
                'if not InCombatLockdown() then local zIn = (Minimap and Minimap.ZoomIn) or _G.MinimapZoomIn; if zIn and not zoom:GetAttribute("clickbutton") then zoom:SetAttribute("clickbutton", zIn) end end',
                1,
            )
        # GoActions consumables: pure-1.12 fallback classifies heal/mana via item tooltip when spell description is unavailable.
        if "local heal, mana = pools(spellID)" in text and "_fg_itemPools" not in text:
            text = text.replace(
                "local heal, mana = pools(spellID)",
                "local heal, mana = pools(spellID)\n\t\t\tif not heal and not mana and _G._fg_itemPools then local fh, fm = _G._fg_itemPools(id); heal, mana = fh, fm end",
                1,
            )

    text = _apply_v28_parity_fixes(text, addon_name)

    STRUCT_KEYS = {
        "frame", "id", "key", "type", "kind", "point", "relPoint", "strata", "layer",
        "template", "font", "texture", "icon", "command", "macrotext", "macro", "name",
    }
    # Only exclude structural keys (NOT "name" -- labels use name= and ids use id=/frame=).
    STRUCT_KEYS.discard("name")
    # Protect GoActions ASCII macro short ids (field 2 of { group, short, label, icon }) -- macro names
    # are capped at 16 BYTES in WoW 1.12 and must stay ASCII; only labels (field 3) get translated.
    protected = {}
    def _protect_short(m):
        key = "__FG_SHORT_%d__" % (len(protected) + 1)
        protected[key] = m.group(2)
        return m.group(1) + '"' + key + '"' + m.group(3)
    if "function api.MacroName(short)" in text:
        import re as _re
        text = _re.sub(r'^(\s*\{\s*"[^"]*"\s*,\s*)"([^"]+)"(\s*,\s*")', _protect_short, text, flags=_re.M)

    tokens = list(tokenize_fn(text))
    out = []
    for i, (kind, tok) in enumerate(tokens):
        if kind == "str":
            # Skip when directly assigned to a structural identifier field (e.g. frame = "Character").
            j = i - 1
            while j >= 0 and tokens[j][0] == "ws":
                j -= 1
            assigned_to_struct = False
            if j >= 0 and tokens[j][1] == "=":
                j -= 1
                while j >= 0 and tokens[j][0] == "ws":
                    j -= 1
                if j >= 0 and tokens[j][0] == "id" and tokens[j][1] in STRUCT_KEYS:
                    assigned_to_struct = True
            val = _unescape_lit(tok)
            rep = None if assigned_to_struct else FG_ZHCN_MAP.get(val)
            if rep is not None and rep != val:
                out.append(_quote_lua(rep))
                continue
        out.append(tok)
    result = "".join(out)
    for k, v in protected.items():
        result = result.replace(k, v)
    return result
