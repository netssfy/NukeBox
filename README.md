# NukeBox
PvP Addons for World of Warcraft

战场插件：敌方名单面板、队友面板、姓名板职业标记。当前支持 WoW Forever（Interface 16001）。

敌方和己方名单右侧显示计分板上的本场累计伤害和治疗，随计分板刷新。

战场中释放灵魂后，控制条下方会显示下一波墓地复活的剩余秒数。能根据当前位置匹配到墓地时，同时显示墓地名称。

争夺倒计时面板显示奥山的墓地、哨塔和碉堡，以及阿拉希盆地和黑矛群岛的资源点。左键拖动标题即可移动并保存位置。`~` 表示估算，`—` 表示当前没有可用的剩余时间。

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

## 测试

1. 打开 Lua 报错显示（或安装 BugSack）：
   ```
   /console scriptErrors 1
   ```
2. 角色选择界面左下角「插件」里确认 NukeBox 已勾选，进游戏后 `/reload`。
3. 战场外用假数据测面板：
   - `/nb test`：10 人
   - `/nb test 15`：15 人
   - `/nb test 40`：40 人（16 人及以上进入紧凑模式）
   - 再输 `/nb test` 关闭
4. 战场外测姓名板职业标记：先打开姓名板（默认 V 键），再 `/nb markers test`，附近玩家头顶会出现职业图标；再输一次关闭。
5. 模拟战场里的插件限制（受保护值等），测完改回 `0`：
   ```
   /console addonPvPMatchRestrictionsForced 1
   /console addonCombatRestrictionsForced 1
   ```
6. 进真实战场验证：敌方名单从计分板读取，进场后几秒内出现；点击行选中敌人，右键设为焦点。

## 游戏内配置

NukeBox 控制条可以快速开关敌方名单、己方名单、职业标记、关键技能冷却和游戏自带的战场小地图。用鼠标左键拖动「NukeBox」按钮可以移动控制条，位置会自动保存。单击按钮可折叠或展开。点击「配置」可直接打开详细设置，折叠时也能使用。战斗中切换名单面板会在脱战后生效。

输入 `/nb config`，或打开「选项 → 插件 → NukeBox」。主页面可调整面板缩放、锁定、队友面板、施法条和紧凑模式。展开 NukeBox 下的「职业标记」可调整阵营显示、图标样式和姓名板自动管理。

复选框点击即保存，普通输入框按回车或离开焦点保存，关键技能的时长和语速按回车或各自的确定按钮保存，Esc 取消修改。解锁后拖动表头可调整位置。战斗中的面板布局和姓名板自动管理变更会在脱战后生效。

在「关键技能」子页输入当前角色已学会的技能名或技能 ID，点击「添加」或按回车。屏幕下方的图标会显示所选技能的冷却进度，冷却结束后恢复为完整图标。每个角色最多可添加 12 个技能，可在同一页移除技能或关闭图标栏。

「结束动效」可选仅倒数、图标脉冲、金色闪边或中央弹出。点击「预览」即可试看，样式按角色保存。

## 命令

| 命令 | 作用 |
| ---- | ---- |
| `/nb` | 显示帮助 |
| `/nb config` | 打开游戏内配置 |
| `/nb lock` / `/nb unlock` | 锁定 / 解锁面板拖动（拖表头移动） |
| `/nb scale <0.5-2>` | 缩放两个面板 |
| `/nb test [10\|15\|40]` | 测试模式 |
| `/nb allies on\|off` | 开关队友面板 |
| `/nb reset` | 重置位置和设置 |
| `/nb markers` | 开关职业标记 |
| `/nb markers enemy` / `ally` | 分别开关敌方 / 友方标记 |
| `/nb markers size <16-64>` | 标记大小 |
| `/nb markers cvars on\|off` | 进战场时是否自动打开姓名板 |
| `/nb markers test` | 战场外测试标记 |

战斗中修改布局类设置会在脱战后生效。
