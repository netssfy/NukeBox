# 0001 — 战场敌方名单面板（NukeBox）

- 状态：Draft
- 日期：2026-12-15
- 插件目录：`NukeBox/`（与 [0002](0002-bg-class-markers.md)、[0003](0003-bg-ally-frames.md) 共用一个插件）
- 依赖：无（不内嵌 Ace3 或其他库）
- 目标客户端：**v1 只做 WoW Forever**（`## Interface: 16001`）。Retail Midnight（120107）放到后续版本，届时新增 `Platform/Retail.lua` 并在 TOC 里加上接口号。
- 平台限制：[Forever](platform/forever.md)，以及它所基于的 [Retail Midnight](platform/retail-midnight.md)

## 1. 背景与目标

在战场中显示敌方全体成员：职业、血量、关键冷却，以及其他对战术有用的信息。

**可行性结论（摘要）**

- 名单、职业、旗手标记、点击选中：可行。专精列已取消（Forever 只有天赋分支，计分板拿不到，见 [Forever](platform/forever.md) §3）。
- 血量和施法条：只对"当前能看到的"敌人可行，也就是姓名板可见、或者是目标 / 焦点 / 旗手。
- **任意关键技能冷却：不可行**（Forever 禁止插件注册 CLEU，敌方 spellID 是秘密值）。PvP 饰品冷却在战场也拿不到（见 §2 不做）。

## 2. 范围

### v1 做

1. 敌方名单面板，覆盖 Forever 全部 4 个战场：战歌峡谷 10v10、阿拉希盆地 15v15、黑矛群岛 15v15、奥特兰克山谷 40v40。
2. 每行显示（风格 B，仿暴雪团队框架）：职业色血量条铺满整行，名字画在条上，左侧职业图标，右侧旗手标记、团队标记；细黑边框。
3. 血量条在单位绑定时实时更新，未绑定时显示上次值并变暗。
4. 已绑定单位的施法条。
5. 点击行：左键选中，右键设焦点。
6. 高亮"我当前的目标"。
7. 敌方职业统计（标题栏："3 战 2 法 ..."）。
8. 测试模式（假数据，可以在主城里调整布局）。
9. 拖动、缩放、锁定，以及保存设置。

### v1 不做（含原因）

| 功能 | 原因 |
| ---- | ---- |
| 任意技能冷却追踪 | 不可行，见 [Retail Midnight](platform/retail-midnight.md) §3 |
| PvP 饰品冷却 | `ARENA_COOLDOWNS_UPDATE` 在战场不触发（BGEFixed `Trinket.lua` 216–222 因此在战场隐藏饰品）；`Cooldown:SetCooldownFromDurationObject` 在文档中标为 protected。v2 再评估 |
| 专精列 | Forever 没有专精，只有天赋分支；计分板 `talentSpec` 不可用。已取消 |
| 角色排序 / 治疗标记 | `roleAssigned` 是秘密值 |
| 竞技场 | Forever 没有竞技场 |
| Retail Midnight 支持 | v1 先做 Forever；见文件头 |
| DR 显示 | 依赖未验证的新事件，放到 v2 |
| 距离淡出 | 结果经常是秘密值，放到 v2 |
| 选项 GUI | v1 只用斜杠命令 |

队友面板已改为 v1 做，见 [0003](0003-bg-ally-frames.md)。

## 3. 激活条件

- 进入战场时激活：`PLAYER_ENTERING_WORLD` 触发后，若 `select(2, IsInInstance()) == "pvp"` 就启用，否则禁用并隐藏面板。
- 对局状态：监听 `PVP_MATCH_STATE_CHANGED`，用 `C_PvP.GetActiveMatchState()`。对局结束（`Complete`）后停止刷新，面板保留到离开战场。
- 禁用时注销所有高频事件（`UNIT_HEALTH` 等）。

## 4. 数据模型

