# 0002 — 战场头顶职业标记

- 状态：Draft
- 日期：2026-12-15
- 插件目录：`NukeBox/`（作为一个模块，和 [0001](0001-bg-enemy-frames.md)、[0003](0003-bg-ally-frames.md) 共用激活逻辑、名单和 `Platform/` 抽象层）
- 目标客户端：v1 只做 WoW Forever（`## Interface: 16001`），按 AGENTS.md「Multi-client layering」分层，Retail 后续接入
- 平台限制：[Forever](platform/forever.md)、[Retail Midnight](platform/retail-midnight.md)

## 1. 背景与目标

战场里人多，看名字分不清职业。目标是在敌我双方玩家的头顶显示一个**醒目的职业标记**，一眼认出职业和阵营。

**可行性结论（摘要）**

- 插件没有"在 3D 世界坐标上画图"的 API。头顶标记只能**挂在姓名板上**，所以只有姓名板显示出来的玩家才有标记（默认可视距离 `nameplateMaxDistance` = 45 码）。
- 敌方：姓名板是普通框体，可以挂标记。
- 友方：在副本类场景里，友方姓名板可能是 forbidden（插件拿不到框体）。战场里是否也这样 **[待验证]**。拿不到时友方标记自动关闭，不做替代方案。
- 职业：优先用 `UnitClassBase(unit)`；它是秘密值时，用 `ns.Platform.UnitKey(unit)` 到计分板名单里查 `classToken`（计分板包含双方，且 `classToken` 非秘密）。
- 不违反暴雪的限制方向：12.0 公告禁止的是"按优先级给姓名板上色、把敌人简化成'治疗'"，按职业显示图标不在其中（[Patch 12.0.0 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes) 第 3 条）。但如果将来职业身份也变成秘密值，本功能会退化，见 §9。

## 2. 范围

### v1 做

1. 在战场中，给敌方和友方玩家的姓名板上方各加一个职业图标。
2. 阵营区分：敌方图标带红色边框，友方带绿色边框；颜色可配置（SavedVariables）。
3. 图标大小、垂直偏移、透明度可配置；敌方 / 友方可分别开关。
4. 当前目标的标记放大 1.2 倍（只用于更醒目，不改变其他人的显示）。
5. 进战场时可选择自动打开敌方 / 友方玩家姓名板（改 CVar），离开战场时恢复原值。
6. 测试模式：在主城对附近玩家的姓名板显示标记，用来调整大小和位置。

### v1 不做（含原因）

| 功能 | 原因 |
| ---- | ---- |
| 没有姓名板的玩家也显示标记 | 没有世界坐标绘制 API |
| 按角色（治疗 / 坦克）显示标记 | `roleAssigned` 是秘密值；而且属于暴雪明确禁止的"简化敌人"方向 |
| 按专精显示不同图标 | Forever 上敌方专精拿不到（见 [Forever](platform/forever.md) §3） |
| 改写暴雪姓名板本身（血条颜色、隐藏元素） | 只叠加自己的框体，不碰暴雪框体，避免污染（taint） |
| 宠物 / 图腾 / NPC 标记 | 只做玩家 |
| 竞技场 | Forever 没有竞技场 |

## 3. 激活条件

- 和 0001 共用：`ns.Platform.IsInBattleground()` 为真时启用，离开战场时禁用。
- 启用时注册 `NAME_PLATE_UNIT_ADDED` / `NAME_PLATE_UNIT_REMOVED` / `PLAYER_TARGET_CHANGED`，并对 `C_NamePlate.GetNamePlates()` 已有的姓名板补挂一遍。
- 禁用时注销事件，隐藏并回收所有标记。

## 4. 姓名板可见性（CVar 管理）

Forever 默认 `nameplateShowEnemies = 0`、`nameplateShowFriendlyPlayers = 0`（ForeverAPI `cvars.md` 1159、1170）。不开姓名板就没有地方挂标记。

- 设置项 `manageCVars`（默认开）：
  - 进入战场且**不在战斗中**时：保存 `nameplateShowEnemies`、`nameplateShowFriendlyPlayers` 的原值到 SavedVariables，然后按开关设为 `1`。
  - 离开战场时：恢复原值。
  - 战场内改动阵营开关时，开启的阵营设为 `1`，关闭的阵营恢复已保存的原值；关闭职业标记或 CVar 自动管理时恢复双方原值。
  - 战斗中 `SetCVar` 可能被拒绝：改动排队，在 `PLAYER_REGEN_ENABLED` 时执行。
  - `/reload` 或掉线后：如果 SavedVariables 里还有未恢复的原值，且已不在战场，下次登录时恢复。
- `manageCVars` 关闭时，只在进入战场时提示一次"姓名板未开启，职业标记不可见"。

## 5. 单位 → 职业与阵营

