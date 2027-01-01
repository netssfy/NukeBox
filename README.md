# NukeBox

NukeBox 是《魔兽世界》的战场 PvP 插件，当前支持 **WoW Forever 1.60.x（Interface 16001）**，覆盖战歌峡谷、阿拉希盆地、黑矛群岛和奥特兰克山谷。个人冷却队列也可在战场外使用。

![NukeBox Logo](docs/images/nukebox-logo.png)

## 功能

每张占位图下方都标有截图替换路径。把实机截图保存为对应的同名 PNG，文档就会显示新图。

### 敌方与己方名单

- 并排查看双方人数、职业构成及玩家名单。每行显示名字、职业图标、职业色血条、团队标记及计分板提供的本场累计伤害、治疗和军阶。当前目标会高亮，客户端可识别的敌方旗手会额外标记。
- 左键选中玩家，右键设为焦点。敌方血量随当前可绑定的单位更新，例如可见姓名板、目标或焦点。
- 点击表头可按职业、伤害、治疗或军阶排序，再点一次反转顺序。双方独立保存排序；数值排序受限时会使用本场最近可读的值，战斗中需要重排时会延后到脱战。
- 点击敌方或己方名单每行最右侧的「+」手动标记治疗，亮绿色表示已标记，再点一次取消。标记持续到离场或重载。能匹配到可见姓名板时，头顶持续显示绿框白十字徽记，关闭职业图标后也会显示。
- 两块面板可独立调整缩放和不透明度。达到设定人数后使用紧凑布局（默认 16 人），奥山可切换双列。

![敌方与己方名单预览占位图](docs/images/previews/enemy-and-ally-rosters.png)

截图替换路径：`docs/images/previews/enemy-and-ally-rosters.png`

![手动治疗标记预览占位图](docs/images/previews/healer-marks.png)

截图替换路径：`docs/images/previews/healer-marks.png`

### 姓名板职业标记

在可见的玩家姓名板上显示职业图标，用边框区分阵营并放大当前目标的图标。可以分别控制阵营显示，调整大小、垂直偏移、不透明度、边框颜色和目标缩放。友方标记取决于客户端是否支持友方姓名板。开启自动管理后，进战场时开启所需姓名板，离场时恢复原设置。

![姓名板职业标记预览占位图](docs/images/previews/nameplate-class-markers.png)

截图替换路径：`docs/images/previews/nameplate-class-markers.png`

### 友方治疗视图

- 在「职业标记」页开启「友方治疗视图」（默认关闭）。客户端允许显示友方姓名板时，友方职业图标按配置大小显示，旁边显示实时血条。
- 填入已学会的单体治疗法术 ID，按「确定」或 Enter 保存。填 `0` 时仅显示血条。确认超出法术射程时，职业图案和血条变灰；无法判断时显示「射程未知」并保留原色。射程以所选法术为准。
- 点击「己方」名单选中队友后，该队友的头顶血条上方会分两排显示客户端可读的光环，红框为减益，绿框为增益，每排最多 4 个。

### 个人冷却队列与语音

- 在「关键技能」页管理个人冷却队列。显示区跟随游戏原生冷却布局，第一行合并重要技能与效能技能，第二行显示物品冷却。每行按可读的剩余时间从短到长排列。只显示正在冷却的项目，忽略公共冷却；充能耗尽后显示下一次恢复。
- 客户端支持编辑时，可脱战选择技能或物品图标并移动分组，或移回「未追踪」。可以拖动整个队列、调节背景不透明度，并独立移动和预览就绪图标、调整提示时长。短时间内多个项目恢复时合并提示。
- 可开启客户端语音播报，调整速度、测试语音，并为每个已追踪项目单独开关。就绪时播报项目名称；尝试使用仍在冷却的技能且客户端能确认状态时，对应图标闪烁，并可播报剩余时间或「冷却中」。语音依赖客户端支持和游戏的「对话音效」设置。

![个人冷却队列与语音预览占位图](docs/images/previews/personal-cooldowns.png)

截图替换路径：`docs/images/previews/personal-cooldowns.png`

### 触发技能弧形提示

在「触发技能」页查看当前职业已识别的条件技能和触发增益。点击图标开关补充提示，右键预览。启用的技能触发时可在屏幕中央两侧看到弧线及技能图标；已有游戏原生警报时避免重复显示。原生和补充警报共用设置页中的不透明度，设为 0% 可隐藏两者。