```lua
-- ns.players[nameKey] = record；nameKey 为 C_PvP.GetScoreInfo(i).name（非秘密）
record = {
  name        = "Foo Bar",     -- Forever 为"名 姓"；Retail 为 "Foo-Realm"
  classToken  = "MAGE",
  isEnemy     = true,
  -- 以下为运行时
  unit        = nil | "arena1" | "nameplate7" | "target" | "focus",
  carrier     = false,          -- 是否持旗 / 持球
  raidIcon    = nil | 1..8,
  row         = <Button>,       -- 绑定的 UI 行
  seen        = <number>,       -- 最后一次在计分板出现的刷新序号，用于清理退出者
}
ns.order = { nameKey, ... }      -- 按 classToken、name 排序
```

- **主键用 `name`**：GUID 在对局中是秘密值，不能当表键。
- 排序只用非秘密字段（`classToken`、`name`）。
- 每次刷新给 `seen` 打上新序号，没被打上的记录就是已离开的玩家，删除。

## 5. 名单刷新

1. 启用后调用 `SetBattlefieldScoreFaction(-1)`（看到双方），然后 `RequestBattlefieldScoreData()`。
2. 在 `C_Timer.NewTicker(5, RequestBattlefieldScoreData)` 维持刷新。
3. `UPDATE_BATTLEFIELD_SCORE`：
   - 确定己方阵营：pcall 调用 `C_PvP.GetScoreInfoByPlayerGuid(UnitGUID("player"))`，并检查它的 `faction` / `name` 非秘密；结果缓存到本场结束。
   - 遍历 `1..GetNumBattlefieldScores()`，按字段名读取 `name` / `classToken` / `faction`。不要用 `pairs`。
   - `faction ~= myFaction` 的玩家视为敌人。
   - 名单发生变化时重排，并请求重建行（见 §8 战斗锁）。
4. 重入保护：`SetBattlefieldScoreFaction` 会同步触发 `UPDATE_BATTLEFIELD_SCORE`，需要加一个标志位来防止递归。

## 6. 单位绑定

目标是为每个敌人找到一个当前有效的直接 unit token。优先级如下（参照 BGEFixed `Main.lua` 1485）：

1. `arenaN`：战场中旗手会以 arenaN 出现（战歌峡谷、黑矛群岛）。来源事件是 `ARENA_OPPONENT_UPDATE(unit, reason)`，reason 为 `seen` / `unseen` / `destroyed` / `cleared`。Forever 上 **[待验证]**。
2. `nameplateN`：`NAME_PLATE_UNIT_ADDED` / `NAME_PLATE_UNIT_REMOVED`。Forever 上 ADDED 可能早于单位数据就绪：第一次匹配失败时用 `C_Timer.After(0.1, ...)` 再试一次。
3. `target`：`PLAYER_TARGET_CHANGED`。
4. `focus`：`PLAYER_FOCUS_CHANGED`。

**匹配算法**（token → record），统一放在抽象层 `ns.Platform.UnitKey(unit)`，由 API 层实现：

```text
if not UnitExists(unit) or UnitIsPlayer(unit) == false then 放弃
local n, s = UnitName(unit)            -- Forever: s 为姓；Retail: s 为服务器
if issecretvalue(n) or issecretvalue(s) or type(n) ~= "string" or n == "" or n == UNKNOWNOBJECT then 放弃
if s and s ~= "" then
  key = n .. SEP .. s                  -- SEP: RegionalUniqueNamesEnabled() 时为
                                       -- Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR，否则 "-"
else
  key = n
end
record = ns.players[key]
```

- Forever 名字没有服务器部分，不调用 `GetNormalizedRealmName`（2026-11 hotfix 后返回空值）。做法参照 BGEFixed `Main.lua` 66–68、128–190。
- 计分板 `name` 是否就是完整的"名 姓"，以及分隔符是不是空格 **[待验证]**。如果计分板只给名字，主键退化为"名"，同名玩家会冲突，需要在实现前确认。
- 一个 record 可能同时被多个 token 命中，此时取优先级最高的那个。token 失效（REMOVED、cleared、目标切换）后重新选。
- PvP 中玩家单位的名字不是秘密值（`SecretWhenUnitNameIdentityRestricted`）。这是绑定能成立的前提；如果失效，绑定会退化为只能绑旗手（arenaN）。

## 7. 每行数据更新

