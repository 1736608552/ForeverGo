# ForeverGo 全功能对照文档（1.18.1 移植版 vs 原版 racha/ForeverGo）

> 适用版本：**`addon-v27`（插件热更包）+ 可选 `ForeverGo-Interact-Bridge`（拾取/交互原版机制桥接包）**  
> 上游对照基线：`racha/ForeverGo`（ForeverGo 四件套 Beta 6 / `0.7.0` 全量 Lua + 安卓 Kotlin 触控层 + `ForeverGo_Controller`）  
> 移植目标客户端：Turtle WoW `1.18.1`（底层为 **WoW 1.12.1** 引擎 + Lua 5.0.3），渲染层 DXVK `2.4.1`，无 VanillaFixes。

---

## 图例与两种运行环境

| 标记 | 含义 |
|---|---|
| ✅ | 已实现，功能与原版一致（或等价实现） |
| 🟡 | 部分实现 / 可用但有差异（例如外观回退、缺少现代客户端专有参数或交互细节不同） |
| ❌ | 未实现 / 受 1.12 引擎硬限制无法实现（桥接包也补不了的会明确注明） |

**文档里区分两种运行环境**（不装桥接包也能用 v27 全部插件功能，不会报错回退）：

- **纯 1.12 环境**：只解压插件到 `Interface/AddOns/`，不改游戏目录任何 DLL。能跑轮盘、网格、法术书、背包、HUD、GoActions、坐骑、任务框等全部 Lua 功能；隔空右键尸体/软交互受 1.12 引擎限制（用长按尸体 0.5 秒原生右键，或拾取窗开后一键全拿）。
- **装桥接包环境（推荐）**：在游戏根目录放入官方原版 `ClassicAPI v1.27.9` + 免 VanillaFixes 代理 `d3d9.dll`。补齐引擎原生 `softinteract` / `anyinteract` / `INTERACTTARGET` / `SetOverrideBinding` / `InteractUnit` / 坐骑识别等现代接口，**一键拾取/交互按键恢复原版工作方式**。

---

## 一、先看结论：原版拾取键到底是怎么用的，v27 怎么改回原版

### 1.1 原版全链路（已从上游源码逐行核对）

原版点一下主按钮拾取尸体/对话 NPC 的链路是 **6 步串联**，缺一不可：

1. **主按钮变成“拾取 / 交互”图标**：`ForeverGo_Touch/Context.lua` 判定当前主按钮类型 `kind == "interact"`（锁定目标可拾取/可交互，或软交互目标在射程内），把主按钮图标设为拾取图标并去掉攻击属性。
2. **信标灯亮第 19 位**：`ForeverGo/Beacon.lua` 的 `encode()` 写入 `put(19, kind == "interact" or kind == "fishing" or UnitExists("softinteract"))`。
3. **安卓在主按钮正上方盖透明 `USE` 按键**：`WowTouchLayer.kt` 第 247 行判断 `beacon.interact && (fishing || !beacon.window) && !beacon.edit` 为真时显示 `USE` 层，`useBounds()` 把它精确对齐主按钮矩形。
4. **手指点下去发组合键而不是鼠标点击**：`KeyButtonsView.kt` 第 96 行：`button == KeyButton.USE` 时 `sink.tap(chord)`。`USE` 的组合键是 **`CTRL-SHIFT-F1`**（`TouchSpec.kt`）；如果当前处于钓鱼状态（payload flags bit3=8）则改发 **`CTRL-SHIFT-F8`**。
5. **插件通过原生覆盖绑定接住组合键**：`ForeverGo/ForeverGo.lua` 第 5、13 行 `BINDINGS = { {"CTRL-SHIFT-F1","INTERACTTARGET"}, {"CTRL-SHIFT-F3","TOGGLEAUTORUN"} }`，用原生 `SetOverrideBinding(owner, true, key, cmd)` 把 `CTRL-SHIFT-F1` 绑定到引擎原生命令 `INTERACTTARGET`（优先级覆盖绑定，不破坏玩家自己的按键表）。
6. **引擎执行 `INTERACTTARGET` → 原生右键交互**：在现代客户端/ClassicAPI 下，`INTERACTTARGET` 调用 `C_PlayerInteractionManager.InteractUnit("anyinteract")`：优先与锁定且可交互的目标交互，否则与镜头前方软交互目标（`softinteract`）交互；**对只能攻击的敌对目标不会发起攻击**。尸体直接打开拾取/自动拾取进包（`autoLoot` 默认开启），NPC 直接对话/开店，草药矿点箱子直接采集。

钓鱼主按钮同理：主按钮是钓鱼图标时 `Beacon` bit19 也为 1，安卓盖 `USE` 层发 `CTRL-SHIFT-F8`；`ForeverGo_Fishing/Button.lua` 把 `CTRL-SHIFT-F8` 在抛竿态绑定到钓鱼宏按钮、鱼竿抛出后在收竿态绑定到原生 `INTERACTTARGET`（提竿收鱼）。

### 1.2 v26 为什么点了没反应，v27 改了什么

| 环节 | v26（旧版） | v27（本次修复） |
|---|---|---|
| 游戏内 `softinteract` / `anyinteract` / 原生 `INTERACTTARGET` / 原生 `SetOverrideBinding` | 1.12 引擎没有；无 VanillaFixes，ClassicAPI 未加载 | **可选桥接包**：自研代理 `d3d9.dll`（18 个导出全部 EAT forwarder 转发到改名后的 `d3d9_real.dll`，渲染零跳转损耗）自动拉起官方 `ClassicAPI v1.27.9`，**免 VanillaFixes、免重装 APK** |
| Beacon bit19 | 只在 `kind == "fishing"` 或极窄条件亮，且安卓 `USE` 层可能抢主按钮触摸 | **装桥接包（检测到 ClassicAPI）时完全恢复上游原版 bit19 公式**；未装桥接包保持不盖 `USE` 层，直接点插件主按钮，无回归 |
| `SetOverrideBinding` shim | 把 `INTERACTTARGET` 转成自定义代理按钮绑定，丢失原生交互语义 | **ClassicAPI 下保留原生 `SetOverrideBinding` 不覆盖**，`ForeverGo.lua` 原生覆盖绑定直接生效；钓鱼收竿键 `CTRL-SHIFT-F8` 直接绑原生 `INTERACTTARGET` |
| 软交互范围手感 | 无 | ClassicAPI 下自动设 `SoftTargetInteract = 3`（纯 1.12 默认 1 只在手柄模式生效，设为 3 触控也生效），软目标前方锥角 `Arc = 1`；可用 `/console SoftTargetInteractArc 2` 再放宽到全屏 |
| 主按钮交互兜底 `_fg_performInteract` | 部分接口对原生半张表误判 | 拾取窗开着 → 倒序 `LootSlot` 一键全拿（纯 1.12 永远可用）；ClassicAPI 下 → `InteractUnit("anyinteract")` 原生交互；再退 Interact.dll / UnitXP 插件；纯 1.12 无 DLL 时明确屏幕提示长按 0.5 秒原生右键 |
| 职业色/技能误攻击 | 点敌对目标变攻击 | 交互路径统一走 `anyinteract`，**只交互不攻击** |

### 1.3 桥接包安装与卸载（一次性，约 30 秒）

