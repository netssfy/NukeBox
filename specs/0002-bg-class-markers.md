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

「职业标记」设置页提供默认关闭的「友方治疗视图」。开启后，可挂载的友方职业图标沿用配置大小和当前目标缩放，右侧显示 84 × 10 的实时血条。治疗标记仍可独立使用，治疗视图覆盖所有显示职业图标的友方玩家。

「治疗法术 ID」以玩家已学会的单体友方治疗法术为准，输入后按「确定」或 Enter 保存。填 0 时仅显示血条。平台支持射程查询且配置了法术时，显示「射程内」「超出射程」或「射程未知」。仅明确超出射程时将职业图案和血条显示为灰色。射程表示所选法术的范围，不包含视线等施法条件。

平台层以 `C_Spell.IsSpellInRange` 查询友方姓名板单位，只返回普通布尔值或 nil。错误、无效查询和秘密值均返回 nil。血量原样传入血条控件。战场中不显示精确码数。标记挂载时立即更新，在存在治疗视图时由共用计时器每 0.2 秒刷新。友方姓名板不可挂载时沿用现有处理，不创建治疗视图。

选中有治疗视图的队友时，在血条上方分两行显示当前目标的光环图标。上排红框显示最多 4 个减益，下排绿框显示最多 4 个增益，使用客户端顺序。平台以 `C_UnitAuras.GetAuraDataByIndex` 读取前 4 个对应光环位置，只返回可读图标；秘密值、拒绝访问和空位留空。切换目标或收到目标的 `UNIT_AURA` 时更新。

动态姓名板标记使用普通展示框体。战斗中通过友方列表的安全按钮选中队友。安全按钮挂到姓名板会将战斗锁定传播到动态标记的父框体，影响标记的挂载、回收和缩放。

**待实机验证（WoW Forever）**：开启设置并填写已学治疗法术 ID，在战场中让队友受伤并进出射程，确认血条变化、超距变灰以及走回射程后恢复。确认未知射程保留原色。检查姓名板回收、填写 0、关闭设置和离开战场时没有残留显示。战场外可用 `/nb markers test` 检查布局。

在战场内外切换友方和敌方目标，对友方施加、移除增益和减益，确认光环更新、旧目标图标清空、受限光环留空。切换治疗视图，确认图标尺寸和目标缩放一致，开启时血条尺寸仍为 84 × 10。

## 参考

- ForeverAPI `docs/systems/NamePlate.md`（`C_NamePlate.GetNamePlateForUnit` / `GetNamePlates` 存在）、`docs/systems/NamePlateManager.md`（`NAME_PLATE_UNIT_ADDED` 与 `FORBIDDEN_NAME_PLATE_UNIT_ADDED` 都会触发）、`docs/systems/Unit.md`（`UnitClassBase` 身份受限时为秘密值）、`docs/cvars.md`
- [Patch 12.0.0 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes)：暴雪对姓名板相关插件行为的限制方向
- [Patch 12.0.5 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.5/API_changes)：`UnitTokenNamePlate` 只接受 nameplateN 等直接 token
