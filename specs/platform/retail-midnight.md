# Retail Midnight (12.x) PvP 插件 API 限制与可行性

- 状态：Draft
- 日期：2026-12-15
- 适用版本：Retail 12.1.x（Midnight）。TOC `## Interface: 120107`（与现役插件 BattleGroundEnemiesFixed 12.1.7.2 一致）。

本文汇总 Midnight 对 PvP 插件的硬限制，也是其他客户端平台文档的基准（例如 [Forever](forever.md) 只写与本文的差异）。所有 NukeBox PvP 功能 spec 都必须先对照本文。

## 1. 核心变化

| 变化 | 影响 | 来源 |
| ---- | ---- | ---- |
| 战斗日志事件（`COMBAT_LOG_EVENT_UNFILTERED`）对插件**不可用**，战斗日志聊天文本改为 KString，无法解析 | 不能再通过 CLEU 追踪敌方施法、冷却、DR、死亡 | [Patch 12.0.0 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes) |
| **Secret Values**：受限场景下，API 返回"秘密值" | 插件代码可以保存、传递、拼接、`string.format` 秘密值，也可以把它交给 UI 控件。**不能**对它做算术、比较、布尔判断、`#`，也不能当表键 | [Secret Values](https://warcraft.wiki.gg/wiki/Secret_Values) |
| 受限类型 `Enum.AddOnRestrictionType`：Combat / Encounter / ChallengeMode / **PvPMatch** / Map | 进入战场（PvP 对局激活）后，大量单位数据默认变成秘密值 | 同上 |
| 冷却框只能用 `Cooldown:SetCooldownFromDurationObject` 接收秘密时长；`SetCooldown` 等传秘密值会报错 | 所有冷却显示必须走 DurationObject | [Patch 12.0.1 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.1/API_changes)（2026-03-21） |
| `GetBattlefieldScore` 移除 → `C_PvP.GetScoreInfo(i)` | 战场名单只能从新 API 读 | 12.0.1 API 列表 |
| 新增 `C_PvP.GetArenaCrowdControlDuration(unit)`（返回 DurationObject）、`UNIT_ARENA_COOLDOWNS_UPDATE` | 饰品冷却可以显示，但只对 arenaN 等合法 token 有效 | 12.0.1 API 列表 |
| `UnitTokenFromGUID` 在身份为秘密时不再返回 arena / nameplate / party / raid token | 不能靠 GUID 反查敌方单位 | [Patch 12.0.5 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.5/API_changes) |
| 光环 instance ID 进入 PvP 对局时重新随机，且不同单位之间不唯一 | 不能跨单位、跨对局用 auraInstanceID 识别光环 | 12.0.0 / 12.0.5 notes |
| 光环和姓名板 API 不接受复合 token（`boss1target`）或玩家名（`targettarget` 例外） | 只能用 target / focus / nameplateN / arenaN 这些直接 token | 12.0.0 notes |
| 插件通信在对局中受限（`SecretInChatMessagingLockdown`） | 队友之间不能在比赛中用 `SendAddonMessage` 共享敌方情报 | [Secret Values](https://warcraft.wiki.gg/wiki/Secret_Values) |
| 12.0.1 解密了部分法术（治疗 HoT、团队 buff、炉石、萨满复生等） | 列表里**没有**任何 PvP 关键进攻 / 防御技能 | 12.0.1 notes（2026-02-24） |

## 2. 现役插件的实测证据

[BattleGroundEnemiesFixed](https://www.wowinterface.com/downloads/info27022-BattleGroundEnemiesFixed) 12.1.7.2 是 Midnight 下仍在维护的战场敌方框体插件。下面的结论来自它的源码和作者说明：

- **名单**：`for i = 1, GetNumBattlefieldScores() do local s = C_PvP.GetScoreInfo(i) ... end`。返回的表在受污染执行中**不能用 `pairs` 遍历**，只能按字段名逐个读（`Main.lua` 3367–3411）。`name` 可用作 key。`talentSpec`、`roleAssigned`、`damageDone` 等字段可能是秘密值，只能原样传递。
- **看到双方**：要先调用 `SetBattlefieldScoreFaction(-1)`，否则用户切到单阵营页签时会漏掉一半人（`Main.lua` 3698–3707）。
- **己方阵营判定**：`C_PvP.GetScoreInfoByPlayerGuid(UnitGUID("player"))`，用 pcall 包住，并检查 `name` 是否为秘密值。GUID 在 PvP 中基本都是秘密值，靠 GUID 识别退出者的做法已失效（`Main.lua` 4045–4083）。
- **血量**：只有当敌人绑定到 arenaN（旗手 / 球手）、nameplateN、target、focus 中的某个时才能读到。代码把 `UnitHealth` / `UnitHealthMax` / `UnitHealthPercent(unit, true, CurveConstants.ScaleTo100)` 原样喂给 StatusBar（`PlayerButton.lua` 1558–1561）。
- **施法条**：`UnitCastingDuration(unit)` / `UnitChannelDuration(unit)` → `StatusBar:SetTimerDuration(...)`（`Modules/CastBar.lua` 209–233、410）。
- **饰品**：`C_PvP.GetArenaCrowdControlInfo` + `GetArenaCrowdControlDuration` → `SetCooldownFromDurationObject`。拿不到数据时退回到"估算冷却"（`PlayerButton.lua` 729–790）。
- **DR**：CLEU 这条路径还留在代码里，但已被门控。新路径改用 `UNIT_SPELL_DIMINISH_CATEGORY_STATE_UPDATED`，并用 `issecretvalue` 保护（`Modules/DR.lua`）。
- **点击选中**：敌方按钮用 `SecureActionButtonTemplate`，`macrotext = "/cleartarget\n/targetexact <名字>"`，只能在脱战时设置（`PlayerButton.lua` 1336–1364）。
- **旗手 / 球手**：解析 `CHAT_MSG_BG_SYSTEM_*`，再配合 `ARENA_OPPONENT_UPDATE` 绑定 arenaN（`Modules/ObjectiveAndRespawn.lua`）。
- **作者说明（12.1.7.x）**：专精图标没了，只剩专精名。角色是秘密值，不能按角色排序，只能按职业和名字排。

## 3. 功能可行性矩阵（战场敌方面板）

| 功能 | 结论 | 说明 |
| ---- | ---- | ---- |
| 敌方名单：名字、服务器、职业、职业色、阵营 | ✅ 可行 | `C_PvP.GetScoreInfo`，`name` / `classToken` 可读 |
| 专精名 | ⚠️ 可显示 | `talentSpec` 可能是秘密值：能显示，但不能用来分支逻辑 |
| 角色（治疗 / 坦克）标记、按角色排序 | ❌ 不可行 | `roleAssigned` 是秘密值。用专精名推断角色，也同样受秘密值阻断 |
| 计分板数据（击杀、死亡、伤害、治疗） | ⚠️ 可显示 | 只能原样显示，不能排序或比较 **[待验证]** |
| 血量条 | ⚠️ 部分可行 | 仅在敌人绑定到 arenaN / nameplate / target / focus 时更新。其他时间显示"未知 / 上次值" |
| 施法条 | ⚠️ 部分可行 | 仅限已绑定单位，只能显示 |
| PvP 饰品冷却 | ⚠️ 部分可行 | arenaN（BG 中只有旗手）可拿到真实值。其他敌人只能估算或不显示 |
| 种族技能冷却 | ⚠️ 估算 | 同饰品 |
| **任意关键技能冷却**（如保护祝福、寒冰屏障、开大） | ❌ **不可行** | 没有 CLEU。敌方施法和光环的 spellID 是秘密值，冷却 API 只对玩家自己有效。12.0.1 解密列表也不含这些技能 |
| DR（递减） | ⚠️ 部分可行 | 依赖新 DR 状态事件，只覆盖已绑定单位 |
| 旗手 / 球手标记 | ✅ 可行 | BG 系统消息 + arenaN |
| 团队标记图标 | ✅ 可行 | `GetRaidTargetIndex` 加秘密值保护 |
| 死亡 / 复活倒计时 | ⚠️ 估算 | 计分板死亡数变化需要比较，可能受秘密值限制 **[待验证]** |
| 点击选中 / 设焦点 | ✅ 可行 | 安全按钮 + `/targetexact`，只能脱战配置 |
| 距离淡出 | ⚠️ 部分可行 | `C_Spell.IsSpellInRange` 的结果可能是秘密值，此时不淡出 |
| "我当前目标"高亮 | ✅ 可行 | `target` 与行名字匹配 |
| 队友共享敌方情报 | ❌ 不可行 | 对局中插件通信被锁 |

## 4. 设计原则（所有 PvP 功能通用）

1. **只显示，不判断**：秘密值直接交给控件（`StatusBar:SetValue`、`SetTimerDuration`、`SetCooldownFromDurationObject`、`FontString:SetText`），永不比较、运算或分支。
2. **先检查再用**：凡是要参与逻辑的值，先 `issecretvalue(v)`。是秘密值就走降级路径，不要报错。
3. **API 按字段读**：`C_PvP.GetScoreInfo` 返回值不能 `pairs`，只按文档字段名读取。
4. **只用直接 unit token**：arenaN、nameplateN、target、focus。不用复合 token、玩家名或 GUID 反查。
5. **安全框体只在脱战时改**：属性变更在 `InCombatLockdown()` 时入队，`PLAYER_REGEN_ENABLED` 时执行。
6. **诚实降级**：拿不到的数据显示为"未知"，不伪造。估算值必须有明显的视觉区分（例如灰色或虚线边框）。

## 5. 测试开关

以下 CVar 不跨重启保存，用于在野外 / 训练场模拟 PvP 限制：

- `/console secretPvPMatchRestrictionsForced 1`：受 PvP 对局保护的 API 返回秘密值。
- `/console addonPvPMatchRestrictionsForced 1`：受 PvP 对局保护的 API 被限制。
- `/console secretCombatRestrictionsForced 1`：战斗限制。

来源：[Patch 12.0.5 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.5/API_changes) CVar 列表。

## 6. 风险

- Blizzard 在 12.0.1 和 12.0.5 都临时热修过 PvP 漏洞，规则可能再次收紧。每个大补丁都要重新核对本文。
- 本文第 2 节部分结论来自第三方插件源码，而不是官方文档。实现前要逐条进游戏确认。