全部通过抽象层，业务层不直接调 API：

```text
on NAME_PLATE_UNIT_ADDED(unit):
  plate = ns.Platform.GetNamePlateFrame(unit)       -- forbidden 或拿不到时返回 nil
  if not plate then return end
  if not ns.Platform.IsPlayerUnit(unit) then return end
  class = ns.Platform.UnitClassToken(unit)          -- 非秘密的 classToken 或 nil
  side  = ns.Platform.UnitSide(unit)                -- "enemy" / "ally" / nil
  if not class or not side:
    key = ns.Platform.UnitKey(unit)
    rec = key and ns.players[key]                   -- 计分板名单，含双方
    class = class or (rec and rec.classToken)
    side  = side  or (rec and (rec.isEnemy and "enemy" or "ally"))
  if not class or not side then
    C_Timer.After(0.1, 重试一次)                    -- Forever 上 ADDED 可能早于单位数据就绪
    return
  显示标记(plate, class, side)
```

- `UnitSide` 的实现：API 层用 `UnitCanAttack("player", unit)`，返回值非秘密时才采用。
- 所有返回值都先用 `issecretvalue` 检查，秘密值一律当作 nil，不比较、不当表键。
- 自己没有姓名板，不需要处理。

**对 0001 的影响**：名单模块要保留双方玩家（`ns.players`，带 `isEnemy`），面板只显示其中的敌人。`ns.Platform.ReadScoreboard()` 本来就返回双方和 `isEnemy`，只是 Roster 不能再丢掉友方。

## 6. 标记的显示

| 元素 | 实现 |
| ---- | ---- |
| 框体 | 插件自己的普通 `Frame`（非安全模板），`SetParent(plate)`，锚在 plate 顶部中央，`SetIgnoreParentScale(false)` 跟随姓名板缩放 |
| 职业图标 | `ns.Platform.ClassIcon(classToken)` 返回图集名或贴图 + 纹理坐标。首选 `GetClassAtlas(classToken)`（SharedConstants.lua 中存在），拿不到时退回 `Interface\TargetingFrame\UI-Classes-Circles` + `CLASS_ICON_TCOORDS`（存在时）**[待验证]** |
| 阵营边框 | 圆形图标外缘的 2px 色环，敌方默认红色 `(1, 0.2, 0.2)`，友方默认绿色 `(0.2, 1, 0.2)` |
| 职业色 | 图标下方的圆点，颜色来自 `C_ClassColor.GetClassColor(classToken)` |
| 目标放大 | `PLAYER_TARGET_CHANGED` 时，比较 `UnitKey("target")` 与各标记的 key，对应的标记 `SetScale(1.2)` |