| 元素 | 数据来源 | 更新事件 | 秘密值处理 |
| ---- | -------- | -------- | ---------- |
| 职业图标 / 颜色 | `classToken` → `C_ClassColor.GetClassColor`、职业图标图集 | 名单刷新 | `classToken` 是秘密值时用灰色和问号 |
| 名字 | `name`（Forever 显示完整"名 姓"；Retail 去掉服务器后缀） | 名单刷新 | 非秘密 |
| 血量条 | `UnitHealthMax(unit)` → `SetMinMaxValues(0, max)`；`UnitHealth(unit)` → `SetValue` | `UNIT_HEALTH`、`UNIT_MAXHEALTH`（只处理已绑定 token） | 原样传给控件，不计算百分比；百分比文本用 `UnitHealthPercent(unit, true, CurveConstants.ScaleTo100)` 加 `string.format` |
| 未绑定状态 | — | 解绑时 | 保留上次的值，整行 alpha 设为 0.5 |
| 施法条 | `UnitCastingInfo` / `UnitChannelInfo`（图标、名字），`UnitCastingDuration` / `UnitChannelDuration` → `SetTimerDuration` | `UNIT_SPELLCAST_START` / `_STOP` / `_FAILED` / `_INTERRUPTED` / `_CHANNEL_START` / `_CHANNEL_STOP`（只处理已绑定 token） | 只显示 |
| 饰品冷却 | v1 不做，见 §2 | — | — |
| 旗手标记 | `ARENA_OPPONENT_UPDATE` + 扫描 `arena1..2`（`UnitExists`）；arena1 = 部落旗手、arena2 = 联盟旗手（BGEFixed `ObjectiveAndRespawn.lua` 212–213） | 同左；`reason == "cleared"` 时解绑 | v1 不解析 `CHAT_MSG_BG_SYSTEM_*`（依赖本地化文本） |
| 团队标记 | `GetRaidTargetIndex(unit)` | `RAID_TARGET_UPDATE` | 是秘密值时不显示 |
| 目标高亮 | `UnitName("target")` 匹配 key | `PLAYER_TARGET_CHANGED` | 是秘密值时不高亮 |

v1 不估算饰品冷却：BGEFixed 的估算冷却只靠"有人用了饰品"这样的全局事件，无法知道是谁，误报多。

## 8. 战斗锁与安全按钮

- 每行是 `CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")`，并调用 `RegisterForClicks("AnyUp", "AnyDown")`。
  - `type1 = "macro"`，`macrotext1 = "/cleartarget\n/targetexact " .. displayName`
  - `type2 = "macro"`，`macrotext2 = "/targetexact " .. displayName .. "\n/focus\n/targetlasttarget"`
  - `displayName` 在 Forever 上是"名 姓"，带空格。`/targetexact` 对带空格名字的处理 **[待验证]**。
- 不使用 SecureHandler 片段（`SecureHandlerWrapScript`、`SetAttribute("_onclick", ...)` 等）：Forever beta 报告片段无法编译。
- 行的创建、`SetAttribute`、`SetPoint`、`Show` / `Hide`、父框体移动和缩放，都**只能在 `not InCombatLockdown()` 时执行**。
- 战斗中名单变化时，只更新非安全子控件（文字、血量条、冷却），把重建请求放进队列 `ns.pendingLayout = true`，在 `PLAYER_REGEN_ENABLED` 执行。
- 预创建行池：激活时按战场人数上限预建（战歌 10 行，阿拉希 / 黑矛群岛 15 行，奥特兰克 40 行）。这样即使战斗中有人加入，也只需填数据。

**已知限制**：战斗中有新人加入时，他的行可能还没有绑定 macrotext，点了没反应。脱战后会自动修复。

## 9. UI 布局

```text
┌ 敌方 10  3战 2法 2牧 1德 1萨 1猎 ─────────┐   ← 标题栏（可拖动，锁定后隐藏）
│ [职]█████ 名字 ███████████░░░░ 82% [旗][标] │   ← 职业色血量条铺满整行
│      ▓▓▓▓ 变形术                          │   ← 施法条（无施法时隐藏）
├──────────────────────────────────────────┤
│ ...                                      │
```

