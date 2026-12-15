# WoW Forever (1.60.x) PvP 插件 API 限制与可行性

- 状态：Draft
- 日期：2026-12-15
- 适用客户端：WoW Forever（产品 `wowf`，内部代号 Camelot），游戏版本 1.60.1，`## Interface: 16001`
- 关系：本文只记录 Forever 与 [Retail Midnight](retail-midnight.md)（12.x）的**差异**。没提到的规则按 Retail Midnight 文档执行。

## 1. Forever 是什么

| 项目 | Forever | 来源 |
| ---- | ------- | ---- |
| 世界 | 原版世界 + 新区域，等级上限 60 | [wowforeverguides: patterns](https://wowforeverguides.com/addons/patterns) |
| UI / API | Mainline 12.x 系（"12.1.5 中绝大多数 API"），**不是** Classic API | 同上；[wowforeveraddons: API](https://wowforeveraddons.com/articles/wow-forever-addon-api) |
| 客户端 | 与 Retail 同一可执行文件，安装目录 `_forever_` | 同上（引 WowUp 源码） |
| 插件目录 | `World of Warcraft/_forever_/Interface/AddOns/` | [ForeverAPI README](https://github.com/zmarotrix/ForeverAPI) |
| 项目 ID | `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`（18），live 1.60.1.71139 | [Blizzard ProjectConstants（Gethe 镜像）](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_ProjectConstants/Camelot/ProjectConstants.lua) |
| Secret Values | 有。`UnitHealth` / `UnitPower` 等**脱战也总是秘密值** | [ForeverAPI restrictions.md](https://zmarotrix.github.io/ForeverAPI/) "Always secret" |
| 战斗日志 | `COMBAT_LOG_EVENT_UNFILTERED` 标为 protected；插件注册会触发 `ADDON_ACTION_FORBIDDEN` | ForeverAPI `events.md` 第 480 行、`restrictions.md` 第 161 行 |
| 测试 CVar | `addonPvPMatchRestrictionsForced`、`addonCombatRestrictionsForced` 等都存在 | ForeverAPI `cvars.md` 第 19–28 行 |

检测写法：

```lua
local IS_FOREVER = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT
```

## 2. PvP 内容

Forever 有 4 个战场，没有竞技场，也没有评级战场。

| 战场 | 规模 | 等级 | 玩法 | 旗 / 携带物 |
| ---- | ---- | ---- | ---- | ----------- |
| 战歌峡谷 | 10v10 | 10–60 | 夺旗，3 次获胜 | 有 |
| 阿拉希盆地 | 15v15 | 20–60 | 5 资源点 | 无 |
| 黑矛群岛（Forever 新增） | 15v15 | 30–60 | 4 控制点 + 中央旗 | 有 |
| 奥特兰克山谷 | 40v40 | 51–60 | 塔 / 墓地 / 矿 / 将军 | 无 |

来源：[wowhandbook: Battlegrounds](https://wowhandbook.com/pvp/battlegrounds/)、[Blizzard: How PvP Progression Works](https://news.blizzard.com/en-us/article/24303316/how-pvp-progression-in-world-of-warcraft-forever-works)。BGEFixed 的 `Data.SupportsArena` 也不包含 Camelot（`Data.lua` 33–35）。

## 3. 与 Retail Midnight 的差异

| 项目 | Retail Midnight | Forever | 影响 |
| ---- | ---------------------- | ------- | ---- |
| 名字格式 | `Name-Realm`，同服时可能只有 `Name` | 区域唯一的 **"名 姓"**，没有服务器。`UnitName` 第二个返回值是**姓**。分隔符为 `Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR`，由 `RegionalUniqueNamesEnabled()` 判断是否启用 | 名单主键和单位匹配必须用 "名" + 分隔符 + "姓"，不能拼 `-Realm`（BGEFixed `Main.lua` 66–68、128–190） |
| 服务器信息 | 正常 | 2026-11 hotfix 后 `GetRealmID` / `GetRealmName` 返回空值 | 不要依赖服务器名 |
| 专精 | 每职业多个专精，`talentSpec` 是专精名 | 每职业只有一个起始专精。"专精"实际是天赋分支（talent group），名字由 `C_Traits.GetGroupDisplayInfoByTreeID` 查询，职业天赋树 ID 见 BGEFixed `Modules/SpecName.lua` 117–129 | `talentSpec` 的内容在 Forever 上是什么 **[待验证]**。BGEFixed 在 Forever 上把专精模块设为 `alliesOnly`（`SpecName.lua` 106），所以敌方专精很可能拿不到 |
| 角色 | `roleAssigned` 是秘密值 | 同样是秘密值；BGEFixed 测试模式在 Forever 上把所有人都当 `DAMAGER`（`Main.lua` 779） | 不做角色 |
| 竞技场 | 有 | 无 | 不写竞技场分支 |
| arenaN 在战场中（旗手） | 有 | `ARENA_OPPONENT_UPDATE` 在 Forever 探针中触发过 1650 次（ForeverAPI `events.md` 95）；BGEFixed 的旗手模块没有 `SupportsArena` 判断，直接用 arenaN（`Modules/ObjectiveAndRespawn.lua` 174、427） | 战歌、黑矛群岛的旗手绑定方案沿用 Retail Midnight 文档 **[待验证]** |
| PvP 饰品 | 有 | `C_PvP.GetArenaCrowdControlInfo` / `GetArenaCrowdControlDuration` 存在，`ARENA_COOLDOWNS_UPDATE` 触发过 23 次 | 只在旗手（arenaN）上可能有数据 **[待验证]** |
| 计分板 | `C_PvP.GetScoreInfo` | 存在。`GetNumBattlefieldScores`、`RequestBattlefieldScoreData`、`SetBattlefieldScoreFaction` 也都在，暴雪自己的 `Blizzard_PVPMatch/Camelot/*` 在用 | 名单方案不变 |
| 姓名板 | 正常 | `NAME_PLATE_UNIT_ADDED` 可能在单位数据就绪前触发 | 收到后 `C_Timer.After(0.1, ...)` 再读一次 |
| 安全模板 | 正常 | Beta 69913 报告受限片段（SecureHandler snippet）无法编译 | 只用 `SecureActionButtonTemplate` 的 `type` / `macrotext` 属性，不用 SecureHandler 片段 **[live 待验证]** |

## 4. API 状态（ForeverAPI 探针）

✅ 表示 API 在游戏里存在。"秘密"标记来自暴雪文档，**探针没有在战场中验证过**。

| API / 事件 | 状态 | 文档标记 |
| ---------- | ---- | -------- |
| `C_PvP.GetScoreInfo` / `GetScoreInfoByPlayerGuid` | ✅ | `SecretInActivePvPMatch` |
| `C_PvP.GetActiveMatchState`、`PVP_MATCH_STATE_CHANGED` | ✅ | — |
| `C_PvP.IsBattleground` | ✅ | — |
| `UPDATE_BATTLEFIELD_SCORE` | ✅ | — |
| `CHAT_MSG_BG_SYSTEM_ALLIANCE` / `_HORDE` / `_NEUTRAL` | ✅ | — |
| `UnitName` | ✅ | `SecretWhenUnitNameIdentityRestricted` |
| `UnitClass` | ✅ | 身份受限时为秘密值 |
| `UnitGUID` / `UnitHealthMax` / `UnitCastingInfo` | ✅ | 参数类型 `UnitTokenPvPRestrictedForAddOns` |
| `UnitCastingDuration` | ✅ | 总是秘密值（只能交给控件） |
| `C_PvP.GetArenaOpponentSpec` | ⛔ 不存在 | — |

来源：ForeverAPI `docs/systems/PvpInfo.md`、`docs/systems/Unit.md`、`docs/events.md`、`docs/globals-undocumented.md`。

## 5. 可行性矩阵（Forever）

| 功能 | 结论 | 说明 |
| ---- | ---- | ---- |
| 敌方名单：名字、职业、职业色 | ✅ 可行 | 同 Retail Midnight |
| 专精 / 天赋分支名 | ❓ 未知 | 见 §3；拿到非秘密字符串才显示 |
| 角色 | ❌ | 同 Retail Midnight |
| 血量（可见单位） | ✅ 可行 | 秘密值原样喂给 StatusBar |
| 施法条（可见单位） | ✅ 可行 | `UnitCastingDuration` → `SetTimerDuration` |
| 旗手标记与血量 | ⚠️ 大概率可行 | 依赖战场中的 arenaN **[待验证]** |
| PvP 饰品冷却 | ⚠️ 仅旗手 | **[待验证]** |
| 任意技能冷却 | ❌ 不可行 | CLEU 被禁；敌方施法 spellID 是秘密值 |
| 点击选中 / 焦点 | ✅ 可行 | `/targetexact 名 姓`，名字带空格时的行为 **[待验证]** |

## 6. 设计原则补充

在 [Retail Midnight](retail-midnight.md) §5 的 6 条之外，再加两条：

1. **名字身份走统一函数**：所有"单位 → 名单主键"的转换都走抽象层的 `ns.Platform.UnitKey(unit)`，由 API 层分别实现 Forever（"名 姓"）和 Retail（`Name-Realm`）。不要在别处拼接名字。
2. **按能力检测，不按版本号**：API 层先检查 API 是否存在（`C_PvP.GetArenaCrowdControlDuration` 等），再通过 `ns.Platform.Supports.*` 告诉业务层。版本判断只用于名字格式这类真正的平台差异，且只出现在抽象层。

## 7. 风险

- Forever 的 PvP 限制没有公开文档，探针数据大多来自非 PvP 场景。进战场后哪些值变成秘密值，必须实测。
- 客户端补丁可能改变 `WOW_PROJECT_ID`、TOC 后缀或秘密值规则；每个补丁后重测。
- Beta 报告过 SavedVariables 不加载（70009 已修），live 上留意。
