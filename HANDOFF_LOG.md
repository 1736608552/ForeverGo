# ForeverGo · Capybara 1.18.1 (WoW 1.12.1 / Lua 5.0) 修复与交接日记

> **更新日期**：2027-01-01
> **分支**：`feat/turtle-1181`（当前仓库：`1736608552/ForeverGo`，上游基线 `racha/ForeverGo` `58b22d7`）
> **目标客户端**：水豚服 Capybara 1.18.1（`1.12.1` MPQ / 32-bit DX9 `WoW.exe`，`## Interface: 11200`，Lua 5.0）
> **目标设备**：Redmi K80 Pro（Xiaomi `24122RKC7C` / `miro`，SM8750 Snapdragon 8 Elite，Adreno 830，Android 17 / API 37）
> **安全约定**：本文档**不包含**任何 GitHub PAT / 密钥；请勿打印、提交或持久化 PAT，也不要绕过 `/bnetserver/attest/` 或客户端签名校验。

---

## 1. 当前版本与发布流水线

| 类型 | 当前版本 | 产物 | 构建 Workflow | 耗时 |
|---|---|---|---|---|
| **完整双 APK** | `turtle-v0.1.0-alpha.39` (`09ccd83`, `versionCode=359`) | `ForeverGo-Turtle-turtle-v0.1.0-alpha.39-debug.apk` (`app.wowforeverytouch.dev`) + `com.seayoo.ggd` 双包，签名 SHA-256 `30:68:62:F7:BA:0D:6D:37:12:CD:84:A7:C8:D7:80:23:D5:43:FB:11:88:E8:D4:82:7C:6F:8A:23:C1:30:AF:4D` | Full APK release workflow | ~15 min |
| **快速热更插件包** | `addon-v18`（本次提交） | `ForeverGo-addon-addon-v18.zip` (~410 KiB，仅 ForeverGo 4 件套) + `ForeverGo-FULL-UI-addon-v18.zip` (~35 MiB，含 `DragonflightUI-Reforged` + `ModernSpellBook` + `ModernMapMarkers` + `ShaguPlates` + `SUCC-bag` + `SortBags`) | `.github/workflows/build-addon-zip.yml`（推送 `addon-*` tag 自动触发） | ~25–40 s |

**快速热更机制（已验证生效）**
- 手机路径 `/storage/emulated/0/Capybara 1.18.1/Interface/AddOns/ForeverGo/.dev` 存在时，`TouchAddonInstaller.kt` 启动不会覆盖插件目录。
- 解压 `addon-*` zip 到 `Interface/AddOns/` 后，游戏内输入 `/reload`（3 秒生效）。
- 仅在改 Kotlin/Java 代码或最终封版时才需要重打双 APK。

**重要源文件关系**
- `app/src/main/assets/wow/addons/`：**原版** ForeverGo 插件源码（只读参考，禁止凭空猜测逻辑）。
- `app/src/main/assets/wow/addons_1120/ForeverGo/Compat1120.lua`：**直接编辑**的 1.12.1 兼容层。
- `app/src/main/assets/wow/addons_1120/ForeverGo/Art/`：**直接存放**的 TGA 图标/渐变贴图（`icon_jump.tga`、`icon_target_enemy.tga`、`icon_target_friend.tga`、`icon_clear.tga`、`icon_chat.tga`、`icon_cog.tga`、`art_rail_scrim.tga`）。
- `app/src/main/assets/wow/addons_1120/ForeverGo_Touch/*.lua`：**生成文件**——所有改动必须写在 `tools/port_addons_1120.py` 里并运行 `python3 tools/port_addons_1120.py` 重新生成！

---

## 2. 历次修复记录（核心节点）

- **`alpha.33`–`alpha.39`（完整 APK 里程碑）**
  - 修复 `Hud.lua:229 GetRect`、`MainMenuBar` 隐藏、`Quests.lua:423 GetStringHeight`、`PetFrame` 重叠 `Quests · 9`。
  - 补全 `C_ActionBar`、`GetActionInfo`、`_fg_exec_secure` 基础命令、`alpha.39` 加上 `.dev` 热更守卫与 200 局部变量闭包封装。
  - 实测：`BeaconReader bits=101/105`，333–698 FPS，零启动 Lua 报错。