- 行高默认 24px，宽 200px，可通过 `scale` 整体缩放。血量条用 `Interface\TargetingFrame\UI-StatusBar`，底色为职业色的 25% 亮度，外框 1px 黑边。
- 敌人数 >= `compactAt`（默认 16，即奥特兰克 40 人）时启用**压缩模式**：行高 14px，只保留职业色血量条 + 名字，隐藏施法条和百分比。
- 未绑定行的 alpha 为 0.5。当前目标行有黄色边框。旗手行显示旗帜图标并带橙色边框。

## 10. 设置（SavedVariables）

`.toc`：

```text
## Interface: 16001
## Title: NukeBox
## SavedVariables: NukeBoxDB
```

Retail 支持时改为 `## Interface: 16001, 120107`，不另建 `_Forever.toc`。

```lua
NukeBoxDB = {
  version   = 1,
  enemies   = { point = { "CENTER", "UIParent", "CENTER", 300, 0 }, scale = 1.0 },
  allies    = { point = { "CENTER", "UIParent", "CENTER", -300, 0 }, scale = 1.0 },  -- 见 0003
  locked    = false,
  showCast  = true,
  compactAt = 16,      -- 人数 >= 此值启用压缩模式
  markers   = { ... }, -- 见 0002 §8
}
```

- 在 `ADDON_LOADED`（`arg1 == addonName`）时初始化：缺失的字段用默认值补齐；`version` 不匹配时迁移。
- 职业标记的设置在子表 `markers`，见 [0002](0002-bg-class-markers.md) §8；队友面板见 [0003](0003-bg-ally-frames.md)。

## 11. 斜杠命令

`/nb`

| 命令 | 作用 |
| ---- | ---- |
| `/nb` | 打印帮助 |
| `/nb lock` / `unlock` | 锁定 / 解锁拖动 |
| `/nb scale <0.5-2>` | 缩放两个面板 |
| `/nb test [10\|15\|40]` | 切换测试模式：假敌人 + 假队友，随机血量和施法 |
| `/nb allies on\|off` | 队友面板开关，见 [0003](0003-bg-ally-frames.md) |
| `/nb reset` | 重置位置和设置 |
| `/nb markers ...` | 头顶职业标记，见 [0002](0002-bg-class-markers.md) §8 |

战斗中执行布局类命令时，先排队，脱战后生效，并打印提示。

## 12. 文件结构（按 AGENTS.md「Multi-client layering」分三层）

```text
NukeBox/
  NukeBox.toc       -- 加载顺序：Platform/Platform.lua → Platform/<Client>.lua → Logic/ → UI/ → Core.lua
  Platform/
    Platform.lua    -- 抽象层：ns.Platform 接口契约、客户端检测、能力标记 Supports.*
    Forever.lua     -- API 层：Forever 实现（"名 姓"主键、计分板读取、arenaN）；非 Forever 时直接 return
  Logic/
    Roster.lua      -- 业务层：名单（保留双方）、敌方判定、排序、清理退出者（只调 ns.Platform）
    Units.lua       -- 业务层：token 绑定与解绑（主键来自 ns.Platform.UnitKey）
    NameplateCVars.lua -- 业务层：0002 的姓名板 CVar 保存 / 恢复
  UI/
    Frames.lua      -- 面板、行池、布局、安全属性、战斗锁队列（敌方与队友共用）
    Elements.lua    -- 血量 / 施法 / 标记更新
    Allies.lua      -- 0003 队友面板
    Markers.lua     -- 0002 头顶职业标记
    TestMode.lua    -- 假数据
  Core.lua          -- 事件分发、激活 / 禁用、SavedVariables、斜杠命令
```

抽象层接口（初稿，实现时确定）：

