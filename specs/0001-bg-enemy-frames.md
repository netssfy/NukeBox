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
2. 每行左侧为职业色血量条、名字、职业图标、旗手和团队标记，右侧为本场累计伤害和治疗；外侧有细黑边框。
3. 血量条在单位绑定时实时更新，未绑定时显示上次值。
4. 已绑定单位的施法条。
5. 点击行：左键选中，右键设焦点。
6. 高亮"我当前的目标"。
7. 敌方职业统计随标题栏宽度自动换行，下方名单随表头高度下移。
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

队友面板见 [0003](0003-bg-ally-frames.md)，配置入口和快捷开关见 [0005](0005-options-and-controls.md)。

## 3. 激活条件

- 进入战场时激活：`PLAYER_ENTERING_WORLD` 触发后，若 `select(2, IsInInstance()) == "pvp"` 就启用，否则禁用并隐藏面板。
- 对局状态：监听 `PVP_MATCH_STATE_CHANGED`，用 `C_PvP.GetActiveMatchState()`。对局结束（`Complete`）后停止定时请求并发起一次最终计分板请求，面板保留到离开战场。
- 禁用时注销所有高频事件（`UNIT_HEALTH` 等）。

## 4. 数据模型

```lua
-- ns.players[nameKey] = record；nameKey 为 C_PvP.GetScoreInfo(i).name（非秘密）
record = {
  name        = "Foo Bar",     -- Forever 为"名 姓"；Retail 为 "Foo-Realm"
  classToken  = "MAGE",
  isEnemy     = true,
  damageText  = <string>,       -- 可为秘密值，仅用于显示
  healingText = <string>,       -- 可为秘密值，仅用于显示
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
- 默认按职业和名字排序；四列表头排序仅使用非秘密字段（`classToken`、`name`、`damageValue`、`healingValue`、`rankValue`）。
- 每次刷新给 `seen` 打上新序号。只有可用于清理的计分板快照才能删除本轮缺席的玩家。空快照、只包含一个阵营或部分行无法读取的快照仅更新可用数据，保留上次名单。玩家离开战场时清空缓存。

## 5. 名单刷新

1. 启用后调用 `SetBattlefieldScoreFaction(-1)`（看到双方），然后 `RequestBattlefieldScoreData()`。
2. 在 `C_Timer.NewTicker(5, RequestBattlefieldScoreData)` 维持刷新。
3. `UPDATE_BATTLEFIELD_SCORE`：
   - 优先用本人的完整名字匹配计分板行，读取该行的阵营；找不到本人时，在战场内使用原生计分板所用的 `GetBattlefieldArenaFaction()`。不依赖玩家 GUID 或队友佐证。
   - 遍历 `1..GetNumBattlefieldScores()`，按字段名读取 `name` / `classToken` / `faction` / `damageDone` / `healingDone`。不要用 `pairs`。
   - `faction ~= myFaction` 的玩家视为敌人。
   - 名单发生变化时重排，并请求重建行（见 §8 战斗锁）。
   - 名单成员和顺序没有变化时也刷新伤害、治疗和军阶文字；选择数值排序时根据最新可读值更新，仅在顺序变化时重排行。
   - 阵营暂不可用时仍读取伤害和治疗，供友方按完整名字匹配。待阵营可用后再生成敌方名单。没有敌方记录时隐藏敌方面板。
4. 重入保护：`SetBattlefieldScoreFaction` 会同步触发 `UPDATE_BATTLEFIELD_SCORE`，需要加一个标志位来防止递归。
5. Forever 平台层只有在本轮所有计分板行都成功解析并包含双方阵营时，才允许名单删除缺席记录。死亡、释放灵魂和等待复活期间的空或不完整数据不会清空名单。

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
| 累计伤害、治疗 | [计分板](https://warcraft.wiki.gg/wiki/Struct_PVPScoreInfo)的 `damageDone`、`healingDone` | `UPDATE_BATTLEFIELD_SCORE` | 秘密数值使用原生计分板同款 `AbbreviateNumbers(value)`，输出直接传给 `FontString:SetText`。普通数值保留 `k` 等缩写。客户端未提供字段时显示 `—` |
| PvP 军阶 | [Forever 计分板](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_PVPMatch/Camelot/PVPMatchTableOverrides.lua)的 `honorLevel` | `UPDATE_BATTLEFIELD_SCORE` | 每个玩家格右侧增加「军阶」列，例如 `R14`。零值或字段缺失时留空。秘密值交给客户端格式化后直接显示。单列、奥山双列和紧凑模式均显示 |
| 血量条 | `UnitHealthMax(unit)` → `SetMinMaxValues(0, max)`；`UnitHealth(unit)` → `SetValue` | `UNIT_HEALTH`、`UNIT_MAXHEALTH`（只处理已绑定 token） | 原样传给控件，不计算百分比；百分比文本用 `UnitHealthPercent(unit, true, CurveConstants.ScaleTo100)` 加 `string.format` |
| 未绑定状态 | — | 解绑时 | 保留上次的值，行的透明度由面板设置决定 |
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
┌ 敌方 10  3战 2法 2牧 1德 ─────────┬─ 伤害 ─┬─ 治疗 ─┐
│          1萨 1猎                   │        │        │
│ [职]█████ 名字 ████ 82% [旗][标]  │  28000 │    900 │
│      ▓▓▓▓ 变形术                   │        │        │
```