点技能图标右下角的色块选中技能，再点上方预设色板即可保存并预览。多个技能同时触发时，各自的图标边框保留对应颜色，弧线跟随最近触发且仍有效的技能。

![触发技能弧形提示预览占位图](docs/images/previews/spell-proc-alerts.png)

截图替换路径：`docs/images/previews/spell-proc-alerts.png`

### 战场入场邀请

收到入场邀请后，屏幕上方显示战场名称、剩余时间和进度条。多个邀请按到期先后排列，剩余 30 秒和 10 秒时依次变橙、变红。「进入」「离开」可唤起对应的游戏确认窗口，由玩家在原生窗口完成操作。可在「其他」页开关倒计时、解锁并拖动位置。

![战场入场邀请预览占位图](docs/images/previews/battleground-invite.png)

截图替换路径：`docs/images/previews/battleground-invite.png`

### 墓地复活倒计时

> **战术性死亡：卡下一波复活，跟队友一起重新集结。** 存活时先看高亮的「预计」复活墓地和剩余秒数。如果已经难以脱身、下一波又快到了，可以选择在复活波前战术性死亡并及时释放灵魂，减少等复活的时间。

**同场队友越多贡献有效采样，墓地覆盖就越完整，旧估算也能更快校准。** 客户端允许插件通信时，各墓地使用最新的有效系统采样。通信受限时使用本地采样。

释放灵魂后，插件读取当前墓地的系统计时。采样后按 30 秒循环估算，标为「约」。没有数据的墓地显示「未知」；无法自动识别当前墓地时，可用「校准」指定本次采样的墓地。数据足够时，高亮「当前」或「预计」复活墓地。

面板默认跟随控制条，可在「其他」页解锁后拖到独立位置，也可通过控制条的「墓地」按钮开关。

![墓地复活倒计时预览占位图](docs/images/previews/graveyard-respawn.png)

截图替换路径：`docs/images/previews/graveyard-respawn.png`

### 据点争夺、局势预测与战术报点

| 战场 | 面板内容 |
| ---- | ---- |
| 战歌峡谷 | 双方四个小屋的增益刷新倒计时，恢复 20 秒、狂暴 120 秒。检测到本人拾取并匹配小屋时自动开始，也可点对应行的「已拾取」手动记录。「我方旗手」和「敌方旗手」各有六条报点，按携旗者阵营区分。 |
| 阿拉希盆地 | 显示争夺中的资源点及倒计时、双方资源与据点数，以及按当前收入估算的胜方、终局比分和剩余时间。提供回防、争夺或保持占领等建议，并可估算逆转所需据点数。战术键盘可组合据点、进攻 / 防守 / 支援 / 敌情与敌情人数，预览后发送。 |
| 黑矛群岛 | 显示全部据点状态、争夺倒计时和资源赛跑预测。提供营地、废墟、哨塔和沉船海湾的我方旗手去向、敌方旗手去向和求援报点。相应收入有实测数据时可估算逆转所需据点数。 |
| 奥特兰克山谷 | 显示正在争夺的墓地、哨塔和碉堡及剩余时间。 |

争夺面板可拖动标题并保存位置。计时旁的 `~` 表示估算，`—` 表示剩余时间不可用。资源预测随当前占领和收入更新，数据不足时显示未知或等待采样。

脱战后，点击可用行的「发送」按钮可将据点状态、预测、战术提示或墓地复活时间发到战场频道（`/bg`）。支持快捷发送的行也可用 Alt 或 Shift 加左键。战斗中面板继续刷新，发送暂时停用；未知或已结束的计时无法发送。

#### 战歌峡谷预览

![战歌峡谷预览占位图](docs/images/previews/warsong-tactics.png)

截图替换路径：`docs/images/previews/warsong-tactics.png`

#### 阿拉希盆地预览

![阿拉希盆地预览占位图](docs/images/previews/arathi-tactics.png)

截图替换路径：`docs/images/previews/arathi-tactics.png`

#### 黑矛群岛预览

![黑矛群岛预览占位图](docs/images/previews/darkspear-tactics.png)

截图替换路径：`docs/images/previews/darkspear-tactics.png`

#### 奥特兰克山谷预览

![奥特兰克山谷预览占位图](docs/images/previews/alterac-objectives.png)

截图替换路径：`docs/images/previews/alterac-objectives.png`