| 接口 | 说明 |
| ---- | ---- |
| `ns.Platform.client` | `"forever"` / `"retail"`，仅供调试打印，业务层不得据此分支 |
| `ns.Platform.Supports` | 能力标记：`CarrierUnits`、`CastDuration`、`HealthPercentText`、`FriendlyNameplates` |
| `ns.Platform.Battlegrounds` | 当前客户端的战场列表与人数上限（行池大小） |
| `ns.Platform.IsInBattleground()` | 是否在战场 |
| `ns.Platform.ReadScoreboard()` | 返回规范化数组 `{ key, displayName, classToken, isEnemy }`；己方阵营未确认时返回 nil |
| `ns.Platform.RequestScores()` | 请求刷新计分板（含重入保护） |
| `ns.Platform.UnitKey(unit)` | 单位 → 名单主键；拿不到返回 nil |
| `ns.Platform.TargetMacro(displayName)` / `FocusMacro(displayName)` | 生成点击用 macrotext |
| 0002 新增 | `GetNamePlateFrame`、`IsPlayerUnit`、`UnitClassToken`、`UnitSide`、`ClassIcon`、`NameplateCVars`、`Supports.FriendlyNameplates`，见 [0002](0002-bg-class-markers.md) §7 |

- 业务层和 UI 层不出现 `WOW_PROJECT_*`、`C_PvP.*`、`GetBattlefieldScore*`。
- 所有文件都以 `local addonName, ns = ...` 开头，并在文件顶部缓存热点全局函数。
- 全局符号只有 `NukeBoxDB`、`SLASH_NUKEBOX1`（以及 `SlashCmdList.NUKEBOX`）。

## 13. 未决问题

1. ~~奥特兰克 40v40 的布局~~ → 压缩模式（已定）。
2. ~~是否需要队友面板~~ → 做，见 [0003](0003-bg-ally-frames.md)（已定）。
3. ~~视觉风格~~ → 风格 B，仿暴雪团队框架（已定）。
4. 饰品冷却：v1 不做；v2 是否做"估算模式"（默认关闭）？
5. v2 优先级：DR、距离淡出、死亡倒计时、Retail 支持？
6. ~~专精列~~ → 取消（已定）。

## 14. 验收标准

1. 在战歌峡谷开局 10 秒内敌方名单完整（人数等于计分板上的敌方人数），职业和颜色正确；名字显示为完整的"名 姓"。
2. 选中或者在姓名板上看到某个敌人后，该行血量条在 1 秒内开始跟随实际血量变化；离开视野后变暗。
3. 敌方旗手拿旗后，该行出现旗手标记，并且持续更新血量。
4. 左键点击行能选中对应的敌人；右键能设焦点，并保持原来的目标。
5. 战斗中有人加入或退出时不报 Lua 错误，脱战后布局修正。
6. 整场比赛 BugSack 中没有本插件的错误，尤其是 "attempt to compare a secret value" 这一类。
7. `/reload` 之后名单能恢复。
8. 测试模式能在主城显示 40 行并且可以拖动。
9. 插件在 `_forever_/Interface/AddOns/` 下被 Forever 客户端识别为兼容版本（插件列表里不显示"过期"）。

## 15. 测试计划

| 场景 | 方法 |
| ---- | ---- |
| 布局 / 测试模式 | 在主城执行 `/nb test` |
| 秘密值兼容 | 在野外执行 `/console addonPvPMatchRestrictionsForced 1` 和 `/console addonCombatRestrictionsForced 1`，开测试模式，选中或姓名板显示 NPC / 玩家，确认没有报错 |
| 名单、阵营、名字格式 | 阿拉希盆地 / 黑矛群岛：打印一次计分板 `name` 与 `UnitName("target")`，确认主键一致 |
| 旗手 | 战歌峡谷 / 黑矛群岛 |
| 40 人 | 奥特兰克山谷 |
| 战斗锁 | 战斗中让队友进出队伍 / 等待补人 |

开发期间开启 `/console scriptErrors 1` 或使用 BugSack。

## 参考

- [Secret Values — warcraft.wiki.gg](https://warcraft.wiki.gg/wiki/Secret_Values)
- [Patch 12.0.0 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes)
- [Patch 12.0.1 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.1/API_changes)
- [Patch 12.0.5 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.5/API_changes)
- [BattleGroundEnemiesFixed](https://www.wowinterface.com/downloads/info27022-BattleGroundEnemiesFixed)（源码对照）
- [平台文档：WoW Forever](platform/forever.md)、[Retail Midnight](platform/retail-midnight.md)
- [ForeverAPI](https://zmarotrix.github.io/ForeverAPI/)（Forever 客户端 API 探针数据）