- 所有战场默认单列。奥山配置页可切换双列，已有的选择继续有效。双列时每排有两个独立可点击的玩家格，奇数时最后一排只占左格。普通和紧凑模式共用列数设置。血量和名字区域宽 148px。名字超出可用宽度时截断显示，选中与设焦点仍使用完整名字。支持计分板数据时，每格右侧显示伤害和治疗缩写，例如 `3k`、`20k`。秘密数值交由客户端格式化。整块面板可通过 `scale` 缩放。
- 表头根据职业统计调整行数和高度。战斗中沿用已有高度，必要时暂时截断统计，脱战后重新计算。
- 四列支持点击排序：姓名区域按职业排序（同职业按姓名升序）、伤害、治疗、军阶（首次降序），再次点击同列反转方向。默认按职业升序；所有表头常显排序图标，未选中显示菱形 ◆（上下两个三角形拼合），选中列显示 ▲ 或 ▼，双列布局的两组表头操作同一个名单。敌我面板独立保存排序选择。
- 伤害、治疗和军阶使用计分板提供的非秘密原始数值。当前值暂时受保护或缺失时保留本场最近一次可读的排序数值，尚无可读历史的项目排在末尾；同值按姓名及唯一键确定顺序。受限排序用灰色方向标记，战斗锁定等待重排时用橙色方向标记，表头悬停说明状态。离开战场清除历史。计分板刷新时重新排序；战斗锁定期间保留当前行内容与点击目标的对应，排队到脱战后应用最新名单和排序。第一列保留标题拖动功能。
- 点击数值表头及脱战时主动请求战场计分板，收到更新后重新排序。表头悬停显示可用于排序人数（包括历史值）和总人数。若脱战点击时全部数值不可读且没有历史值，在聊天框提示原因；升降序仍保留，后续数据可用时自动应用。
- 验证：在 `/nb test 40` 中确认所有表头默认显示排序图标，点击各两次检查职业分组和数值升降序，双列两组标题同步；实战验证每次计分板更新、秘密值由可读变为不可读时保留历史顺序、恢复可读时自动更新，以及战斗中点击后脱战重排，确保点击选中对应名字。
- 敌人数达到 `compactAt`（默认 16）时启用紧凑模式，行高 14px，隐藏职业图标、施法条和血量百分比，保留伤害和治疗列。
- 敵方面板不透明度默认 80%，可在详细配置中独立调整。当前目标行有黄色边框。旗手行显示旗帜图标并带橙色边框。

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
  enemies   = { enabled = true, point = { "CENTER", "UIParent", "CENTER", 300, 0 }, scale = 1.0, opacity = 80 },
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
| `/nb config` | 打开游戏内配置，见 [0005](0005-options-and-controls.md) |
| `/nb lock` / `unlock` | 锁定 / 解锁拖动 |
| `/nb scale <0.5-2>` | 缩放两个面板 |
| `/nb test [10\|15\|40]` | 切换测试模式：假敌人 + 假队友，模拟血量、施法、伤害和治疗 |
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

- 用 `/nb test 40` 检查军阶列及奥山双列标题对齐。实战对照原生计分板，检查军阶刷新和未评级留空，包含受 PvP 限制的场景 **[待验证]**。

- 模拟本人 GUID 不可读、阵营暂不可用及阵营恢复，核对友方数据独立更新、敌方仅在有记录时显示。实战中对照原生计分板的伤害和治疗字段 **[待验证]**。

- 死亡、释放灵魂和复活期间，模拟空计分板、只返回己方以及部分行不可用，确认名单保留且仍可更新可读的数据。随后提供完整的双方计分板，确认真正离场的玩家被移除。离开战场后名单清空。死亡时客户端具体返回的快照 **[待验证]**。
- 使用 `/nb test 40` 检查职业统计完整换行，首行不与表头重叠，伤害和治疗数值与列标题对齐。实战对照原生计分板，确认名单不变时两列仍刷新；秘密值期间的实际显示 **[待验证]**。
- 使用 `/nb test 40` 点击治疗、伤害表头确认方向反转；实战脱战后点击表头，检查箭头、悬停可排序人数、全部不可读时的提示，以及计分板更新后是否自动应用排序 **[待验证]**。

1. 在战歌峡谷开局 10 秒内敌方名单完整（人数等于计分板上的敌方人数），职业和颜色正确；名字显示为完整的"名 姓"。
2. 选中或者在姓名板上看到某个敌人后，该行血量条在 1 秒内开始跟随实际血量变化；离开视野后保留上次血量。
3. 敌方旗手拿旗后，该行出现旗手标记，并且持续更新血量。
4. 左键点击行能选中对应的敌人；右键能设焦点，并保持原来的目标。
5. 战斗中有人加入或退出时不报 Lua 错误，脱战后布局修正。
6. 整场比赛 BugSack 中没有本插件的错误，尤其是 "attempt to compare a secret value" 这一类。
7. `/reload` 之后名单能恢复。
8. 用 40 人测试模式预览奥山默认单列并切换双列，用 10 和 15 人模式验证单列。调节双方不透明度并重载，确认绑定和未绑定的敌人使用同一面板设置。实战检查列数切换、两列独立点击和计分数据 **[待验证]**。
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
