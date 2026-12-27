# 0012 — 触发技能弧形提示

- 状态：Implemented
- 平台：WoW Forever（参见 [平台限制](platform/forever.md)）

## 功能需求

- 使用游戏原生技能触发提示。客户端为支持的玩家技能提供屏幕中心弧形光效，并指定贴图、位置、颜色和大小。
- 触发技能设置页按当前角色职业展示 Forever 支持的条件技能和触发增益，使用游戏技能图标网格。点击图标切换补充警报，选中边框高亮，悬停显示技能名称和状态，右键预览该技能。各职业选择独立保存；战士旧压制开关迁移为压制选中项。
- 每个技能图标右下角显示颜色样本。点击色块选择要编辑的技能，通过共用颜色输入框设置 `#RRGGBB`，按回车或点击「确定」保存并预览。切换技能或失焦保留各技能的未确认草稿，Esc 取消当前草稿。颜色按职业和技能 ID 独立保存，默认红橙色 `#FF732A`。右键图标按该技能已保存的颜色预览。
- 补充提示显示双侧弧线和技能图标。多个技能同时触发时，弧线使用最近激活且仍有效的技能颜色，每个技能图标用自己的颜色描边。触发结束、死亡或关闭设置时消失。游戏原生警报保留原色，已有原生警报时避免重复显示补充提示。
- 保留原生法术警报不透明度（0–100%）及三秒预览。真实提示和预览均使用当前已确认的不透明度，0% 时均不可见；输入使用通用确认控件，原生设置由客户端持久化。

## 技术设计

- Forever 原生 `SpellActivationOverlayFrame` 监听 `SPELL_ACTIVATION_OVERLAY_SHOW/HIDE`，根据客户端事件参数显示、镜像、淡入淡出及脉动原生贴图。补充提示使用单独的普通框体、原生 `SpellActivationOverlayMixin`、模板、GenericArc 01 游戏贴图（FileDataID 450917）及 `LeftRight` 位置，避免修改原生框体的数据与显示。
- 平台层读取 `spellActivationOverlayOpacity` 和 `displaySpellActivationOverlays`，经原生 `Settings.SetValue` 更新透明度，原生设置回调处理显示开关。缺少相关配置或技能状态接口时依据能力标记隐藏对应设置。
- Forever 平台维护九职业触发候选表，覆盖原生激活、明确的条件技能可用性（如压制、反击、还击）与玩家触发增益（如寒冰指、节能施法、暗影冥思、漩涡武器）。技能名称和图标来自 `C_Spell.GetSpellInfo`；不属于当前职业或客户端无对应技能信息的条目不显示。
- 客户端没有枚举全部触发技能的接口。通过原生激活事件发现已学但候选表尚未包含的技能，记录于当前职业，以扩展列表。已知等级 ID 归并至相同条目。普通主动技能不会因可用而被误判为触发技能。
- 优先读取原生激活高亮；明确的条件技能使用 `C_Spell.IsSpellUsable`（可用或仅缺资源），增益使用 `C_UnitAuras.GetPlayerAuraBySpellID` 及必要的可读层数。只使用可读返回值，不依赖战斗日志或猜测秘密数据。技能可用性、玩家光环、技能变化、姿态、目标、死亡与原生警报事件驱动刷新。不同职业和 PvP 场景的状态 **[待验证]**，无法确认时隐藏。
- 来源：[Forever 原生提示实现](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_FrameXML/SpellActivationOverlay.lua)、[Forever 法术 API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/SpellDocumentation.lua)、[Forever 光环 API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitAuraDocumentation.lua)、[各职业 Forever 触发实现](https://github.com/ennvina/spellactivationoverlay/tree/main/classes)、[原生贴图编号](https://github.com/ennvina/spellactivationoverlay/blob/main/textures/texname.lua)。

## 验证方式

- `/reload` 后打开 `/nb config` → 触发技能，检查仅显示当前职业图标，点击、右键预览、悬停名称及持久化勾选。切换不同职业角色确认列表和选择独立。
- 分别确认 25%、50%、100% 和 0% 不透明度，点击预览或右键技能图标，检查与真实触发的透明度一致。
- 战士触发压制、复仇等条件技能；法师触发寒冰指与节能施法；其他职业验证各自的可用性及增益项。检查多个触发同时存在、触发消失、切换目标/姿态、死亡以及原生效果去重 **[待验证]**。
- 关闭选中项或透明度 0% 后确认补充提示关闭；切换其他职业、重载与重置后检查设置。
- **[待验证]** 分别给两个技能设不同颜色，检查色块、右键预览和真实触发。未确认时切换技能再切回，检查草稿保留、无效值不保存、Esc 恢复已保存色。两个技能同时触发时核对图标边框、最新触发弧线与结束后的颜色回退。重载后颜色仍独立保存。
