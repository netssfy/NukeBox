# 0004 关键技能冷却提示

- 状态：Implemented
- 目标客户端：WoW Forever 1.60.x

## 背景与范围

玩家可以从自己掌握的技能里挑选关键技能，在独立图标栏里查看冷却。图标在战场内外都可用。首版提供屏幕上的视觉提示。敌方任意技能的冷却在 Forever 上不可可靠获取，见 [Forever 平台文档](platform/forever.md)和 [Midnight 平台基准](platform/retail-midnight.md)。

## 功能需求

- 「选项 → 插件 → NukeBox → 关键技能」提供显示开关、添加输入框和可移除的技能列表。支持输入已学会的主动技能 ID 或当前客户端语言的准确技能名。
- 每个角色最多保存 12 个技能，按添加顺序显示。同一技能只保留一条。输入无效或角色尚未学会时显示错误。
- 图标栏显示在屏幕下方。技能冷却中显示原生倒计时和遮罩，结束后恢复完整图标。忽略公共冷却。有充能的技能仍可用时显示完整图标，充能耗尽时显示下一次充能的倒计时。
- 每个角色可以选择冷却结束时的动效。旧存档默认使用「仅倒数」。其余选项为「图标脉冲」（原位放大后淡出）、「金色闪边」（图标边框短暂亮起）和「中央弹出」（屏幕中央出现较大的技能图标并淡出）。多个技能同时恢复时，中央图标显示最后触发的技能。
- 「预览」用配置页里的示例图标播放一次短倒数和所选动效，无需添加技能或施法。
- 技能栏变更时刷新。暂时未学会的已配置技能继续列在配置里，重新学会后恢复显示。配置随插件存档保存，重置 NukeBox 时清除。
- [快捷控制条](0005-options-and-controls.md)的「冷却」使用同一个角色显示开关，与配置页同步。

## 技术设计

- 使用 `NukeBoxDB.cooldowns.characters`，以玩家角色 GUID 区分角色。
- Forever API 层封装角色身份、技能解析、技能掌握状态、冷却控件更新和事件列表。通过能力标记决定是否注册功能。
- 用 `GetSpellCooldownDuration(spellID, true)` 忽略公共冷却。充能信息可读时使用普通分支。充能次数是秘密值时，将客户端提供的充能恢复计时直接交给控件显示，可能在尚有充能时也显示恢复进度。
- 冷却和充能的 DurationObject 直接传给原生 Cooldown 控件，由控件推进计时。响应进入世界、技能列表、冷却和充能更新事件。
- 由原生 Cooldown 的 `OnCooldownDone` 回调启动动效，使用原生 AnimationGroup 播放。清理或重绑图标前清除旧技能关联，避免误播。

参考 [Forever API 使用示例](https://github.com/ericosg/wow-forever-addons/blob/main/kb/research/modern-api-patterns.md)及 [Forever 秘密值 API 记录](https://github.com/ericosg/wow-forever-addons/blob/main/kb/research/secret-values-and-restrictions.md)。

动效参考 [OmniCC 的结束效果](https://github.com/tullamods/OmniCC/wiki/The-Display-Tab)、[TellMeWhen 的图标高亮](https://github.com/ascott18/TellMeWhen/blob/master/Components/IconModules/IconModule_IconContainer/IconContainer.lua)和 [Cooldown Pulse 的屏幕提示](https://www.curseforge.com/wow/addons/cooldownpulse)。

## 验证方式

1. 按技能名和 ID 添加同一个已学技能，确认只出现一次。用未学会的技能、无效输入和满 12 条时的额外输入验证提示。
2. 施放其他技能验证公共冷却不会引起遮罩。施放所选技能验证冷却结束后遮罩消失。
3. 切换职业配置导致技能暂时不可用，确认列表保留且图标随技能恢复。测试删除、开关、重载和切换角色。
4. 测试充能技能以及强制 PvP 限制下的刷新，确认原生倒计时正常、无 Lua 错误。
5. 分别预览四种样式，实际施法验证结束动效。重载后检查选中的样式。冷却中删除、禁用或替换技能时，确认旧图标不触发动效。

## 未决问题

- **[待验证]** Forever 实战中充能次数是否受限制，以及客户端对不同技能等级的替换行为。