- **`addon-v1`–`addon-v5`（圆形图标 + TGA + 崩溃修复）**
  - 用原生 `SetPortraitToTexture` 实现圆形图标（严格限制 `Interface\Icons\*`，修复 `addon-v2` 因 `AutoCast:ClearAllPoints()`/`SetNormalTexture("")` 导致的 `ERROR #132 (0xC0000005)`）。
  - 添加 6 张 128×128 抗锯齿 RGBA TGA 官方风格图标。
  - 修复 `Hub.lua:442 ClosePanelButton` 黑屏与 `Hub.lua:405 nil nine`。
- **`addon-v6` (`bcc96c1`)（还原官方 `Wheel.lua` 逻辑）**
  - 补齐 1.12.1 `GetActionBarPage`/`HasBonusActionBar`/`GetBonusBarIndex`（基于 `GetBonusBarOffset()`）。
  - 修复 `Wheel.SelectPage(p)` 真切页（映射 `PAGE_BARS = { [2]=6, [3]=5, [4]=3 }`）。
  - 实现 `14° / 0.10s` `OnUpdate` 真实旋转滑动动画、弧线滑屏翻页（`along = ax*my - ay*mx`, `1.6x` 比例）和外拉 `FWT_LIFT` 拖拽。
  - 修复 `Context.lua` 主按钮纯黑问题：改用 `GetInventoryItemTexture("player", 16/18)` 显示已装备主手/远程武器图标并动态切换 `CTX_MACRO`。
  - 补 `/stopspelltarget -> SpellStopTargeting()`，追踪 `_fg_auto_attacking` 避免 `AttackTarget()` 误关平砍。
- **`addon-v7` (`0944063`)（修复技能拖不进轮盘）**
  - 把 `Compat1120.lua` 写死返回 `nil` 的 `GetCursorInfo()` 替换为挂钩 `PickupSpell`/`PickupContainerItem`/`PickupInventoryItem`/`PickupMacro`/`PickupAction`/`ClearCursor`/`PlaceAction`/`DropItemOnUnit` 的真实追踪器。
  - `Slotless.lua:receive()` 投放到轮盘时直接调用原生 `PlaceAction((ap-1)*12+i)`，支持槽位互换并防滑屏误触发。
- **`addon-v8` (`dcac7ea`)（Hub 报错 / 拾取框过大 / 窗口闪烁）**
  - 补齐 `SetNormalAtlas`/`SetPushedAtlas`/`SetDisabledAtlas`/`SetHighlightAtlas` 修复 `Hub.lua:207`。
  - `Windows.lua`：`LootFrame` 缩放封顶 `1.0`、`CLOSE_SCALE = 1.0`（保留 `44 dp` 隐藏热区）、`POLL` 从 `0` 改为 `0.08`、`unionHeight` 去掉 `* scale` 混算、增加 `<=2px` 死区消除闪烁。
