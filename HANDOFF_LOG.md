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

1. **真机验证 `addon-v18`**：
   - 齿轮菜单渐变背景、触控上下滑动、展开滑入动画。
   - 齿轮菜单「副本 (LFT)」与「战场 (PvP)」入口是否正常弹出。
   - 轮盘左侧独立「宝宝攻击」按钮与宠物环内双彗星旋转金色流光。
   - `SUCC-bag` + `SortBags` 整合背包与整理功能（记得在角色选择界面「插件」里勾选启用新加的两个插件！）。
2. **等待用户回传的 2 条精准报错**：
   - `ModernSpellBook` 空白时的 `ModernSpellBook init error:` 聊天框输出（已加自动打印和回退）。
   - `ForeverGo` Hub 面板点击某页签若仍报错，聊天框里的 `FG Hub (pageId):` 红字输出。
   - 若用户仍认为某个技能在范围内不该是灰色，请其运行 `/fgcheck` 回传 `usable/noMana/range` 行。
3. **收尾工作（全部 UI 稳定后）**：
   - 可打一版最终双 APK（如 `turtle-v0.1.0-alpha.40`）将定版 `addons_1120` 固化进双包。
   - 清理 `scratch/` 下临时解压目录与报告 zip。
   - 提醒用户轮换/撤销此前使用过的 GitHub PAT。
