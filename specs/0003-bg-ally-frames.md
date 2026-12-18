# 0003 — 战场队友面板

- 状态：Draft
- 日期：2026-12-15
- 插件目录：`NukeBox/`（与 [0001](0001-bg-enemy-frames.md) 共用行池、样式、激活逻辑和 `Platform/` 抽象层）
- 目标客户端：v1 只做 WoW Forever（`## Interface: 16001`）
- 平台限制：[Forever](platform/forever.md)、[Retail Midnight](platform/retail-midnight.md)

## 1. 背景与目标

和敌方面板并排显示己方全体队员，样式一致（风格 B），方便对照双方职业构成、看队友血量、一键选中队友。

**可行性结论（摘要）**

- 战场里自己和队友在同一个团队，`raid1..40` token 一直有效，不需要像敌方那样找 token。
- 血量：`UnitHealth` / `UnitHealthMax` 原样传给 `StatusBar`（ForeverAPI `Unit.md`：`UnitHealth` 总是秘密值，`SetValue` / `SetMinMaxValues` 允许被污染代码传入秘密值）。
- 职业：`UnitClassBase("raidN")` 在 raid token 上非秘密（BGEFixed `Main.lua` 3833 注释）；是秘密值时退回计分板名单。
- 点击：`SecureActionButtonTemplate`，`type1 = "target"`、`unit = "raidN"`，只在脱战时设置。

## 2. 范围

### v1 做

1. 己方队员列表，按职业、名字排序，样式与敌方面板相同（职业色血量条 + 名字 + 职业图标 + 团队标记）。
2. 血量实时更新（`UNIT_HEALTH` / `UNIT_MAXHEALTH`，只处理 `raidN`）。
3. 死亡 / 离线：血量条变灰，名字后缀"死亡" / "离线"。
4. 左键选中队友。
5. 高亮当前目标。
6. 标题栏显示己方人数和职业统计，自动换行与战斗限制沿用 [0001 的表头布局](0001-bg-enemy-frames.md#9-ui-布局)。
7. 人数 >= `compactAt` 时压缩模式。
8. 可通过 `/nb allies on|off` 或 [配置页和控制条](0005-options-and-controls.md)单独开关，位置单独保存。
9. 与敌方共用各战场的列数设置。奥山默认单列，可切换为双列。队友面板不透明度默认 80%，可独立调整。每个玩家格右侧显示简写的本场累计伤害和治疗。
10. 己方与敌方共用[四列表头排序](0001-bg-enemy-frames.md)，独立保存选择；所有表头常显排序图标，未选中显示菱形 ◆，首列按职业分组，计分板数值更新触发重新排序，暂时不可读时复用本场最近可读排序数值并标记受限，战斗期间延后到脱战应用。通过 /nb test 和战场计分板验证四列升降序及点击目标一致。

### v1 不做

| 功能 | 原因 |
| ---- | ---- |
| 施法条 | 暴雪团队框架已有；减少开销 |
| 增益 / 减益图标 | 光环在限制下大量不可读（ForeverAPI `restrictions.md`） |
| 治疗 / 坦克标记 | `roleAssigned` 是秘密值，且属于禁止方向 |
| 右键菜单 | 需要 SecureHandler 或改暴雪框体 |

## 3. 激活条件

与 0001 相同：`ns.Platform.IsInBattleground()` 为真时启用。另外注册 `GROUP_ROSTER_UPDATE`。

## 4. 名单

```text
on GROUP_ROSTER_UPDATE / 激活时：
  for i = 1, ns.Platform.GroupSize():
    unit = "raid" .. i
    key  = ns.Platform.UnitKey(unit)              -- 拿不到时跳过
    class = ns.Platform.UnitClassToken(unit) or (ns.players[key] and ns.players[key].classToken)
    allies[#allies+1] = { key, displayName, class, unit }
  按 class、name 排序
```

- 排序只用非秘密字段。
- 同一个 key 的 unit 在重组队时会变，所以每次 `GROUP_ROSTER_UPDATE` 都完整重建映射。
- 行的 `unit` 属性只能在脱战时改。战斗中名单变化：只更新文字 / 颜色，`pendingLayout = true`，在 `PLAYER_REGEN_ENABLED` 重建。已知限制：战斗中重组队会导致行点击的目标与显示不一致，脱战修复。

## 5. 每行数据

| 元素 | 来源 | 事件 |
| ---- | ---- | ---- |
| 血量条 | `UnitHealthMax(raidN)` → `SetMinMaxValues`；`UnitHealth(raidN)` → `SetValue` | `UNIT_HEALTH`、`UNIT_MAXHEALTH` |
| 死亡 / 离线 | `UnitIsDeadOrGhost`、`UnitIsConnected`（plain bool） | `UNIT_HEALTH`、`UNIT_CONNECTION` |
| 团队标记 | `GetRaidTargetIndex` → `SetRaidTargetIconTexture`（只判 nil） | `RAID_TARGET_UPDATE` |
| 目标高亮 | `UnitKey("target") == key` | `PLAYER_TARGET_CHANGED` |
| 累计伤害、治疗 | 用完整名字关联 `ns.players[key]` 中的计分板文本，读取不等待敌我阵营确认；尚未匹配时显示 `—` | `UPDATE_BATTLEFIELD_SCORE`，不需要等待团队名单变化 |
| PvP 军阶 | 复用[敌方名单的军阶列](0001-bg-enemy-frames.md#7-每行数据更新)，按完整名字匹配计分板。没有匹配或没有军阶时留空 | `UPDATE_BATTLEFIELD_SCORE` |

## 6. 设置

`NukeBoxDB.allies = { enabled = true, point = {...}, scale = 1.0, opacity = 80 }`。

## 7. 抽象层接口（新增）

| 接口 | 说明 |
| ---- | ---- |
| `ns.Platform.GroupSize()` | 团队人数（`IsInRaid()` 时为 `GetNumGroupMembers()`，否则 0） |

## 8. 验收标准

- 对照原生计分板核对队友军阶，并检查队友名单先于计分板到达时军阶能随后补齐 **[待实战验证]**。

1. 进入战场后 5 秒内队友面板完整，人数等于团队人数，职业正确。
2. 队友掉血时该行实时变化，无 "secret value" 报错。
3. 左键点击行选中对应队友。
4. 战斗中有人进出团队不报错，脱战后布局修正。
5. 测试模式下与敌方面板同时显示。
6. 战场内对照原生计分板，核对队友身份及两列累计值。用 `/nb test 40` 检查表头换行和紧凑模式的列对齐。实战秘密值的显示 **[待验证]**。

## 参考

- ForeverAPI `docs/systems/Unit.md`、`docs/widgets/StatusBar.md`
- BGEFixed `Main.lua` 3826–3840（raid token 上的身份读取非秘密）