- **`addon-v9` → `addon-v10` (`e903b1b`)（拾取框跳动 / 内置姓名板 / 铜金 Hub 主题）**
  - `addon-v9` 因 Python 三引号把 `\\` 转成 `\` 导致 `luac5.4` 失败；`addon-v10` 改用 `r'''` + Lua `[[...]]` 原始字符串修复。
  - `Windows.lua` 加入 `LootFrame = true` 到 `SKIP` 彻底消除 `Windows.lua` / `Hud.lua` / 鼠标位置三方抢锚点跳动及 `fadeHud(0.25)` 压暗轮盘。
  - 新增 `Hud.lua` 内置扁平红血条姓名板与 `/fgcheck` 调试命令。
  - `Hub.lua` 与 `Quests.lua` 换上对齐 `site/img/hub.jpg` / `frames.jpg` 的暗棕金铜配色。
- **`addon-v11` (`bc9897b`)**：修复 1.12.1 默认隐藏敌方姓名板（调用 `ShowNameplates()`）并兼容 `Interface\Tooltips\Nameplate-Border`，检测到 `ShaguPlates`/`pfUI` 时自动让位。
- **`addon-v12` (`412922d`)**：
  - 修复 `_fg_call` 传显式 `nil` 给 `TargetNearestEnemy()` 的问题（改为严格 0 参数 `pcall(fn)`），无目标且前向扇区无活怪时补扫一次 `TargetNearestEnemy(1)`。
  - 移除 `Slotless.lua:S.Range` 的 `ActionButton_UpdateRangeIndicator` 提前返回，打通真实四态着色：**超射程红** / **缺蓝蓝** / **不可用灰** / **可用全亮**。
  - 加上对 `DragonflightUI-Reforged` / `ModernSpellBook` 的自动让位兼容。
- **`addon-v13` (`bc917d4`) → `addon-v14` (`6208d7c`)**：
  - `.github/workflows/build-addon-zip.yml` 新增一键完整现代 UI 整合包 `ForeverGo-FULL-UI-$TAG.zip`。
  - `BuffFrame` 固定到宠物环左侧空区并缩放到紧凑尺寸 `0.68`。
- **`addon-v15` (`86be4c3`) → `addon-v16` (`5343f46`)**：
  - 恢复宠物自动施法**双彗星纯圆形旋转金色流光**（6 光点对称绕圆周旋转，无白色方块）。
  - 修复 `addon-v15` 中 `Buttons.lua:490` 因 `ns.Listen(...)` 后紧接 `(function()...end)()` 触发的 Lua 5.0 歧义语法（改为 `do ... end`），并全库扫描确认零同类问题。
  - `placeAura` 直接锚定 `BuffButton0`（1.12.1 下它挂在 `UIParent` 而非 `BuffFrame`）。
- **`addon-v17` (`8f8d6bb`)**：
  - 自动隐藏 `DragonflightUI-Reforged` 的 12 个底部重复框体（`DFRL_MainBar`、`DFRL_ActionBar`、`DFRL_PetBar`、`DFRL_ShapeshiftBar`、`DFRL_PagingContainer`、`DFRL_GryphonContainer`、`DFRLMicroMenuContainer`、`DFRL_NetStatsFrame`、`DFRL_LatencyIndicator`、`DFRL_XPBar`、`DFRL_RepBar`、`DFRLBagToggleButton`）。
  - 小地图左下角添加一键打开世界地图按钮 `ForeverGoMiniMapBtn`（并支持点区域标题打开）。
  - `Hub.lua` 分页 `page.spec.build` 包上 `pcall` 输出具体错误。
- **`addon-v18`（本次提交）**：
  - 生成 256×1 平滑渐变贴图 `art_rail_scrim.tga` 替换齿轮菜单硬边黑块。
  - 修复齿轮菜单无法上下滑动（1.12.1 下 `IsMouseButtonDown` 恒为 `false`，改用 `scroll:OnMouseDown/Up/OnMouseWheel`），并加上 `0.16s` 从右滑入展开动画。
  - 齿轮菜单新增「副本 (`LFT_Toggle`)」和「战场 (`ShowTWBGQueueMenu`)」按钮。
  - 在轮盘左侧增加独立可拖动的「宝宝攻击」按钮 `ForeverGoPetAttackBtn`（三道红爪，对齐官方 `site/img/wheel.jpg`）。
  - `ModernSpellBook` 打开前检查 `ModernSpellBook_DB.lastInitError`：打印具体报错到聊天框并在 `searchBar` 未建时自动回退原版可用法术书。
  - `ForeverGo-FULL-UI` 整合包新增 **`SUCC-bag`** + **`SortBags`**（整合背包 + 一键整理 + 换包）。
- **`addon-v20`（本次提交：技能圈主按钮 Context 状态机 + 1.12.1 兼容垫片修复）**：
  - `Compat1120.lua` 补齐 1.12.1 缺失的交互判定：`UnitIsInInteractRange`（`CheckInteractDistance(unit,2)` 11.11 码）、`UnitHasLootInteraction`（死亡、非玩家、非友善单位）、`UnitIsInteractable`（存活、非玩家、友善或中立 NPC）；`Context.lua` 增加 0.2s 轮询（1.12.1 没有"走近尸体/NPC"事件），主按钮在尸体前显示 `Interface\Cursor\LootAll`、NPC 前显示 `Interact`，`kind="interact"` 时 Beacon bit 19 置位，应用层 Use 键（`CTRL-SHIFT-F1 → INTERACTTARGET`）叠加到主按钮。1.12.1 无 `Interface\Cursor\Unable*` 贴图，`_fg_set_round_icon` 自动回退 `LootAll`/`Interact`；光标贴图不再裁 0.08-0.92；`paint` 增加图标/文案去重，主按钮武器图标优先级保持不变。
  - `Compat1120.lua` 的 `RegisterStateDriver` 从"只认字面 show/hide（且 `hide; show` 恒显示）"升级为 5Hz 求值器：支持 `[combat]/[nocombat]/[pet]/[nopet]/[group]/[solo]` 与 `@unit exists/noexists/harm/help/dead/alive`，非 visibility 状态（如 `line`）写入 `state-<name>` 属性并调用 `OnAttributeChanged` 钩子，`UnregisterStateDriver` 真实移除。修复无目标折叠（`wheelFold`）、战斗隐藏（背包/菜单栏/姿态/图腾/Grid）、宠物环 `[pet]` 显隐、钓鱼行 `state-line`（`channeling` 条件暂不支持）。
  - `C_Spell` 垫片不再遮蔽原生 API：`IsSpellUsable` 调原生 `IsUsableSpell(name)`，`GetSpellName/GetSpellTexture` 走 `GetSpellInfo(id)`，`GetSpellCooldown` 先按名再按动作条，`IsSpellInRange/IsCurrentSpell/IsAutoRepeatSpell` 用图标匹配动作条槽 + `IsActionInRange/IsCurrentAction/IsAutoRepeatAction`；`C_Item.GetItemCount/GetItemCooldown/IsUsableItem/IsEquippedItem` 改背包扫描（0.5s 缓存）+ `C_Container.GetItemCooldown`。技能/物品的缺蓝蓝、不可用灰、超程红、数量与冷却开始生效。
  - `syncMainMacro` 补上 `UnitIsFriend` 的 help 分支；`_fg_exec_secure` 的 `/targetenemy [@softenemy,noexists]` 改为真正"无目标才选敌"（不再对友善/中立目标误切最近敌人）。
  - Slotless 悬停 tooltip 在 1.12.1 用 `GameTooltip:SetSpell`（按名字找法术书槽）/`SetHyperlink`/`SetText` 回退，修复白板提示。
  - 验证：真实 Lua 5.0.3 `luac -p` 全插件通过；模拟 WoW 环境跑通 Context 状态/图标、状态驱动、物品与法术垫片；真机待验证项见第 4 节。

### addon-v21（继续补齐 1.12.1 其余失效功能）
  - **Grid（网格）模式复活**：`GridButtons.lua` 原依赖 `SecureHandlerStateTemplate` 片段与 `Frame:Execute`（1.12.1 均 no-op），`ap/own` 属性从未写入导致 36 个网格技能槽空白。现追加 `Bar.ApplyPage()`（镜像 `Bar.PAGE_SNIPPET`，按主条页/姿态/奖励条算 set，写 `ap/own` 与每按钮 `type/spell/item/macro/action`、空的槽位 `EnableMouse`），`showSet()` 补齐安全属性；监听 `ACTIONBAR_PAGE_CHANGED`/`UPDATE_BONUS_ACTIONBAR`/`UPDATE_SHAPESHIFT_FORM(S)` 与 `state-main/state-combat`；分页按钮 `OnClick` 直接翻页。
  - **轮盘跟随动作条页/姿态**：`FWT_READY` 初始化 `ap/own`；`ACTIONBAR_PAGE_CHANGED`/`UPDATE_BONUS_ACTIONBAR`/姿态事件重新 `_fg_apply_page_1120(Wheel.page)` 再 `showSet()`（此前翻动作条页后轮盘仍显示旧页）。
  - **任务步进（Gossip 对话）**：`C_GossipInfo.GetAvailableQuests/GetActiveQuests` 改从 1.12 原生 `GetGossipAvailableQuests/GetGossipActiveQuests`（title, level 交替）构造，`SelectAvailableQuest/SelectActiveQuest` 传索引；`Context.questFrameStep` 兼容无 ID 的 `GetAvailableQuestInfo`（以序号/标题兜底）；按钮点击在 `Button:Click` 缺失时回退 `OnClick`。
  - **状态驱动条件扩展**：`RegisterStateDriver` 求值器新增 `channeling:<法术名>`（`IsAutoRepeatSpell`）、`bar:<N>`、`shapeshift`；钓鱼行 `state-line`（Fish/Reel in）、Again 浮标提示、钓鱼时 F8 绑定（`state-line` 钩子里直接 `SetBinding` → `CLICK ForeverGoFishingKey` / `INTERACTTARGET`）生效。
  - **绑定覆盖真实化**：`SetOverrideBindingClick` 用 `SetBinding(key,"CLICK …")` + 隐藏代理按钮转发第 5 参数（`Control.lua` 的 `CTRL-SHIFT-*` 命令、`BindEscape`、FISHING_KEYS）；`ClearOverrideBindings` 记录并还原原绑定；`SetOverrideBinding` 仍走 `SetBinding`。
  - **背包**：`secureWindow` 的 `ns.Secure:Execute` 改直接 `Show()/Hide()`（附魔/装备快捷、窗口自动关闭）。
  - **任务追踪**：`C_QuestLog.AddQuestWatch/RemoveQuestWatch/GetQuestWatchType` 映射到经典 `GetQuestLogIndexByID` + 原生 API。
  - 验证：`luac5.0 -p` 全插件通过；模拟环境新增 gossip 解析、`channeling`/`bar:N`/`shapeshift` 驱动、绑定代理转发与还原、网格 `ApplyPage` 单元测试全部通过。

---

## 3. 1.12.1 / Lua 5.0 必知坑位（接手必看）

1. **Lua 5.0 语法限制**：无 `#t`（用 `_fg_len(t)` / `table.getn(t)`）、无 `...`（用 `arg`）、无 `str:find`（用 `string.find`）、无 `str:format`（用 `string.format`）、单函数上限 200 局部变量（用 `do ... end` 隔离作用域！）。
2. **`ambiguous syntax` 坑**：任何语句后**严禁**直接换行接 `(function() ... end)()`，必须用 `do ... end` 或加 `;`。`luac5.4` 与 Lua 5.0 解析差异可能导致 CI 通过但真机报错。
3. **Python 注入 Lua 字符串**：在 `tools/port_addons_1120.py` 里优先用 `r'''...'''` 和 Lua 长字符串 `[[...]]`，避免 `\\` 被吞成非法转义。
4. **`SetPortraitToTexture` 崩溃坑**：只对 `Interface\Icons\*` 路径调用；对 TGA 或 UI 纹理调用会黑图或触发 `ERROR #132`。
5. **1.12.1 缺失 API**：`GetCursorInfo`、`RegisterStateDriver`、`SecureHandlerWrapScript`、`CreateAnimationGroup`、`SetAtlas`/`SetNormalAtlas`、`ActionButton_UpdateRangeIndicator`、`IsMouseButtonDown`、`UNIT_POWER_FREQUENT`、`lockActionBars` CVar、`MaskTexture`。
6. **插件兼容性**：`Stormhand81/DragonflightUI-Reforged` 已重定向至 `Stormhand-dev/DragonflightUI-Reforged`；`DragonflightUI-Reforged v1.3.5` 无自带姓名板模块，姓名板由 `ShaguPlates` 接管。

---

## 4. 待验证 / 待接手事项

1. **真机验证 `addon-v21`（优先）**：
   - 走到可拾取尸体前：轮盘主按钮应变成 `LootAll` 图标，且应用层 Use 键出现在主按钮位置，点按能打开拾取框；对着友善/中立 NPC 应变成 `Interact` 并可用 Use 键对话/交易。
   - 游戏内 `/fwtouch` 查看 `CTRL-SHIFT-F1 = INTERACTTARGET`；若为空，说明 1.12.1 的 `SetBinding` 不接受该键位/命令，需要改走键位设置或其它触发方式。
   - 无目标时技能圈内外弧应折叠（`wheelFold` 开启时）；战斗中背包/菜单栏/姿态/图腾应隐藏；召唤/解散宠物时宠物环应显隐；钓鱼模式主按钮文字应显示 `Fish`，抛竿后显示 `Reel in`（v21 起 channeling 条件生效）；`CTRL-SHIFT-F8` 应随状态绑定抛竿/收竿。
   - 轮盘上的法术应能显示缺蓝蓝 / 不可用灰 / 超程红（超程按动作条槽 `IsActionInRange` 图标匹配）；物品应显示数量与冷却；长按技能应弹出 tooltip。
   - 地面目标为友善 NPC 时点主按钮不再误选最近敌人。
2. **真机验证 `addon-v18`**：
   - 齿轮菜单渐变背景、触控上下滑动、展开滑入动画。
   - 齿轮菜单「副本 (LFT)」与「战场 (PvP)」入口是否正常弹出。
   - 轮盘左侧独立「宝宝攻击」按钮与宠物环内双彗星旋转金色流光。
   - `SUCC-bag` + `SortBags` 整合背包与整理功能（记得在角色选择界面「插件」里勾选启用新加的两个插件！）。
3. **等待用户回传的 2 条精准报错**：
   - `ModernSpellBook` 空白时的 `ModernSpellBook init error:` 聊天框输出（已加自动打印和回退）。
   - `ForeverGo` Hub 面板点击某页签若仍报错，聊天框里的 `FG Hub (pageId):` 红字输出。
   - 若用户仍认为某个技能在范围内不该是灰色，请其运行 `/fgcheck` 回传 `usable/noMana/range` 行。
4. **收尾工作（全部 UI 稳定后）**：
   - 可打一版最终双 APK（如 `turtle-v0.1.0-alpha.40`）将定版 `addons_1120` 固化进双包。
   - 清理 `scratch/` 下临时解压目录与报告 zip。
   - 提醒用户轮换/撤销此前使用过的 GitHub PAT。

### 卡载入进度条诊断（报告包 20270102-063719，非代码改动）
  - 用户上传 `ForeverGo-report-20270102-063719.zip`，已解压分析并写入 `卡载入诊断.md`（工作区根目录）。
  - **时间线结论**：01-01 22:45 启动成功 → 22:51 起卡载入（22:51、01-02 06:34、06:35 三次均 "no exit recorded"）；v20 发布于 23:06、v21 发布于 06:41，都晚于首次卡住 → **与 v20/v21 技能圈修复无关**，对应 v19 的 FULL-UI 整合包（首次打包 pfQuest/pfQuest-turtle/SUCC-bag/SortBags）。
  - 证据：fps 恒 75.1、应用主线程空闲、AutoLogin 输入成功、无新 Errors 崩溃；`Last beacon: none`（插件 UI 从未输出）；FrameXML.log 停在 `Error loading Interface\AddOns\ShaguPlates\libs\libpredict.lua` 与 4 次 `Couldn't find inherited node: ItemButtonTemplate`，之后再无 Loading add-on 行。
  - 最可能根因：FULL-UI 第三方插件在 1.12.1 AddOn 载入阶段挂起，首要 pfQuest/pfQuest-turtle 大数据库（v19 的 `SetCVar("scriptMemory","0")` 在 1.12.1 无效），次要 ShaguPlates master 版 `init/libs.xml` 引用缺失文件。
  - 已验证自身代码：`luac5.0 -p` 全量通过；Lua 5.0 模拟按 toc 加载 `ForeverGo.toc` 全 10 文件无运行期错误；Touch 的加载失败全是模拟环境缺 API。
  - 待用户做二分验证：只用轻量包 `ForeverGo-addon-v21.zip` 启动 → 正常则确认第三方包问题；之后可改构建工作流固定/剔除 pfQuest 与 ShaguPlates 版本。

### addon-v22（修复 1.12.1 卡载入进度条并发布）
  - `.github/workflows/build-addon-zip.yml`：FULL-UI bundle 剔除 v19 引入的 5 个不稳定第三方插件（`pfQuest`、`pfQuest-turtle`、`ShaguPlates`、`SUCC-bag`、`SortBags`），只保留已验证的 ForeverGo 4 件套 + `DragonflightUI-Reforged` + `ModernSpellBook` + `ModernMapMarkers`；发布说明同步更新并提示清空旧第三方目录。
  - 构建期语法校验由 `luac5.4 -p` 升级为真实 Lua 5.0.3 `luac5.0 -p`（与 1.12.1 客户端一致），避免 5.4 放过 5.0 非法语法导致真机加载失败。
  - `Compat1120.lua`：删除 1.12.1 无效的 `SetCVar("scriptMemory", "0")`（pcall 静默吞掉，无法解除 48 MB 上限）。
  - 验证：55 个 Lua 文件全量 `luac 5.0.3 -p` 通过；workflow YAML 解析通过；本地打包 `ForeverGo-addon-addon-v22.zip`（87 files，408 KB）。
  - **发布完成（2027-01-02 07:16 GMT+8）**：`feat/turtle-1181` 与 tag `addon-v21`/`addon-v22` 已推送；Actions `Build Addon 1120 Zip` 对两版均 success，Release 资产齐全。`ForeverGo-FULL-UI-addon-v22.zip` 34,052,646 B（仅 7 个顶层目录，较 v21 的 72 MB 减半），`ForeverGo-addon-addon-v22.zip` 417,228 B。下载后已复核 FULL-UI 内容与 ForeverGo Lua 的 `luac 5.0.3 -p`。

  - **addon-v24（2027-01-02，技能轮盘原版对照补齐 + 白齿轮/中立怪齿轮两 bug + 底层闭包/属性镜像根因）**：
    - `Compat1120.lua`：原生 `SetAttribute`/`GetAttribute` 始终镜像到 `__fg_attrs`（此前原生方法已存在导致安全槽属性读空、所有轮盘槽点击无反应）；宏执行改用 `GetMacroInfo` 第 3 返回值（body）与 `_fg_evalCondGroup`（支持 `nodead`、先解析 `@unit` 再做 help/harm 判断），`/cast` 数字槽转 `名称(等级 N)` 并经 `_fg_castByName` 处理光标引导态；`_fg_performInteract` 统一交互闭环（LootSlot 全拾取 → InteractUnit → InteractNearest(1) → UnitXP interact → TurnOrAction 兜底），`CTRL-SHIFT-F1` 绑到 `CLICK ForeverGoInteractProxy:LeftButton` 代理按钮并提供 `/fginteract status`；`C_GossipInfo` 改为增量合并且修正 5/4 元组解析；`C_Item.DoesItemExistByID`、`SetItemByID`、`C_EditMode.GetLayouts`（补 `activeLayout=1`）、专业钓鱼页签等修正。
    - `Context.lua`：中立可攻击野兽/Critter/Beast 不再判为 `interact`（配合 Compat 的 `UnitIsInteractable`/`UnitHasLootInteraction` 排除条件）；`kind=="interact"` 点击主按钮清攻击宏并调用 `_fg_performInteract` 一次；gossip/任务问候按标题去重，`QUEST_ACCEPTED`/`QUEST_TURNED_IN` 后自动推进下一步；`syncNpc` 无 `UnitGUID` 时用 NPC 名字回退。
    - `Buttons.lua`：白齿轮展开侧栏跳过 `spec` 为 nil 的 id（如 `achievements`）不再崩 `Buttons.lua:1147`，恢复 `lfg`（组队查找）项。
    - `Fishing/Button.lua`：鱼线/收竿与交互键绑定优先走 `_fg_setInteractBindingKey`。
    - `tools/port_addons_1120.py`：step 16 固化以上 Touch/Fishing 手改；新增 step 17 `shadow_for_loop_vars`（修复 Lua 5.0 `for` 循环变量跨轮共享且循环后变 `nil` 导致的闭包捕获 nil，修复目标按钮 `apply`、背包/坐骑/玩具/等级列表 pick、Beacon 提醒类型回调等），块栈以 `outer_do` 种子初始化避免内层 `if ... end` 提前截断；`Compat1120.lua` 内 1 处纹理 getter 循环闭包亦手动同步遮蔽。
    - 验证：55 个 Lua 文件 `luac 5.0.3 -p` 全过；Lua 5.0.3 全插件模拟器 44/44 断言通过、0 加载错误、0 `error skipped` 日志（此前 `Wheel.lua:1048`、`Hud.lua:1683` 报错均消失）。工作流 release body 更新为 v24 说明。


## addon-v25 (2027-01-02)
- Fixed right rail jumping/overlapping/unresponsive icons: removed Dock magnification (`SetScale` feedback loop) and per-frame slide anchor mutation; fixed scale=1; viewport culling via pure arithmetic (`updateRailVisibility`) for 1.12 non-clipping ScrollFrame; child height matches content height; bounded scroll drag tracking (0.35s stillness release) so buttons never stay `SetEnabled(false)`; OnShow/OnHide reset scale/alpha/enabled.
- Fixed loot/interact no-response on pure 1.12 (no ClassicAPI/Interact.dll/UnitXP, cursor parked at (0,0) by APK): removed bogus same-frame TurnOrAction fallback; added `ForeverGo/Bindings.xml` `<Binding name="FOREVERGO_INTERACT">` native binding (CTRL-SHIFT-F1 bound to `FOREVERGO_INTERACT`); `autoLootDefault` CVar synced with `autoLoot` setting on FWT_SETTING and PLAYER_ENTERING_WORLD so screen long-press (0.5s native right click) auto-loots; open loot window still LootSlot-all in Lua; no-backend failures print 6s throttled hint telling user to long-press corpse on screen.
- Parity fixes: `softenemy`/`softfriend` macro/driver unit tokens normalized to `target` on 1.12; `/targetenemy` and `/startattack` evaluate `[...]` conditional groups and `/startattack` uses `IsCurrentAction` attack slot check (`_fg_isAutoAttacking`); `type="spell"` numeric slot casts exact rank via native `CastSpell(slot, book)` (auto-resolving targeting reticle); `spell=6603` calls `AttackTarget()`.
- Generator `tools/port_addons_1120.py` updated to emit all Buttons/Context changes and `Bindings.xml` (verified deterministic). All Lua files pass `luac 5.0.3 -p`; `/tmp/fgtest/test_v25_full.lua` passes 56/56 on real Lua 5.0.3.

## addon-v26 (2027-01-02)
- Fixed v25 rail settings menu cannot scroll up/down: root cause is `IsMouseButtonDown` does not exist in WoW 1.12.1 (added in 2.0.1), Compat stub returned `false` forever. Compat now tracks real mouse button state via native `OnMouseDown`/`OnMouseUp` dispatchers on all wrapped frames, resets on `OnClick`/`PLAYER_ENTERING_WORLD`; `HookScript` native `origGetScript` fallback excludes `OnClick`/`OnMouseDown`/`OnMouseUp`/`PreClick`/`PostClick` to avoid dispatcher self-recursion. Rail drag timeout relaxed to 1.5s, hover test replaced with pure rectangle geometry check, mouse wheel forwarding added to rail icon buttons. Also fixes Hub/Spellbook/GridEdit drag paths that rely on `IsMouseButtonDown`.
- Fixed interact/pickup main button no-response on pure 1.12: root cause is Android `USE` transparent overlay (`Beacon` bit19) intercepting taps on the main button and sending `CTRL-SHIFT-F1`, which never reaches WoW main button click on clients where that key chord chain fails. `Beacon.lua` bit19 now set only for `kind == "fishing"`, so tapping interact main button directly fires WoW `OnClick` (LootSlot-all when loot window open; when no loot window and no Interact DLL present, clear `UIErrorsFrame` + 6s throttled chat hint to long-press corpse 0.5s on screen, which uses native right-click and auto-loot CVar). `_fg_setInteractBinding` verifies binding result and falls back to proxy `CLICK` action.
- Localization (zhCN):
  - ForeverGo 4-folder suite: added `tools/zhCN_literals.py` hooked into `tools/port_addons_1120.py` token-level string literal translation (`FG_ZHCN_MAP`, ~400 entries: Options, Hub pages/settings/whats-new 56 entries, HUD labels, context captions, item menus, GoActions labels with ASCII macro short-names preserved, etc.), plus structural-key guard (`frame=`, `id=`, etc.), protected `"Master"` sound channel and `"Close"` method name. Spellbook and Fishing `Row.lua` forced to built-in `zhCN` strings regardless of `GetLocale()` (client binary is enUS with zhCN patch). `Context.lua` quest step captions hardcoded to Chinese.
  - DragonflightUI-Reforged: vendored zhCN build into `app/src/main/assets/wow/zhCN_addons/DragonflightUI-Reforged` (33 lua files localized: GUI panels, module labels via display-name maps keeping internal keys, profile display names keeping `Default` save key, UTF-8 safe string truncation; fonts switched to `(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF")` so Chinese glyphs render; `.toc` Title/Notes localized).
- Workflow `.github/workflows/build-addon-zip.yml`: packages `DragonflightUI-Reforged-zhCN-$TAG.zip` separately, uses vendored zhCN DragonflightUI-Reforged in FULL-UI bundle instead of fetching upstream English, release publishes 3 zips (`ForeverGo-addon`, `DragonflightUI-Reforged-zhCN`, `ForeverGo-FULL-UI`).
- Verification: 93 lua files pass `luac 5.0.3 -p`; generator deterministic; Lua 5.0.3 simulator `/tmp/fgtest/test_v26_full.lua` passes 63/63 with 0 load errors (including real finger-on-icon rail drag scroll, mouse state tracking, Spellbook zhCN, direct main-button click loot-all).