- 标记池：按姓名板框体复用（`markers[plate]`），`NAME_PLATE_UNIT_REMOVED` 时隐藏并清掉 key，不销毁。
- 图标、阵营色环和职业色圆点使用 [原生圆形遮罩](https://warcraft.wiki.gg/wiki/UIOBJECT_MaskTexture)裁切。用 `/nb markers test` 验证轮廓、缩放和透明度，客户端实测 **[待验证]**。
- 不注册 `OnUpdate`。所有刷新都由事件驱动，奥特兰克 80 人同屏时也只在姓名板增减时有开销。
- 框体非安全，不受战斗锁限制；但父框体是暴雪姓名板，战斗中 `SetParent` / `SetPoint` 到姓名板是否允许 **[待验证]**。如果不允许，改为挂到 UIParent，并在 `OnUpdate` 中跟随姓名板位置（仅作为退路，默认不用）。

## 7. 抽象层接口（新增）

在 [0001](0001-bg-enemy-frames.md) §12 的接口之外增加：

| 接口 | 说明 |
| ---- | ---- |
| `ns.Platform.GetNamePlateFrame(unit)` | 返回可挂载的姓名板框体；forbidden 或拿不到时返回 nil |
| `ns.Platform.IsPlayerUnit(unit)` | `UnitIsPlayer` 的非秘密结果；秘密时返回 nil |
| `ns.Platform.UnitClassToken(unit)` | 非秘密的 classToken 或 nil |
| `ns.Platform.UnitSide(unit)` | `"enemy"` / `"ally"` / nil |
| `ns.Platform.ClassIcon(classToken)` | `{ atlas = ... }` 或 `{ texture = ..., coords = {l, r, t, b} }` |
| `ns.Platform.NameplateCVars` | 本客户端控制敌方 / 友方玩家姓名板的 CVar 名 |
| `ns.Platform.Supports.FriendlyNameplates` | 战场中友方姓名板是否可挂载（运行时检测：收到 `FORBIDDEN_NAME_PLATE_UNIT_ADDED` 的友方单位就置为 false） |

## 8. 设置与命令

可在「NukeBox → 职业标记」配置所有显示选项；快捷控制条提供总开关，见 [0005](0005-options-and-controls.md)。

SavedVariables 沿用 `NukeBoxDB`，新增子表：

```lua
markers = {
  enabled      = true,
  showEnemies  = true,
  showAllies   = true,
  size         = 32,           -- 像素
  offsetY      = 8,
  alpha        = 1.0,
  enemyColor   = { 1, 0.2, 0.2 },
  allyColor    = { 0.2, 1, 0.2 },
  targetScale  = 1.2,
  manageCVars  = true,
  savedCVars   = nil,          -- 进入战场时保存的原值；恢复后清空
}
```

| 命令 | 作用 |
| ---- | ---- |
| `/nb markers` | 开 / 关职业标记 |
| `/nb markers enemy` / `ally` | 分别开关敌方 / 友方 |
| `/nb markers size <16-64>` | 图标大小 |
| `/nb markers test` | 在战场外对附近玩家姓名板显示标记 |

## 9. 风险

- **友方姓名板 forbidden**：如果战场里友方姓名板拿不到，v1 只剩敌方标记。实现前第一件事就是进战场验证。
- **职业身份变成秘密值**：`UnitClassBase` 在身份受限时是秘密值。目前靠名字回查计分板兜底；如果名字也变成秘密值，标记只能对旗手（arenaN）等少数单位生效。
- **用户已装姓名板插件**（Plater 等）：它们可能替换或隐藏暴雪姓名板。v1 只挂暴雪默认姓名板框体，和其他姓名板插件的兼容不保证。
- **修改用户 CVar**：必须保证离开战场能恢复，包括 `/reload`、掉线的情况。

## 10. 文件

```text
NukeBox/
  Platform/Forever.lua   -- 实现 §7 的新接口
  Logic/Roster.lua       -- 改为保留双方：ns.players
  UI/Markers.lua         -- 标记池、挂载 / 回收、目标放大
  Logic/NameplateCVars.lua -- §4 的 CVar 保存 / 设置 / 恢复
```

## 11. 未决问题（已全部定案）

1. 友方姓名板在战场里 forbidden 时 → 接受只有敌方标记。
2. 友方边框 → 绿色 `(0.2, 1, 0.2)`。
3. `manageCVars` → 默认开。
4. 插件名 → `NukeBox`（单插件，含 0001 / 0002 / 0003）。

## 12. 验收标准

1. 在战歌峡谷，敌方玩家姓名板出现时，头顶 0.2 秒内显示正确职业图标和红色边框。
2. 友方姓名板可挂载时，友方显示正确职业图标和绿色边框；不可挂载时不报错，`/nb markers` 提示"友方姓名板不可用"。
3. 选中某个玩家后，其标记放大；切换目标后恢复。
4. 离开战场后 `nameplateShowEnemies` / `nameplateShowFriendlyPlayers` 恢复为进入前的值，包括中途 `/reload` 的情况。
5. 奥特兰克山谷整场没有本插件的 Lua 错误，帧率没有明显下降。
6. `/console addonPvPMatchRestrictionsForced 1` 下测试模式不报 "secret value" 错误。

## 13. 测试计划

| 场景 | 方法 |
| ---- | ---- |
| 布局 | 主城 `/nb markers test` |
| 秘密值 | 野外 `/console addonPvPMatchRestrictionsForced 1`，测试模式下看附近玩家 |
| 友方姓名板是否 forbidden | 进任意战场，打印 `FORBIDDEN_NAME_PLATE_UNIT_ADDED` 与 `NAME_PLATE_UNIT_ADDED` 各收到多少次友方单位 |
| 职业回查 | 战场中打印 `UnitClassBase(nameplateN)` 是否为秘密值，以及回查计分板的命中率 |
| CVar 恢复 | 进战场 → `/reload` → 离开战场，检查 CVar |
| 性能 | 奥特兰克山谷团战 |

## 14. 友方治疗视图

「治疗」设置页集中提供默认关闭的「友方治疗视图」和治疗列表位置锁定，保留已有开关与位置。开启后，可挂载的友方职业图标沿用配置大小和当前目标缩放，右侧显示 84 × 10 的实时血条。治疗标记仍可独立使用，治疗视图覆盖所有显示职业图标的友方玩家。

平台从当前职业已学会且符合单体友方治疗候选的法术中，按客户端提供的最大射程选择最远技能。进入世界或法术书变更后重新选择，不读取旧的手选法术。姓名板和治疗列表均用此技能检查射程。仅明确超出射程时变灰，读取受限或没有候选时显示「射程未知」。射程不包含视线等施法条件。

平台层以 `C_Spell.IsSpellInRange` 查询友方姓名板单位，只返回普通布尔值或 nil。错误、无效查询和秘密值均返回 nil。血量原样传入血条控件。战场中不显示精确码数。标记挂载时立即更新，在存在治疗视图时由共用计时器每 0.2 秒刷新。友方姓名板不可挂载时沿用现有处理，不创建治疗视图。

当前目标的姓名板按阵营显示一排光环，最多 4 个。友方治疗血条上方只显示已收录的持续治疗效果（HoT，绿框），包括其他治疗者施加的效果。敌方职业标记旁、原生姓名板上方只显示玩家当前已学会、已收录的技能能施加的减益（红框）。同一效果的不同等级及不同施法者合并为一个图标，例如已学断筋的战士可以看到队友施加的断筋。

Forever 平台维护光环等级和技能关系，按当前目标阵营读取增益或减益，先筛选和去重，再填充图标。匹配使用可读的法术 ID；秘密光环、不可读字段以及 API 拒绝访问时留空。切换目标、目标光环变化、学习技能或重新挂载姓名板时刷新。

动态姓名板标记使用普通展示框体。战斗中通过友方列表的安全按钮选中队友。安全按钮挂到姓名板会将战斗锁定传播到动态标记的父框体，影响标记的挂载、回收和缩放。

**待实机验证（WoW Forever）**：开启设置，在战场中让队友受伤并进出射程，确认血条变化、超距变灰以及走回射程后恢复。确认未知射程保留原色。检查姓名板回收、关闭设置和离开战场时没有残留显示。战场外可用 `/nb markers test` 检查布局。分别以牧师、圣骑士、萨满和德鲁伊核对自动选用的技能及学习技能或天赋变化后的射程。

**待实机验证（WoW Forever）**：用已学断筋的战士选中敌人，请队友施加不同等级的断筋，再自行施加。确认只显示一个断筋，其他职业的无关减益不出现。切换到友方，确认恢复或回春等 HoT 显示，常驻增益和减益隐藏。检查前四个光环均不匹配时，后续匹配项仍能显示。切换目标、移除光环和强制 PvP 限制时检查图标清理及秘密值保护。切换治疗视图，确认图标随目标缩放，且血条仍为 84 × 10。

### 40 码治疗列表

脱战时按职业稳定排列，同职业相邻且按团队槽位排序。固定职业顺序为战士、盗贼、圣骑士、萨满、德鲁伊、猎人、法师、术士、牧师，未知职业排在末尾。两列时先排满左列。这里按职业常见站位分组，射程检查只控制显隐。战斗中的团队变化在脱战后重新排列。待实机验证：混合职业队伍进场、队友进出射程及战斗中换人时，核对分组和行位。

背景仅绘制在标题和可见行上，预留行位之间透明。待实机验证：进入大型战场且只有少数队友在射程内时，确认没有覆盖整个预留区域的黑底，拖动标题后各行仍保持相对位置。

战场内开启友方治疗视图后，显示独立治疗列表。每行使用安全单位按钮绑定固定的团队单位，左键选中，支持鼠标指向宏和客户端原生点击施法绑定。安全单位监视负责不存在单位的行显隐。只显示确认在射程内且未被判定死亡或离线的队友。其余行完全隐藏，并用普通鼠标遮挡层阻止空位点击落到隐藏目标；重新满足条件时原位恢复。其他行不补位，安全行绑定与位置不变。待实机验证：射程未知、超距和恢复射程时，核对行显隐、空位输入及相邻行的指向施法。

每 0.25 秒刷新姓名、职业、血量和射程。每行血条宽 176、高 20 个界面单位，行间距为 2。列表标题固定为「可治疗队友 · 40 码距离」，实际状态使用自动选中的治疗法术射程。本人始终视为在射程内，仍受死亡状态过滤。秘密值视为未知。安全行的创建、面板显隐、拖动和布局变更在脱战处理。列表默认锁定，解锁后从标题拖动并保存位置。待实机验证本人行正常显示、行高及双列对齐。

**待实机验证（WoW Forever）**：进战场并进入战斗，确认左键选中、鼠标指向宏和原生绑定作用于显示队友。让队友进出范围，验证行保持原位且状态更新。测试团队变更、战斗中切换功能、离场、拖动锁定及重载后的位置恢复。

## 参考

- ForeverAPI `docs/systems/NamePlate.md`（`C_NamePlate.GetNamePlateForUnit` / `GetNamePlates` 存在）、`docs/systems/NamePlateManager.md`（`NAME_PLATE_UNIT_ADDED` 与 `FORBIDDEN_NAME_PLATE_UNIT_ADDED` 都会触发）、`docs/systems/Unit.md`（`UnitClassBase` 身份受限时为秘密值）、`docs/cvars.md`
- [Patch 12.0.0 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes)：暴雪对姓名板相关插件行为的限制方向
- [Patch 12.0.5 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.5/API_changes)：`UnitTokenNamePlate` 只接受 nameplateN 等直接 token