**安装**（全程先彻底退出游戏并杀掉 App 进程）：
1. 进入游戏根目录 `内部存储/Capybara 1.18.1/`（有 `WoW.exe`，Wine 盘符为 `G:\`）。
2. 把原 `d3d9.dll` **重命名**为 `d3d9_real.dll`。
3. 解压 `ForeverGo-Interact-Bridge-addon-v27.zip`，把里面的 `d3d9.dll` 与 `ClassicAPI.dll` 放进游戏根目录（此时目录里有 `WoW.exe`、`d3d9_real.dll`、`d3d9.dll`、`ClassicAPI.dll` 四个文件）。
4. 启动 App 进游戏。聊天框输入 **`/fginteract status`** 验证：显示 `ClassicAPI: 已加载 (v=12709)`、`原生 INTERACTTARGET 可用: 是` 即成功。

**还原/卸载**：删掉根目录新的 `d3d9.dll` 和 `ClassicAPI.dll`，把 `d3d9_real.dll` 改回 `d3d9.dll` 即可，与游戏完全解耦。  
**安全校验**：包内 `ClassicAPI.dll` 为官方原版未修改二进制（4,945,920 字节，SHA256 `d83a52d0…b5bc506`），CI 自动下载并核对哈希、验证 x86 PE32 导出含 `Load`；代理 DLL 自动验证 18 个 `d3d9_real.*` forwarder 与 `KERNEL32.dll` 导入表。

### 1.4 拾取与交互逐项对照表

| 功能点 | 状态（纯 1.12 / 桥接包） | 说明与源码依据 |
|---|---|---|
| 主按钮根据目标变为拾取/交互图标（`Context.lua`） | ✅ / ✅ | 拾取/交互目标时 `Context` 切换 `kind="interact"`、替换图标并在 `PreClick` 清除攻击属性 |
| 安卓在主按钮上盖透明 `USE` 层并精确对齐（`WowTouchLayer.kt:247,253`） | 🟡 主动不盖 / ✅ 原版一致 | 纯 1.12 不盖是刻意保留直点插件按钮；桥接包环境恢复上游原版条件 `beacon.interact && (fishing \|\| !beacon.window) && !beacon.edit` |
| `USE` 层发送 `CTRL-SHIFT-F1` / 钓鱼时 `CTRL-SHIFT-F8`（`TouchSpec.kt`） | ✅ / ✅ | 你的 APK 本身就有这套上游按键逻辑，无需改 APK |
| 原生 `SetOverrideBinding` 优先级覆盖绑定 | 🟡 Lua shim 模拟 / ✅ 引擎原生 | 桥接包保留 ClassicAPI 原生 `SetOverrideBinding`，不被 Lua shim 替换 |
| `CTRL-SHIFT-F1` → `INTERACTTARGET` 一键隔空拾取/对话/采集 | ❌ 隔空不可 / ✅ 可用 | 纯 1.12 引擎 C 层无“右键指定单位”API；桥接包由 ClassicAPI 注入原生 `INTERACTTARGET` 补齐 |
| 拾取窗口已打开时点主按钮一键全拿 | ✅ / ✅ | `_fg_performInteract` 检测 `GetNumLootItems()>0` 时倒序 `LootSlot`；同时开启 `autoLootDefault` 自动拾取 |
| 点敌对目标只交互不误攻击 | ✅ / ✅ | `InteractUnit("anyinteract")` + Context `PreClick` 清 `type` |
| 软目标前方自动感应（软准星交互） | ❌ / ✅ | 依赖引擎 `softinteract` token 与 `SoftTargetInteract` CVar，ClassicAPI 提供 |
| 钓鱼一键抛竿 / 再抛一竿 / 咬钩震动 / 提竿收鱼 | ✅ / ✅ | 抛竿走法术 7620/钓鱼宏，收竿在桥接包下走原生 `INTERACTTARGET`；咬钩震动由 `Bite.lua` 翻转 Beacon bit16 触发手机震动 |

---

## 二、Beacon 像素信标通信（安卓 App 感知游戏 UI 的通道）

实现文件：`ForeverGo/Beacon.lua`（把 25 个状态位编码进屏幕上一条 56 像素行的 RGB 值，`G` + version 3 + 校验和，与安卓 `BeaconLine` 解码器协议一致）。  
v27 修改：全部状态位逻辑沿用上游，仅 bit19 按是否加载 ClassicAPI 分支处理。

### 2.1 状态位 bit 0–24 逐项对照

| 位 | Kotlin 读取字段（`BeaconState.kt`） | 上游含义 | v27 状态 | 说明 |
|---|---|---|---|---|
| 0 | `session` | 当前为触控会话（`ForeverGo_Touch` 而非手柄插件） | ✅ | `ns.Session()` |
| 1 | `window` | 有停靠窗口或背包或法术书打开 | ✅ | 安卓据此隐藏摇杆并把触摸视为点 UI |
| 2 | `uiHover` | 指针/手指悬停在 ForeverGo 界面元素上 | ✅ | `hover` |
| 3 | `typing` | 正在聊天输入框打字 | ✅ | 安卓据此显示/避让虚拟键盘 |
| 4 | `edit` | Edit Mode 编辑模式开启 | ✅ | 包含插件编辑模式与原生编辑模式 |
| 5 | `padUi` | 手柄 UI 模式 | ✅ | `gamepadUI()`；纯触控为 false |
| 6 | `combat` | 战斗状态 | 🟡 上游也固定 false | 上游明确注释“战斗状态不发往游戏外，防作弊边界”，原版同样恒 false |
| 7 | `lowHp` | 低血量 | 🟡 上游也固定 false | 同上，原版恒 false（非移植缺失） |
| 8 | `noPad` | 系统未识别到手柄 | ✅ | `ns.Session() and noPad()` |
| 9 | `cursorItem` | 鼠标光标上拿着物品/法术/宏 | ✅ | `GetCursorInfo() ~= nil`（Compat 提供 `GetCursorInfo`） |
| 10–15 | `dockRight` | 6 位编码左侧面板/背包/法术书右边缘位置（0..63 归一化） | ✅ | 安卓据此让摇杆/按键避开左侧抽屉面板 |
| 16 | `alert` | 提醒闪烁翻转位（含钓鱼咬钩提醒） | ✅ | 每次提醒翻转一次，安卓计数触发一次震动 |
| 17–18 | `kind`（bits17<<1 \| bit18） | 提醒类型编码（0 普通 / 1 钓鱼咬钩 / 2 高优先级等） | ✅ | `alertKind` 低位与高位，与 `BeaconState.kind` 公式一致 |
| 19 | `interact` | 主按钮处于可交互/拾取或钓鱼态 | ✅ 桥接包 / 🟡 纯 1.12 | 桥接包下恢复上游原版公式；纯 1.12 下钓鱼态正常置位，`interact` 类不盖 USE 层（改点插件主按钮） |
| 20 | `hub` | 设置中心 Hub 打开中 | ✅ | `ns.Hub.IsOpen()`；`beacon.window = bit1 \|\| bit20` |
| 21 | `dirty` | Hub 设置有改动尚未写入 SavedVariables | ✅ | `ns.IsDirty()`，供安卓日志诊断用 |
| 22 | `press` | 触控按钮按下翻转位（提供按键震动反馈） | ✅ | 点 ForeverGo 按钮时手机按原版节奏震动 |
| 23 | `error` | 技能释放失败/红字报错翻转位 | ✅ | 触发手机双击震动反馈（上游有意设计的唯一战斗相关反馈位） |
| 24 | `reload` | 模式切换或 Edit Mode 保存后请求重载 UI | ✅ | 安卓收到后发送 `RELOAD`（重载界面而非重启游戏） |
| 25 | `SHOWN` | UI 是否可见（电影/过场动画隐藏 UI 时清 0） | ✅ | 第 25 位由 `lineCells` 层编码，安卓据此在过场动画时不误判状态 |

### 2.2 附加 payload（11 字节状态扩展，`BeaconUi`）对照

| payload 字节位 | 含义 | v27 状态 |
|---|---|---|
| flags bit0（1） | 正在播放过场动画（movie） | ✅ |
| flags bit1（2） | 编辑框/键盘焦点矩形有效 | ✅ |
| flags bit2（4） | 主按钮/USE 矩形有效（配合 bit1 组成 `flags & 6 == 4`） | ✅ |
| flags bit3（8） | 钓鱼模式开启（安卓 USE 键改发 `CTRL-SHIFT-F8`） | ✅ |
| flags bit4（16） | 聊天框展开态 | ✅ |
| flags bit5（32） | 强震动反馈标记（`Haptics.lua` 强震动） | ✅ |
| 其余字节 | 矩形坐标（left/top/right/bottom 各 16 位定点数）+ 菜单点击计数 byte9 + 钓鱼页点击计数 byte10 | ✅ |

---

## 三、安卓设置项（`TouchOption`）与显示模式核对

### 3.1 你的 APK 与上游设置项是否一致

核对结果：上游 `TouchSettings.kt` 的 `TouchOption` 枚举共 **60 项**（`OVERLAY` 安卓层开关 13 项 + `ADDON` 插件侧设置 47 项），你的 APK 中这 **60 项全部存在**，另外多出的 3 项只是调试报告附加字段。  
因此**功能差距不在安卓设置开关数量**，而在 1.12 游戏内对应的接口与 UI 面板。

### 3.2 60 项 `TouchOption` 对照表（按上游顺序）

| # | 键名 | 默认 | 归属 | v27 状态 | 备注 |
|---|---|---|---|---|---|
| 1 | `stick` | 开 | 摇杆(安卓) | ✅ | 虚拟移动摇杆，发方向键/WASD 组合 |
| 2 | `stickAutoRun` | 开 | 摇杆(安卓) | ✅ | 上推锁自动奔跑（配合 `CTRL-SHIFT-F3` → `TOGGLEAUTORUN`） |
| 3 | `stickLock` | 关 | 摇杆(共享) | ✅ | 摇杆位置锁定（防拖动改位置） |
| 4 | `mic` | 开 | 覆盖层 | ✅ | 语音按钮开关（1.12 内置语音聊天需服务端支持） |
| 5 | `kbSwipe` | 开 | 覆盖层 | ✅ | 键盘滑动调出手势 |
| 6 | `wheel` | 开 | 轮盘(共享) | ✅ | 技能轮盘总开关 |
| 7 | `addonUi` | 开 | 插件总开关(APP) | ✅ | App 侧总控插件 UI；即使关掉也能从 App 快捷菜单恢复 |
| 8 | `dockLeft` | 开 | 窗口 | ✅ | 左侧停靠面板布局 |
| 9 | `oneWindow` | 开 | 窗口 | ✅ | 单窗口模式（同时只开一个左侧面板） |
| 10 | `windowScale` | 1.0 | 窗口 | ✅ | 窗口缩放 0.7–1.0（1.12 `SetScale` 由 Compat 模拟/原生出效果） |
| 11 | `dim` | 开 | 窗口 | ✅ | 窗口打开时背景压暗遮罩 |
| 12 | `dimAlpha` | 0.35 | 窗口 | ✅ | 压暗不透明度 |
| 13 | `bigClose` | 开 | 窗口 | ✅ | 大号关闭按钮（触屏友好） |
| 14 | `winCharacter` | 开 | 窗口改造 | ✅ | 角色面板触控布局适配（由 `Windows.lua`/`Hud.lua` 接管框体缩放与位置） |
| 15 | `winSpells` | 开 | 窗口改造 | 🟡 | 1.12 法术书帧结构与现代不同；优先用 ForeverGo 自带触控法术书（`Spellbook.lua`），原生技能训练师窗口仍用 1.12 原版外观微调 |
| 16 | `winMap` | 开 | 窗口改造 | 🟡 | 1.12 地图框体名与现代不同，`Windows.lua` 按 1.12 框体名映射停靠；地图内部交互仍为 1.12 原生 |
| 17 | `winSocial` | 开 | 窗口改造 | ✅ | 社交/好友/公会面板停靠适配 |
| 18 | `winGroup` | 开 | 窗口改造 | ✅ | 队伍/团队面板适配 |
| 19 | `winCollections` | 开 | 窗口改造 | 🟡 | 1.12 无现代“收藏”大面板（坐骑玩具宠物合集）；ForeverGo 内嵌坐骑/物品页可用，原生 Collections 面板不存在 |
| 20 | `winNpc` | 开 | 窗口改造 | ✅ | 商人/对话 NPC 窗口停靠适配 |
| 21 | `winBank` | 开 | 窗口改造 | ✅ | 银行窗口适配（配合合并背包） |
| 22 | `winMenus` | 开 | 窗口改造 | ✅ | 游戏菜单等菜单框适配 |
| 23 | `winOther` | 开 | 窗口改造 | 🟡 | 上游识别的现代专有窗口在 1.12 不存在时自动跳过 |
| 24 | `bags` | 开 | 背包 | ✅ | 合并背包总开关（`Bags.lua`） |
| 25 | `combinedBags` | 开 | 背包(共享) | ✅ | 合并所有背包格为一个网格；关闭则分列背包框 |
| 26 | `bagScale` | 1.5 | 背包 | ✅ | 背包图标缩放 1.0–2.6 |
| 27 | `hud` | 开 | HUD | ✅ | ForeverGo 触控 HUD 总开关（`Hud.lua`） |
| 28 | `hudTracker` | 开 | HUD | ✅ | 追踪框（任务/小地图追踪）位置纳入 HUD 布局 |
| 29 | `questBox` | 开 | HUD | ✅ | ForeverGo 任务追踪框（`Quests.lua`），使用任务接口补齐后正常显示任务名/目标进度/可交状态 |
| 30 | `hudMinimap` | 开 | HUD | ✅ | 小地图纳入 HUD 布局（可用编辑模式拖动/缩放） |
| 31 | `hudBuffs` | 开 | HUD | 🟡 | 1.12 `BuffButton` 结构与现代 `AuraButton` 不同，buff 框位置/图标显示可用，部分现代增益边框样式回退 |
| 32 | `hudChat` | 开 | HUD | ✅ | 聊天框纳入 HUD 布局 |
| 33 | `hudMicroMenu` | 开 | HUD | 🟡 | 1.12 微缩菜单按钮数量比现代少（无商城/收藏/LFD），已有的按钮正常排布 |
| 34 | `chatPreview` | 开 | 聊天预览 | ✅ | 不打字时聊天框缩成几行（`Chat.lua`） |
| 35 | `chatPreviewLines` | 3 | 聊天预览 | ✅ | 预览行数 1–8 |
| 36 | `beacon` | 开 | 信标 | ✅ | Beacon 像素信标输出开关 |
| 37 | `wheelFold` | 关 | 轮盘 | ✅ | 轮盘折叠/展开 |
| 38 | `wheelRow3Hide` | 开 | 轮盘 | ✅ | 自动隐藏空位第三排按钮 |
| 39 | `wheelEmptyFade` | 开 | 轮盘 | ✅ | 空槽半透明淡化 |
| 40 | `quickButtons` | 开 | 快捷按钮 | ✅ | 轮盘快捷按钮簇（`Buttons.lua`） |
| 41 | `petCluster` | 开 | 宠物条 | ✅ | 宠物控制按钮簇（攻击/跟随/停留/被动等 1.12 原生接口都有） |
| 42 | `hudHideBars` | 开 | HUD | ✅ | HUD 开启时隐藏原生底部动作条 |
| 43 | `hudUnitFrames` | 开 | HUD | 🟡 | 目标/玩家/小队框体在 1.12 的框体层级与现代不同，支持位置与缩放接管，部分现代单位框细节（如现代状态条分段材质）回退为 1.12 原生条 |
| 44 | `winSideFit` | 开 | 窗口 | ✅ | 侧栏宽度自适应屏幕（上限 60% 宽） |
| 45 | `itemMenu` | 开 | 背包 | 🟡 | 双击物品打开上下文菜单（`ItemMenu.lua`）：1.12 无 `MenuUtil.CreateContextMenu` 时用自绘回退菜单；销毁/装备/使用/拆包等操作可用，依赖 `C_Item` 已补齐字段 |
| 46 | `touchStyle` | 开 | 风格 | 🟡 | 触控材质风格：因 1.12 客户端 MPQ 不含现代图集（`C_Texture.GetAtlasInfo` 返回 nil），使用内置 `.tga` 材质与纯色回退外观，布局与点击区域不变 |
| 47 | `padStyle` | 开 | 风格 | 🟡 | 手柄风格按钮图标：1.12 无现代手柄按键提示材质，显示内置/文字键位提示 |
| 48 | `feelTargeting` | 开 | 手感(共享) | ✅ | 手感优化-目标选择 CVar（装桥接包后开启原生软目标 `SoftTargetInteract=3` 更顺滑；纯 1.12 写 Config.wtf 常规目标 CVar） |
| 49 | `feelCamera` | 开 | 手感(共享) | ✅ | 镜头手感 CVar（`cameraDistanceMaxZoomFactor` 等在 1.12 均支持） |
| 50 | `autoLoot` | 开 | 手感(共享) | ✅ | 自动拾取开关（v27 同步 `autoLootDefault`，并在纯 1.12 默认保持开启以便长按拾取直接进包） |
| 51 | `bigNameplates` | 关 | 姓名板 | 🟡 | 1.12 姓名为世界框体（`WorldFrame` 子框），缩放/放大接口与 1.18+ 的 NamePlate 单位框不同，部分生效 |
| 52 | `hideTutorials` | 开 | 提示 | ✅ | 关闭新手提示（写相关 CVar） |
| 53 | `castOnDown` | 关 | 施法手感 | ✅ | 按下即施法（而非松开施法）；`TouchOption` 共享设置同步到插件 |
| 54 | `keyButtons` | 开 | 覆盖层 | ✅ | 屏幕键盘快捷键按钮（跳跃/USE/CHAT 等安卓键位层） |
| 55 | `modLatch` | 开 | 覆盖层 | ✅ | Ctrl/Shift/Alt 修饰键“粘滞”锁存按钮（`ModifierLatchView.kt`） |
| 56 | `twoFingerTurn` | 开 | 覆盖层 | ✅ | 双指旋转镜头手势 |
| 57 | `padHandoff` | 开 | 覆盖层 | ✅ | 蓝牙手柄接入时自动从触控切换到手柄模式 |
| 58 | `haptics` | 开 | 覆盖层 | ✅ | 震动反馈总开关 |
| 59 | `padKeyboard` | 开 | 覆盖层 | ✅ | 手柄会话时显示手柄友好软键盘 |
| 60 | `padVoice` | 开 | 覆盖层 | 🟡 | 手柄语音键（语音本身受 1.12/私服语音服务端限制） |

### 3.3 界面模式 `uiMode`（5 种，非 TouchOption）与虚拟手柄

| `UiMode` 值 | 含义 | v27 状态 |
|---|---|---|
| `auto` | 自动模式：无手柄为触控轮盘/网格，接手柄切手柄，半折叠屏且开启虚拟手柄时切虚拟手柄 | ✅（安卓层原生逻辑，与插件无关） |
| `touch` | 强制触控模式（ForeverGo_Touch） | ✅ |
| `pad` | 强制手柄模式（`ForeverGo_Controller` + 原生手柄绑定） | 🟡 见第四节手柄限制 |
| `virtual_pad` | 虚拟手柄模式（安卓 `VirtualGamepadDeckView.kt` 绘制屏幕手柄十字键/ABXY/摇杆，直接向游戏发手柄按键或键盘组合键） | ✅（安卓层实现）；其中触发游戏内手柄光标/方向键的模式受 1.12 手柄支持限制 |
| `desktop` | 桌面/鼠标键盘模式（不盖触控层，保留 PC 鼠标键盘体验） | ✅ |

补充：上游 `virtualPad` 设置键在 `TouchSettings.kt` 为 `KEY_VIRTUAL_PAD = "virtualPad"`，你的 APK 也有；`VirtualPadMode.kt` 的折叠屏半折跟随逻辑完整在 APK 内运行，不依赖游戏内插件。

---

## 四、手柄模式与 `ForeverGo_Controller` 插件

| 功能 | 状态 | 说明 |
|---|---|---|
| `ForeverGo_Controller` 插件加载与 `ns.Session()` 会话识别 | ✅ | 与 `ForeverGo_Touch` 互斥切换，切换后通过 Beacon bit24 请求 `RELOAD` 重载界面 |
| 手柄十字键/右摇杆控制技能轮盘（经典手柄 Action Bar 风格） | 🟡 | 轮盘逻辑本身在 Lua 中可运行；但上游手柄模式大量使用暴雪 1.15+ 原生手柄接口（`GamePad` C API、`C_GamePad`、手柄光标模式） |
| 安卓虚拟手柄发送物理手柄按键（XInput/键码）到 Wine 游戏 | 🟡 | 安卓层照常发送按键事件；1.12 客户端引擎本身**不识别手柄输入设备**（1.12 无手柄支持，手柄支持是 9.0 才加入正式客户端） |
| `C_GamePad` 手柄按键状态查询 / 手柄光标（GamePadCursor） | ❌ | 1.12 引擎与 ClassicAPI 均未提供 `C_GamePad`；Compat 只提供防崩溃空垫片，插件通过 `noPad()`/`gamepadUI()` 自动降级为键盘/鼠标模拟路径 |
| 手柄麦克风/语音按键映射 | 🟡 | 安卓层发键码可用；游戏内语音功能受 1.12 限制 |
| 手柄模式“暴雪手柄交互按钮”（`blizzInteract` 设置） | ❌ | 已在 Hub 设置中标注实验性：1.12 没有暴雪 `GamePadInteract` 手柄交互栏；请改用触控模式主按钮/USE 键交互 |

---

## 五、主按钮 `Context.lua`（右下角大圆钮的智能状态）与任务步进

上游主按钮不是固定技能钮，而是模仿 Xbox 手柄十字键中心（X / Square）按场景变化的上下文按钮。

| 场景 / 状态行 | 状态 | 实现与差异说明 |
|---|---|---|
| 普通默认：显示当前上下文推荐技能/法术，点击施放 | ✅ | 槽位无关按钮 `Slotless.lua` 驱动，v27 修正 ClassicAPI 真实 `spellID` → 槽位反查，按正确等级施放 |
| 目标可拾取尸体/可交互 NPC：变为拾取/交互图标，点击执行交互 | ✅（桥接包）/ 🟡（纯 1.12） | 见第一章；纯 1.12 开着的拾取窗可一键全拿，隔空需长按尸体 |
| 拾取窗口打开中：点击一键全拿所有格子 | ✅ | `LootSlot` 倒序全拿，兼容不自动拾取的设置 |
| 钓鱼态：变为鱼竿图标，抛竿 → 收竿切换；识别鱼漂出水提示 | ✅ | `ForeverGo_Fishing/Button.lua` + `Fishing.lua`，咬钩通过 Beacon 触发震动提醒 |
| 坐骑态/骑乘中：点击下马 | ✅ | v27 实现坐骑图标缓存 `buildMounts` + `IsMounted` + 按图标精确 `CancelPlayerBuff`（不再恒 false 或乱消 buff） |
| 战斗姿态/形态切换（如战士姿态、德鲁伊形态、潜行、猎人对猎物状态行） | ✅ | 通过姿态条/对应法术书槽位解析（`_fg_spellbookIndex` + `CastSpell`） |
| 任务步进（接任务 / 完成任务对话 / 选择任务奖励物品 / 继续按钮 `Gossip` 选项） | ✅ | v27 补齐 `C_QuestLog.GetInfo`/`GetQuestObjectives`/`IsComplete`/`GetQuestIDForLogIndex` 字段适配，并补全 `C_GossipInfo` 的 `SelectOption`/`SelectAvailableQuest`/`SelectActiveQuest` 等包装，任务交互按钮可正常工作 |
| 施法目标选择中（地上 AoE 绿圈，再点放下）：主按钮显示取消/确认 | 🟡 | 1.12 地面目标法术通过 `SpellIsTargeting()` + `SpellTargetUnit`/`SpellCancelTargeting` 处理；`type="cancel"` 等现代 secure 属性组合部分回退为宏 `/stopspelltarget` |
| 额外动作按钮（ExtraActionButton，如特殊战场技能） | 🟡 | `ExtraActionButton1` 在现代客户端才存在；1.12 无此原生框体，GoActions 中该项因 `_G["ExtraActionButton1"]` 为空自动不出现在可选列表 |

---

## 六、技能轮盘、按钮网格与编辑模式

涉及文件：`Wheel.lua`、`Grid*.lua`、`EditMode.lua`、`EditBar.lua`、`Slotless.lua`、`Buttons.lua`、`Hub*.lua`。

| 模块 / 功能 | 状态 | 细节与源码证据 |
|---|---|---|
| 1·5·7 技能轮盘布局（1 主按钮 + 内圈 5 + 外圈 7，共 13 个位置） | ✅ | `Wheel.lua` 几何计算纯 Lua 实现，可直接运行；`HubWheel.lua` 支持半径、角度、间距、扇形张角调整与 4dp 最小间距保护 |
| 槽位无关施法按钮（`Slotless`：不占 1.12 动作条格子直接按技能/物品/宏执行） | ✅ | 1.12 本就无法像现代客户端那样按 `actionID` 驱动自由栏位；Compat 通过 `_fg_exec_secure` 把 `type=spell/item/macro/click/raidtarget` 属性在 `OnClick` 中执行，并镜像 `SetAttribute` 到 `__fg_attrs`（修复属性写入不生效问题） |
| 多页轮盘翻页 / 鼠标滚轮切页 | ✅ | `Wheel.lua` 页签状态纯 Lua 管理 |
| 战斗外编辑布局：长按拖动换槽、点空格弹出动作选择器、拖拽排序 | ✅ | `EditMode.lua`、`GridEdit.lua`、`GridChoose.lua` 鼠标/触摸脚本经 Compat 包装接收 `this`/`arg1`；`IsMouseButtonDown` 已在 v26 修复全局追踪 |
| 按钮网格模式（36 格技能网格 + 翻页钮，可按角色切换 `char.mode = "grid"`） | ✅ | `Grid.lua`、`GridButtons.lua` |
| 首次从轮盘切网格自动把轮盘技能/快捷按钮复制进网格 | ✅ | `GridCopy.lua` |
| 网格编辑器 Choose 窗口（已移除按钮优先 + 法术书各分页列表） | ✅ | `GridChoose.lua` 读取 `Actions.lua` 统一动作库 |
| Edit Mode 工具栏（网格开关、拖动、缩放、隐藏、重置位置、撤销/取消/保存/退出、多布局存档） | ✅ | `EditBar.lua`、`EditMode.lua`；`ns.IsDirty()` 置 Beacon bit21，保存后需要时置 bit24 触发重载 |
| 快捷按钮（Quick Buttons）与姿态行（战士姿态/德鲁伊形态等独立小按钮） | ✅ | `Buttons.lua`；`SecureActionButtonTemplate` 属性经 Compat 转换执行 |
| 萨满图腾栏 `Totems.lua` | 🟡 | 图腾行框架与按钮可显示；**多图腾选择器**（一键弹开召唤多种图腾菜单）依赖现代 `C_ActionBar.GetMultiCastTotemSpells` 等 API，1.12 只能识别法术书中已学图腾法术逐个摆放，不支持现代图腾预设组合 |
| 拖拽技能/物品/宏到轮盘或网格按钮（`PickupSpell`/`PickupMacro`/`PickupItem` 光标物品放置） | ✅ | Beacon bit9 追踪 `GetCursorInfo`；放置时写入 `Slotless` 配置。法术放置时 ClassicAPI 走 `FindSpellBookSlotByID` 精确对应等级 |
| 宏按钮（玩家自建的 1.12 宏拖到轮盘/网格） | ✅ | `Actions.Macros()` 读取 1.12 `GetMacroInfo` 遍历账号/角色宏；点击经 `_fg_run_macro_lines` 执行（`/cast` `/use` `/target` `/focus` `/tm` `/petattack` `/startattack` 等已支持条件子句 `[...]` 解析） |
| 自定义宏名称超长 / 中文宏图标名 | ✅ | `GoActions.MacroName` 截断到 16 字节内注意点：上游按 `string.sub(...,1,16)` 截断，多字节中文宏短名若截在字符中间，1.12 客户端仍能建宏但同名查找偶有偏差（默认前缀 `FG:` + 英文短名无此问题） |

---

## 七、GoActions 动作库全目录 72 项逐项对照（已汉化）

上游来源：Forever Controller Tweaks 的 `Actions.lua` GAME 列表。上游共 **72 项**（代码静态表 63 项 + 循环追加的 `MarkClear`、`Mark1..8` 9 个团队标记项），v27 名称与提示已全部汉化。  
机制说明：`GoActions` 有两种按钮形态：
- `text = "/..."`：创建名为 `FG:xxx` 的宏（`EnsureMacro`），放进轮盘/网格后作为 `type="macro"` 按钮，经 Compat `_fg_run_macro_lines` 逐行解析执行；
- `button = "..."`：只有 `_G[button]` 对应的框体存在时才会出现在可选列表（上游 `bodyOf` 原逻辑：`name and _G[name] and ...`），点击直接触发对应按钮。

### 7.1 移动动作（2 项）

| 名称 | 原版宏/按钮 | v27 状态 | 说明 |
|---|---|---|---|
| 坐下 (`Sit`) | `/sit` | ✅ | 兼容层映射到 1.12 原生 `SitOrStand()`，不依赖现代斜杠命令表 |
| 站起 (`Stand`) | `/stand` | ✅ | 同上 `SitOrStand()` |

### 7.2 目标选择（14 项静态 + 9 项团队标记 = 23 项）

| 名称 | 原版内容 | v27 状态 | 说明 |
|---|---|---|---|
| 选中最近敌人 (`Enemy`) | `/targetenemy` | ✅ | 调原生 `TargetNearestEnemy()`，支持 `[noexists]` 等条件子句 |
| 选中最近友方 (`Friend`) | `/targetfriend` | ✅ | 调 `TargetNearestFriend()` |
| 选中自己 (`Self`) | `/target player` | ✅ | `TargetByName`/`TargetUnit("player")` 路径 |
| 选中小队成员 1 (`Party1`) | `/target party1` | ✅（v27 新修） | 1.12 原生 `/target party1` 会把 `"party1"` 当玩家名字！v27 宏解析器新增单位 token 识别，`party1..4` 直接走 `TargetUnit` |
| 选中小队成员 2 (`Party2`) | `/target party2` | ✅（v27 新修） | 同上 |
| 选中小队成员 3 (`Party3`) | `/target party3` | ✅（v27 新修） | 同上 |
| 选中小队成员 4 (`Party4`) | `/target party4` | ✅（v27 新修） | 同上 |
| 设为焦点 (`Focus`) | `/focus` | 🟡 | 纯 1.12 无 focus 单位概念 → 不支持；ClassicAPI 提供 `FocusUnit` 时 v27 新增 `/focus` 分支可直接调用（装桥接包后可用性取决于 ClassicAPI 的 focus token 支持，已用 `pcall` 保护不报错） |
| 选中焦点 (`TargetFocus`) | `/target focus` | 🟡 | 同上：有 `UnitExists("focus")` 且 `TargetUnit` 支持时选中，纯 1.12 不会误选叫 “focus” 的玩家 |
| 协助攻击目标 (`Assist`) | `/assist` | ✅ | 调 `AssistUnit("target")` |
| 清除目标 (`ClearTarget`) | `/cleartarget` | ✅ | 调 `ClearTarget()` |
| Ping 标记 (`Ping`) | `/ping` | ❌ | 现代区域 Ping 轮盘系统（8.0 后加入，现代重做为 `/ping` 小地图/世界标记信号），1.12 与 ClassicAPI 均无此引擎协议 |
| 依次换标记（骷髅、叉、方块…清除）(`MarkNext`) | `ForeverGoMarkNext` 安全按钮 | ✅（v27 新修） | v26 因 `WrapScript` 空操作完全无效；v27 在 `_fg_exec_secure` 实现 `type="raidtarget"` + `fg-next` 循环（8 骷髅 → 7 叉 → … → 0 清除，再回 8），并已写行为测试断言连续两次点击依次标记 8 和 7 |
| 清除团队标记 (`MarkClear`) | `/tm 0` | ✅（v27 新修） | 1.12 原生没有 `/tm` 斜杠命令；v27 宏解析新增 `/tm N` 直接调 `SetRaidTarget("target", N)` |
| 团队标记 1–8 (`Mark1`..`Mark8`) | `/tm 1`..`/tm 8` | ✅（v27 新修） | 同上 9 项全部改由 `SetRaidTarget` 原生接口执行（1 星星/2 圆饼/3 菱形/4 三角/5 月亮/6 方块/7 叉/8 骷髅，与上游标记编号一致） |

### 7.3 战斗动作（16 项）

| 名称 | 原版内容 | v27 状态 | 说明 |
|---|---|---|---|
| 开始攻击 (`Attack`) | `/startattack` | ✅ | 智能防切换：Compat 追踪 `_fg_auto_attacking`，已在平砍时重复点不会把平砍关掉 |
| 停止攻击 (`StopAttack`) | `/stopattack` | ✅ | 已在自动攻击时调用 `AttackTarget` 关闭并清除标记 |
| 打断施法 (`StopCast`) | `/stopcasting` | ✅ | 映射 1.12 原生 `SpellStopCasting()` |
| 取消（打断施法/地面目标/当前目标）(`Cancel`) | `/stopcasting` + `/stopspelltarget` + `/cleartarget` 三行 | ✅ | 三行依次执行 `SpellStopCasting` / `SpellStopTargeting` / `ClearTarget` |
| 最佳治疗药水 (`HealPotion`) | `ForeverGoHealPotion` 按钮 | ✅（v27 修复） | 依赖 `GetItemInfoInstant` 返回药水 `classID=0, subClassID=1` 与提示信息恢复生命值判断；v26 只返回 1 个值导致永远找不到药水，v27 已补齐并写入行为测试 |
| 最佳法力药水 (`ManaPotion`) | `ForeverGoManaPotion` 按钮 | ✅（v27 修复） | 同上，按 `mana` 池识别最佳回蓝药 |
| 最佳绷带 (`Bandage`) | `ForeverGoBandage` 按钮 | ✅ / 🟡 | 识别 `subClassID == 7`（绷带类）并自动对友方目标或自己使用；若某绷带物品在 1.12 提示信息子类写为“通用”而非“绷带”则可能漏选（主要私服绷带类正常为 `绷带`） |
| 最佳手雷/炸弹 (`Grenade`) | `ForeverGoGrenade` 按钮 | ✅（v27 修复） | 识别消耗品通用/装置或贸易商品爆炸物子类且 `IsHarmfulItem`/使用法术含伤害的物品（`item.harm` 由 `IsHarmfulItem` + `_fg_itemHarmful` 保证返回 `true`） |
| 宠物攻击 (`PetAttack`) | `/petattack` | ✅ | 调 1.12 原生 `PetAttack()` |
| 宠物跟随 (`PetFollow`) | `/petfollow` | ✅ | 调 `PetFollow()` |
| 宠物停留 (`PetStay`) | `/petstay` | ✅ | 1.12 对应 API 名为 `PetWait()`，兼容层已做名称映射 |
| 宠物被动 (`PetPassive`) | `/petpassive` | ✅ | 调 `PetPassiveMode()` |
| 宠物防御 (`PetDefend`) | `/petdefensive` | ✅ | 1.12 对应 `PetDefensiveMode()`（宏拼写差异已映射） |
| 宠物主动 (`PetAggro`) | `/petaggressive` | ✅ | 1.12 对应 `PetAggressiveMode()`（已映射） |
| 宠物协助 (`PetAssist`) | `/petassist` | ❌ | `/petassist` 宠物协助攻击模式是后续资料片加入的指令，1.12 引擎与 ClassicAPI 均无 `PetAssistMode` API |
| 额外动作按钮 (`ExtraAction`) | `ExtraActionButton1` | 🟡（列表中自动隐藏） | 1.12 无 `ExtraActionButton1` 全局框体，按上游设计不出现在选择器里（不会显示一个点了报错的死按钮） |

### 7.4 窗口（13 项）

| 名称 | 绑定按钮 | v27 状态 | 说明 |
|---|---|---|---|
| 背包 (`Bags`) | `MainMenuBarBackpackButton` | ✅ | 1.12 原生背包按钮存在 |
| 角色 (`Character`) | `CharacterMicroButton` | ✅ | 1.12 原生角色微缩按钮存在 |
| 法术书 (`Spellbook`) | `SpellbookMicroButton` | ✅ | 1.12 原生技能书微缩按钮存在 |
| 天赋 (`Talents`) | `TalentMicroButton` | ✅ | 1.12 原生天赋按钮存在（低等级未解锁时按客户端默认规则处理） |
| 专业技能 (`Professions`) | `ProfessionMicroButton` | 🟡（列表中不显示） | 1.12 微缩菜单没有 `ProfessionMicroButton`（专业技能从法术书专业页签打开），因此上游逻辑自动不在选择器列出；请从触控法术书或专业技能法术打开 |
| 地图与任务日志 (`QuestLog`) | `QuestLogMicroButton` | ✅ | 1.12 任务日志按钮存在（打开日志/地图按 1.12 原生行为） |
| 组队查找 (`GroupFinder`) | `LFDMicroButton` | 🟡（列表中不显示） | 1.12 无随机副本查找器（LFD 是 3.3 加入），无原生按钮，自动不列出 |
| 收藏 (`Collections`) | `CollectionsMicroButton` | 🟡（列表中不显示） | 现代“收藏”大面板 1.12 不存在；坐骑请用 ForeverGo 坐骑动作/随机坐骑按钮，宠物箱在 1.12 也不存在 |
| 公会与社区 (`Guild`) | `GuildMicroButton` | 🟡（列表中不显示） | 1.12 微缩菜单的社交按钮名为 `SocialsMicroButton` 而非现代 `GuildMicroButton`；可用游戏自带 `/guild` 或社交面板打开公会页 |
| 冒险指南 (`Journal`) | `EJMicroButton` | ❌（列表中不显示） | 地下城手册/冒险指南（`EncounterJournal`）是 4.2 加入的界面，1.12 客户端 MPQ 与代码里完全没有此面板 |
| 日历 (`Calendar`) | `GameTimeFrame` | 🟡 | `GameTimeFrame` 在 1.12 是小地图上方的时钟按钮，存在且可点，但打开的是游戏时钟而非现代日历（1.12 无游戏内日历系统） |
| 商城 (`Shop`) | `StoreMicroButton` | ❌（列表中不显示） | 1.12/私服客户端无内购商城面板，无此按钮 |
| 游戏菜单 (`GameMenu`) | `ForeverGoGameMenu` | ✅ | GoActions 自建代理按钮，触发游戏主菜单（`ToggleGameMenu`） |

### 7.5 杂项（19 项）

| 名称 | 原版内容 | v27 状态 | 说明 |
|---|---|---|---|
| 随机偏好坐骑 (`RandomMount`) | `ForeverGoRandomMount` | ✅ / 🟡 | 能随机召唤坐骑，骑乘中再点则下马；v27 补齐了 `C_MountJournal` 扫描坐骑与 `IsMounted`/`Dismiss`。差异：1.12 没有“偏好收藏（favorite）”标记，`favorite` 恒为 false，所以从**全部坐骑**里随机（而不是只从收藏夹里随机） |
| 下坐骑 (`Dismount`) | `/dismount` | ✅（v27 修复） | 不再盲目 `CancelPlayerBuff(0)`（坐骑不在第 1 个 buff 时原版 shim 会误消别的 buff！），现在按坐骑法术图标匹配精确取消坐骑光环，找不到才回退 |
| 离开载具 (`LeaveVehicle`) | `/leavevehicle` | ❌ | 载具系统（Vehicle UI，`/leavevehicle`）是 3.0 巫妖王加入，1.12 无载具机制 |
| 挥手 (`Wave`) | `/wave` | ✅ | 1.12 原生聊天表情斜杠命令，经 `RunMacroText` 执行 |
| 感谢 (`Thank`) | `/thank` | ✅ | 1.12 原生表情命令 |
| 欢呼 (`Cheer`) | `/cheer` | ✅ | 1.12 原生表情命令 |
| 跳舞 (`Dance`) | `/dance` | ✅ | 1.12 原生表情命令 |
| 鞠躬 (`Bow`) | `/bow` | ✅ | 1.12 原生表情命令 |
| 打招呼 (`Hello`) | `/hello` | ✅ | 1.12 原生表情命令（`/hello` 与 `/hi` 均在 1.12 表情表内；若个别本地化客户端仅认 `/hi` 可在宏里改一字） |
| 显示/隐藏帧数 (`FPS`) | `ForeverGoToggleFPS` | 🟡 | 优先调 `FramerateFrame:Toggle()` 或 `ToggleFramerate()`；若 1.12 该全局函数不存在则无反应（可在游戏菜单画面设置开启原生 FPS 显示或输入 `/console` 查看） |
| 整理背包 (`SortBags`) | `ForeverGoSortBags` | ✅（v27 双模式） | ClassicAPI 下调用其**原生多帧 `SortBags()`**；纯 1.12 下用我们补的非战斗 Lua 多帧交换背包整理器 `_fg_sortBagsFallback`（不再空操作） |
| 进食与饮水 (`EatDrink`) | `ForeverGoEatDrink`(+`2`) | ✅（v27 修复） | 自动挑选背包最佳食物（回血池）与水（回蓝池），战斗中按既有安全按钮逻辑执行；v27 修复了食物 `subClassID=5` 与恢复池扫描 |
| 任务物品 (`QuestItem`) | `ForeverGoQuestItem` | ✅（v27 修复） | 通过背包扫描 + `GetContainerItemQuestInfo`（ClassicAPI 原生返回精确 `questID`；纯 1.12 用物品类型与提示任务标记）找到任务物品放入安全物品按钮 |
| 追踪最近任务 (`TrackQuest`) | `ForeverGoTrackQuest` | 🟡 | 按钮可点、可在多个任务间循环切换追踪目标并在聊天框提示正在追踪的任务名；差异：1.12 无任务地理坐标/距离查询接口，`GetDistanceSqToQuest` 回退用日志序号排序，因此是**按日志顺序循环切换**而非按地理距离由近到远 |
| 团队就位确认 (`ReadyCheck`) | `/readycheck` | 🟡 | v27 若检测到 `DoReadyCheck` 函数则直接调用，否则交给客户端 `RunMacroText("/readycheck")`；是否可用取决于 1.18.1 私服端是否移植了就位确认功能（官方 1.12 无此命令） |
| 开怪倒计时（5 秒）(`Pull`) | `/countdown 5` | ❌ | 现代团队开怪倒计时条（`/countdown`）为后续版本功能，1.12 无此命令与计时条框体 |
| 小地图缩放（一键拉近/拉远循环）(`MinimapZoom`) | `ForeverGoMinimapZoom` | ✅（v27 修复） | 上游原实现依赖现代 `Minimap.ZoomIn`/`GetZoomLevels` 方法，在 1.12 为 nil 导致点击无效；v27 补丁兼容原生全局函数 `MinimapZoomIn()`/`MinimapZoomOut()`，无 `GetZoom` 时自动交替向内/向外缩放 |
| 镜头拉近 (`ZoomIn`) | `ForeverGoZoomIn` | ✅ | 调 1.12 原生 `CameraZoomIn(step)`（每次拉最近距离的 1/5） |
| 镜头拉远 (`ZoomOut`) | `ForeverGoZoomOut` | ✅ | 调 `CameraZoomOut(step)` |

---

## 八、触控法术书与动作选择器（`Spellbook.lua` + `Actions.lua`）

| 功能 | 状态 | 说明 |
|---|---|---|
| 左侧触控法术书面板（`ForeverGoBook`）停靠、缩放、大关闭按钮 | ✅ | 独立自绘面板，不依赖现代 Blizzard SpellBook 框体结构 |
| 分页浏览（职业技能 `class`、种族技能 `racial`、专业技能 `professions`） | ✅ | 扫描 1.12 法术书页签（`GetNumSpellTabs`/`GetSpellTabInfo`/`GetSpellName`）并按职业技能分类；ClassicAPI 下用 `C_SpellBook` 接口识别真实 `spellID` |
| 法术等级展开 / 选择特定等级法术 | ✅（v27 修复） | v27 修正了 ClassicAPI `GetSpellBookItemInfo` 返回真实 `spellID` 后，`spellID`（如 143）被误当法术书第 143 槽的问题：现在优先 `FindSpellBookSlotByID(spellID)` 定位精确等级槽位再 `CastSpell` |
| 法术被动技能标识 / 图标 / 悬浮说明 | ✅ / 🟡 | 图标路径字符串在 1.12 与 ClassicAPI 均可显示；法术详细数值说明由 ClassicAPI `C_Spell.GetSpellDescription` 提供时显示完整说明，纯 1.12 用原生提示信息行替代现代超长富文本排版 |
| 宏分页（浏览/使用自己建立的宏，`FG:` 前缀的 Go 宏与普通宏分开） | ✅ | `Actions.Macros()` 枚举账号宏与角色宏 |
| 物品分页（背包里可直接使用的消耗品/道具） | ✅（v27 修复） | 依赖 `C_Container.GetContainerItemInfo` 返回 `itemID` 与 `C_Item.GetItemSpell`：v27 让后者扫描物品提示的“使用：”行，非使用类物品（如鱼竿、材料）不再被误判为可用道具塞进列表 |
| Go 动作分页（7 大组动作挑选面板） | ✅ | `Actions.Go()` 汇总 `GoActions.List()`，仅列出当前客户端存在对应按钮/有宏体的动作 |
| 坐骑与玩具来源（`MountsAndToys`） | ✅ 坐骑 / ❌ 玩具 | v27 补齐 `C_ToyBox` 空集合安全函数与坐骑扫描，坐骑可正常枚举；1.12 没有玩具箱系统（`C_ToyBox` 是 6.0 加入），玩具列表为空属引擎限制 |
| 拖动法术到轮盘/网格、长按查看、搜索/筛选 | 🟡 | 列表内点选放置可用；跨页拖拽依赖 1.12 鼠标按下追踪（已修），个别现代下拉过滤控件回退为循环切换按钮 |

---

## 九、背包、物品菜单与微缩菜单（`Bags.lua` / `BagSlots.lua` / `ItemMenu.lua`）

| 功能 | 状态 | 说明 |
|---|---|---|
| 合并背包网格（把所有背包格合并显示在一个大窗） | ✅ | 遍历 0–4 号背包（`GetContainerNumSlots` / `GetContainerItemInfo`），点击取出/使用，支持光标拿放 |
| 独立背包分列模式（关闭 `combinedBags`） | ✅ | 按单包分组显示 |
| 背包缩放（`bagScale`）与自动排列位置（右上 16dp/10dp 锚点） | ✅ | 纯 Lua 布局计算 |
| 4 个背包槽位 + 1 个材料包槽位侧栏（`BagSlots.lua`） | 🟡 | 4 个普通背包槽位与装备切换（`BagSlots` 显示背包容器物品）可用；1.12 没有“材料包（reagent bag）”槽位（材料包是现代正式服 10.0 加入），第 5 槽显示为空/隐藏 |
| 背包物品数量堆叠、品质边框、钥匙链 | 🟡 | 堆叠数、品质边框（取 `GetItemInfo` 品质色）正常；1.12 没有现代 Keyring 栏位时自动留空 |
| 整理背包按钮（多帧真实交换整理） | ✅（v27 修复） | ClassicAPI 用原生 `SortBags`；纯 1.12 用非战斗 Lua 排序交换器（战斗锁定时拒绝执行并提示） |
| 双击物品打开物品菜单（`itemMenu`） | 🟡 | `MenuUtil.CreateContextMenu` 在 1.12 不存在，回退到自建菜单按钮；菜单项中的“使用/装备/销毁/打开”用 1.12 原生函数，而现代菜单专有项（如“放入玩具箱”“重命名装备配置”）不存在；v27 补齐了 `ItemMenu` 所需的 `C_Container.GetContainerItemLink` / `ContainerIDToInventoryID` / `GetBagName` 字段防止 nil 崩溃 |
| 装备槽/银行槽物品提示与点击（`C_TooltipInfo.GetBagItem`/`GetInventoryItem`） | ✅（v27 新增） | 从隐藏扫描提示框逐行读出真实 `leftText`，钓鱼装备加成等依赖提示信息的逻辑恢复工作 |

---

## 十、HUD、任务追踪、聊天与小地图（`Hud.lua` / `Quests.lua` / `Chat.lua` / `Upright.lua`）

| 功能 | 状态 | 说明 |
|---|---|---|
| 触控 HUD 接管原生框体位置与缩放（玩家框、目标框、目标的目标、小队/团队框、小地图、buff、动作条隐藏） | ✅ / 🟡 | `Hud.lua` 按 `ns.HudRects()` 与存档移动框体；1.12 框体层级不同处做父子框体重挂与 `SetScale`（部分 1.12 原生框体被内部脚本重置位置时，在 `PLAYER_ENTERING_WORLD`/`UPDATE_SHAPESHIFT_FORM` 等事件重新校正） |
| 小队/团队成员框体大小调整（`HubParty.lua` / `ns.HudGroupScale`） | ✅ | 按角色独立存档 `ForeverGoCharDB` |
| 任务追踪框 `Quests.lua`：显示追踪任务标题、等级、目标文字进度、完成打勾/高亮、点击选中任务 | ✅（v27 大幅补齐） | v27 让 `C_QuestLog.GetInfo` 返回 `questID/title/level/isHeader/isComplete`、`GetQuestObjectives` 从 `GetQuestLogLeaderBoard` 返回真实 `{text, finished}` 表、`GetQuestIDForQuestWatchIndex` 把 1.12 追踪行索引换算为 `questID`，使 `Quests.lua` 走上游现代适配器完整路径 |
| 点击任务追踪条目打开任务日志详情 / 分享任务 | 🟡 | 选中并打开 1.12 任务日志（`SelectQuestLogEntry`）正常；任务“分享”按钮走 1.12 原生任务日志分享按钮（部分由服务端插件提供），现代“任务导航箭头”图标因缺图集回退 |
| 任务超级追踪箭头与真实距离（`C_SuperTrack`、`GetDistanceSqToQuest`） | 🟡 | 用 Lua 维护当前追踪的 `questID` 状态，模拟 `C_SuperTrack.Get/SetSuperTrackedQuestID`；**屏幕上的导航箭头和米数距离**1.12 无引擎支持不显示（小地图插件 `ModernMapMarkers` 可提供地图任务点显示） |
| 聊天预览（不输入时只保留最近 1–8 行）与点击展开 | ✅ | `Chat.lua` 改 `ChatFrame1` 尺寸/透明度，避开输入框激活态 |
| 竖屏/钓鱼模式下的聊天面板与镜头框调整（`Upright.lua`） | ✅ | 把聊天框收进聊天按钮呼出的面板，竖屏钓鱼时布局干净 |

---

## 十一、钓鱼四件套配套模块（`ForeverGo_Fishing` 11 个模块 + `ForeverGo_Touch/Fishing.lua`）全量核对

| 模块文件 | 功能 | v27 状态 | 说明 |
|---|---|---|---|
| `Fishing.lua`（Touch） | 钓鱼模式：竖屏布局、左下摇杆、主按钮变为钓鱼抛竿/收竿钮、开启信标 fishing flag 让安卓 USE 键发 `F8` | ✅ | 纯 Lua 状态机与事件驱动；抛竿法术 ID `7620` 在 `_fg_spellbookIndex` 中列入特殊法术表按名称找“钓鱼”，不会因槽位变化施错 |
| `Button.lua` | 主按钮钓鱼逻辑与 `CTRL-SHIFT-F8` 按键绑定（抛竿态钓鱼宏，收竿态原生 `INTERACTTARGET`） | ✅（桥接包原生 / 纯 1.12 代理） | ClassicAPI 下收竿直接绑原生 `INTERACTTARGET`（与原版完全一致的提竿动作）；纯 1.12 下绑 `FOREVERGO_INTERACT` 命名绑定触发插件交互 |
| `Row.lua` | 摇杆上方一排钓鱼小工具按钮（换装备、上鱼饵、吃鱼食、再抛一竿等按需显示） | ✅ | 显示条件纯 Lua；按钮点击走安全按钮属性转换 |
| `Gear.lua` | 一键在“战斗装备 ↔ 钓鱼竿+钓鱼帽+手套+鞋子加成装”之间切换，以及首次切钓鱼屏时的询问框 | ✅（v27 修复） | 原 v26 因 `GetItemInfoInstant` 只返回 1 个值且 `C_TooltipInfo` 为空导致识别不出鱼竿和装备加成；v27 已补齐 7 元组（鱼竿 `2,20`）与 `C_TooltipInfo` 提示行扫描，可正确识别主手鱼竿与装备栏 |
| `Lure.lua` | 一键给鱼竿涂最强可用鱼饵（安全物品按钮对主手使用） | ✅ | 鱼饵物品使用走 `UseContainerItem` 并以主手为目标；剩余时间/冷却由 `GetTemporaryEnchantmentInfo`（v27 用 `GetWeaponEnchantInfo` 解析持续时间与次数）驱动 |
| `Food.lua` | 一键吃“加钓鱼技能的熟鱼”食物（有增益、正在吃、没有这种食物或战斗中按设计不动作） | 🟡 | 吃食物按钮与食物识别可用；识别“加钓鱼技能的食物”若依赖现代食物光环图标或特定食物列表，经典旧世钓鱼食物（如美味小鱼等）在 1.12 若法术描述含钓鱼技能可通过提示扫描识别，未命中的纯怀旧配方可能识别不到 |
| `Again.lua` | “再抛一次”：线已抛出但鱼漂落点不好时点一下立刻收线重抛 | ✅ | 内部执行收线交互后再施放钓鱼，逻辑在 Lua 层完整 |
| `Bite.lua` | 鱼漂咬钩时让手机震一下（只震动，不自动收竿） | ✅ | 检测咬钩相关视觉/音效/光环或钓鱼浮动条状态翻转 Beacon `alert` 位，由安卓接收震动；完全贴合触屏玩法 |
| `Catches.lua` | 本次开启钓鱼屏以来“抛出多少次、钓上来多少、跑掉多少”统计 | ✅ | 监听背包/拾取与钓鱼事件做纯 Lua 计数 |
| `Info.lua` | 施法条上方一行信息：当前钓鱼技能点 + 本次渔获统计 | ✅ | 调 `GetSkillLineInfo`/专业技能值或提示接口读取钓鱼技能等级，配合 `Catches` 显示 |
| `Page.lua` | Hub 设置中心的“钓鱼”页（音效开关与本次收获只读统计） | ✅ | 读写 `ns.db.fishQuiet` 等存档字段 |
| `Sound.lua` | 钓鱼时自动调低背景音乐、放大水花声让耳朵听清咬钩（默认关，可在钓鱼页打开） | ✅ | 修改 `Sound_MusicVolume` 等 1.12 支持的音量 CVar（1.12 CVar 名与现代不同处已走安全 `SetCVar` pcall） |

---

## 十二、设置中心 Hub、编辑模式辅助与诊断工具

| 功能 | 状态 | 说明 |
|---|---|---|
| Hub 主窗口（左侧全高抽屉、停靠面板外观、分页导航） | ✅ | `Hub.lua` 纯 Lua 自绘；支持滚动触摸（依赖已修好的 `IsMouseButtonDown`） |
| Hub 分页：布局 `HubLayout` / 按钮 `HubButtons` / 技能轮盘 `HubWheel` / 窗口·HUD·手感·连接 `HubSettings` | ✅ | `OPTION_ROWS` 选项表在 1.12 驱动滑条、开关与主从禁用置灰逻辑 |
| Hub 小队 `HubParty`、钓鱼页、What's New 更新说明 `HubWhatsNew` | ✅ | 56 条官方更新说明与 `OPTION_ROWS` 均已汉化为简体中文 |
| 右侧白齿轮 Quick Options 图标栏上下滑动与防抖动 | ✅（v26 已修） | v26 修好了 `IsMouseButtonDown` 追踪；菜单图标支持滚轮与双指滑动 |
| 白色齿轮 / 红色准星主按钮图标乱跳（你已反馈并修复过的历史 bug） | ✅ | 状态驱动图标由 `Context.Kind()` 单一来源决定，Beacon bit19 在轮盘打开时做了 `Wheel.Shown()` 判断避免图标与覆盖层互抢 |
| `/fginteract status` 诊断命令 | ✅（v27 增强） | 同时显示 ClassicAPI 是否加载及版本号、`SetOverrideBinding` 是否为原生、覆盖绑定 `GetBindingAction(key, true)` 与基础绑定 `GetBindingAction(key, false)` 的实际值 |
| 英文客户端 `enUS` 下强制内置中文词库（法术书/钓鱼） | ✅（v26 已加） | 词库直接内置，不依赖服务端语言包 |

---

## 十三、仍未实现 / 受 1.12 引擎硬限制的功能总清单（明明白白不踩坑）

下面这些功能**不是不想做，而是 1.12 客户端可执行文件或暴雪旧美术资源里根本没有对应模块**，装 ClassicAPI 桥接包后也只能补齐 ClassicAPI 覆盖到的接口，补不齐现代引擎 C++ 模块：

| 缺失/有差异项 | 标记 | 根因与影响范围 |
|---|---|---|
| **现代材质图集外观**（轮盘外圈金属框、原生光标的圆角 Atlas 框、Hub 现代细线图标等） | 🟡 外观差异 | `C_Texture.GetAtlasInfo` 在 1.12 MPQ 中查无对应图集条目返回 nil，插件回退到内置 `.tga` 材质与边框绘制。**所有按钮位置、大小、热区和功能不受影响**，只是皮肤观感与现代客户端略有区别。ClassicAPI 不会附带现代 MPQ 图集。 |
| **SecureHandlerWrapScript / 受限环境 Lua 片段（Secure Snippets）原生沙盒** | 🟡 用 Lua 事件替代 | 1.12 无暴雪 `RestrictedExecutionEnvironment`（安全沙盒是 2.0 引入，用来限制战斗中脚本保护动作）。Compat 将 `WrapScript`/`SecureHandlerWrapScript` 设为安全空操作，并改用普通 Lua `OnClick`/`PreClick`/`PostClick` 与 `_fg_exec_secure` 执行。代价：**战斗中没有暴雪沙盒那样的“动态条件驱动宏更新”**（例如战斗中实时根据 `[mod:shift]` 自动换按钮内部属性）；但点按时读取实时按键状态与宏文本条件（`_fg_resolveMacroOpt`）依然有效。 |
| **战斗中宏/条件驱动的完全保护行为** | 🟡 | 1.12 没有 2.0 的“战斗锁定”保护体系（1.12 战斗中插件可以直接改按钮属性），我们保留了 `InCombatLockdown()` 接口为 `false`，因此插件在战斗中也能调整部分配置，与原版现代客户端战斗中锁死改键的规则略有差异。 |
| **焦点（focus）系统**（`/focus`、`/target focus`、`[@focus]` 宏条件） | 🟡 桥接包部分 / ❌ 纯 1.12 | 1.12 原生单位 token 列表无 `"focus"`。v27 宏解析在检测到 ClassicAPI `FocusUnit` 函数时会调用它，但 ClassicAPI 的 `focus` 单位 token 完整度（如 `[@focus]` 条件判断、`UnitExists("focus")`）需以实机验证为准；纯 1.12 下无法使用。 |
| **现代区域 Ping 系统（`/ping`）** | ❌ | 需要客户端网络协议与 Ping 轮盘 UI，1.12 无。 |
| **载具（Vehicle）与离开载具 `/leavevehicle`** | ❌ | 3.0 加入的载具控制栏，1.12 引擎无。 |
| **宠物协助模式 `/petassist`** | ❌ | 1.12 宠物行为模式只有主动/被动/防御三种模式切换，无 Assist 模式。 |
| **开怪倒计时 `/countdown` 计时条** | ❌ | 现代团队工具功能，1.12 无（可用普通团队通告宏 `/rw 5秒后开怪` 替代）。 |
| **玩具箱 `C_ToyBox` 与玩具收藏** | ❌ | 6.0 加入的系统；我们提供安全空列表防止 `MountsAndToys` 遍历时报错。 |
| **收藏大面板（坐骑/小宠物合集）、地下城手册（EJ）、游戏内日历、商城按钮、随机副本查找（LFD）** | ❌ | 对应按钮在 1.12 不存在，GoActions 按上游逻辑自动不列出（见 7.4 表），原生界面由巨龙插件或经典插件替代。 |
| **收藏坐骑偏好（`isFavorite`）标记** | 🟡 | `C_MountJournal` 信息表第 7 位 `isFavorite` 固定返回 `false`，因此“随机偏好坐骑”退化为“全部坐骑随机”。 |
| **追踪任务真实地理距离与超级追踪箭头** | 🟡 | `GetDistanceSqToQuest` 回退为任务日志序号，“追踪最近任务”改为按日志顺序循环切换；屏幕导航距离箭头不显示。 |
| **萨满多图腾预设选择器** | 🟡 | 可显示已学图腾并单独施放，不支持现代一键三系图腾组合弹窗。 |
| **原生手柄硬件输入、`C_GamePad`、游戏内手柄光标** | ❌ / 🟡 | 1.12 客户端 C++ 层不支持手柄设备（9.0 才官方支持）；安卓虚拟手柄若发送键盘映射键（WASD/方向键/技能键）则完全可用，若发送纯手柄 XInput 按键则游戏无法识别。建议手柄玩家在 App 里用键盘映射或用触控模式。 |
| **暴雪自带手柄交互提示栏 `blizzInteract`** | ❌ | 已在设置页标为实验性 1.12 不可用，触控交互请走主按钮/`USE` 层。 |
| **现代 Pickup/拖放即时更新 UI 的部分细节（拖起时的半透明现代光标图标）** | 🟡 | 1.12 用原生光标物品图标显示，放置逻辑正常。 |

---

## 十四、质量保障与源码文件索引

### 14.1 v27 新增 CI 测试（全部在 GitHub Actions 服务器执行，不在你的服务器或手机编译）

- `luac5.0 -p`：所有插件目录（ForeverGo 四件套 + DragonflightUI-Reforged 汉化版）的每一个 `.lua` 文件均通过 Lua 5.0.3 语法编译检查。
- 行为回归测试 `tools/tests/test_compat_1120.lua`（在 GitHub 上用官方 Lua 5.0.3 解释器运行两次）：
  - 模式 `pure`（模拟纯 1.12 环境）：验证鱼竿 `classID=2, subClassID=20`、药水 `0,1`、`GetContainerItemInfo` 带 `itemID`、`GetItemSpell` 提取“使用：”法术名且非使用物品（鱼竿）返回 nil、`C_TooltipInfo` 行结构、纯 1.12 槽位施法、`item` 按钮从正确背包格使用物品、`/tm 8` 与 `/tm 0` 标记、`C_MountJournal` 只枚举出 2 只坐骑、12 元组坐骑信息、`SummonByID` 真施放、`IsMounted` 图标识别、`/dismount` 只消坐骑光环不误消第 1 个其他 buff、`C_QuestLog` 任务信息/目标/完成状态、收竿键绑定 `FOREVERGO_INTERACT` 等。
  - 模式 `capi`（模拟 ClassicAPI 原生“半张表”环境）：验证**原生函数不被覆盖**（原生 `SetOverrideBinding` 引用不变、原生 `SortBags` 计数确实 +1、原生 `GetMountFromSpell` 保留）、缺失方法全部按字段补齐、真实 `spellID=143` 精确反查到法术书第 2 槽而非第 143 槽、`SoftTargetInteract` 自动设为 `3`、`_fg_performInteract` 走 `anyinteract`、收竿键绑定 `INTERACTTARGET`、特殊任务物品经 `GetContainerItemQuestInfo` 找到链接。
- 桥接 PE 校验（`tools/bridge/patch_eat.py --verify` + 自定义校验脚本）：检查产物为 x86 PE32（Machine `0x14C`、Magic `0x10B`）、入口点为汇编 `DllMain` 序言字节 `55 89 E5`、18 个导出名称与序号与 DXVK 2.4.1 完全一致且全部指向落在 Export Directory 内的 `d3d9_real.<名称>` 转发字符串、`KERNEL32.dll` 7 个必需导入函数齐全、ClassicAPI DLL 大小与 SHA256 精确匹配。

### 14.2 关键文件索引（方便对照上游）

| 层 | 文件路径（仓库内） |
|---|---|
| 1.12 兼容层与 ClassicAPI 共存补齐 | `app/src/main/assets/wow/addons_1120/ForeverGo/Compat1120.lua` |
| Beacon 像素信标与 bit19 分支 | `app/src/main/assets/wow/addons_1120/ForeverGo/Beacon.lua` |
| 主按钮上下文与拾取/交互执行 | `ForeverGo_Touch/Context.lua`、`Compat1120.lua` 的 `_fg_performInteract` |
| 轮盘 / 网格 / 槽位无关按钮 | `ForeverGo_Touch/Wheel.lua`、`Grid*.lua`、`Slotless.lua` |
| 72 项 Go 动作 | `ForeverGo_Touch/GoActions.lua`（生成补丁在 `tools/zhCN_literals.py`） |
| 法术书与动作库 | `ForeverGo_Touch/Spellbook.lua`、`Actions.lua` |
| 背包与物品菜单 | `ForeverGo_Touch/Bags.lua`、`BagSlots.lua`、`ItemMenu.lua` |
| 任务追踪与 HUD | `ForeverGo_Touch/Quests.lua`、`Hud.lua` |
| 钓鱼模式 | `ForeverGo_Touch/Fishing.lua`、`ForeverGo_Fishing/*.lua` |
| 免 VanillaFixes 桥接源码（CI 编译） | `tools/bridge/clean_loader.S`、`d3d9_keep.def`、`k32.def`、`patch_eat.py`、`build_bridge.sh` |
| CI 构建与测试工作流 | `.github/workflows/build-addon-zip.yml` |

---

*本文件随 `addon-v27` Release 一起发布，也可以在仓库 `feat/turtle-1181` 分支根目录在线阅读。*