## 安装

插件目录是仓库里的 `NukeBox/`，需要放到游戏的 `_forever_\Interface\AddOns\` 下，最终路径为 `...\AddOns\NukeBox\NukeBox.toc`。

下面把 `<WoW>` 换成你的游戏安装目录（战网默认：Windows `C:\Program Files (x86)\World of Warcraft`，macOS `/Applications/World of Warcraft`）。

### Windows

开发时推荐用目录联接（junction），改完代码 `/reload` 即生效，不需要管理员权限。在**命令提示符（cmd）**里执行：

```bat
mklink /J "<WoW>\_forever_\Interface\AddOns\NukeBox" "<仓库路径>\NukeBox"
```

或在 **PowerShell** 里执行：

```powershell
New-Item -ItemType Junction -Path "<WoW>\_forever_\Interface\AddOns\NukeBox" -Target "<仓库路径>\NukeBox"
```

不想用联接的话，直接把 `NukeBox` 文件夹复制到 `<WoW>\_forever_\Interface\AddOns\`，每次改代码后重新复制。

如果 `AddOns` 文件夹不存在，先手动创建。

### macOS

```sh
ln -s "$PWD/NukeBox" "<WoW>/_forever_/Interface/AddOns/NukeBox"
```

在仓库根目录执行。

## 游戏内配置

点击控制条的「配置」、输入 `/nb config`，或打开「选项 → 插件 → NukeBox」。控制条提供「敌方」「己方」「标记」「冷却」「地图」「墓地」「争夺」快捷开关，其中「地图」切换游戏自带的战场地图。左键拖动「NukeBox」按钮可移动控制条，单击可折叠或展开，折叠后仍可打开配置。

各战场子页可单独配置敌我名单和该地图的争夺或战术面板，与对应的全局开关同时生效。解锁名单后可拖动表头。战斗中的受保护布局和姓名板管理改动会在脱战后应用。

复选框点击即保存。缩放、不透明度等滑块显示当前值，调整后即时保存。点击滑块旁的「恢复默认」可单独恢复该项。法术 ID 和颜色等输入框按回车或点击各自的「确定」保存，失焦保留草稿，按 Esc 取消修改。

![游戏内配置与快捷控制条预览占位图](docs/images/previews/settings-and-controls.png)

截图替换路径：`docs/images/previews/settings-and-controls.png`

## 命令

| 命令 | 作用 |
| ---- | ---- |
| `/nb` | 显示帮助 |
| `/nb config` | 打开游戏内配置 |
| `/nb lock` / `/nb unlock` | 锁定 / 解锁名单面板拖动 |
| `/nb scale <0.5-2>` | 同时缩放两块名单面板 |
| `/nb test [10\|15\|40]` | 在战场外显示假名单，默认 10 人。再次输入 `/nb test` 关闭 |
| `/nb allies on\|off` | 开关队友面板 |
| `/nb markers` | 开关职业标记 |
| `/nb markers enemy` / `/nb markers ally` | 分别开关敌方 / 友方标记 |
| `/nb markers size <16-64>` | 设置职业标记大小 |
| `/nb markers cvars on\|off` | 开关战场内姓名板自动管理 |
| `/nb markers test` | 在战场外切换附近玩家的职业标记测试 |
| `/nb graveyard` | 查看墓地计时诊断 |
| `/nb reset` | 重置插件设置和位置 |

## 验证

1. 在角色选择界面的「插件」中启用 NukeBox。进游戏后输入 `/console scriptErrors 1`，再输入 `/reload`。
2. 在战场外使用 `/nb test 10`、`/nb test 15`、`/nb test 40` 检查名单布局和表头排序。打开姓名板（默认 V 键）后，用 `/nb markers test` 检查职业标记。
3. 在「关键技能」和「触发技能」页面检查预览及设置保存。若要模拟 PvP 数据限制，可执行 `/console addonPvPMatchRestrictionsForced 1` 和 `/console addonCombatRestrictionsForced 1`，测完将两项改回 `0`。
4. 实战检查入场邀请、名单选中与焦点、计分板更新、地图计时、墓地校准及战斗前后的报点。开启友方治疗视图，检查队友血条、进出治疗射程和选中目标后的增益与减益。各项详细步骤和待实测的客户端行为见 [功能规格](specs/README.md)。

## 许可证

[Apache License 2.0](LICENSE)
