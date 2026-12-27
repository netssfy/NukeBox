# NukeBox Specs

所有设计文档都放在这个目录，分两类：

- **功能 spec**（`specs/NNNN-<短名>.md`）：一份对应一个插件或一个功能。
- **平台文档**（`specs/platform/<客户端>.md`）：某个 WoW 客户端的 API 限制与可行性，和代码里的 `Platform/<Client>.lua` 一一对应。功能 spec 引用它们，不重复写。

## 约定

- 每次更新都要同步维护对应的 spec，先写或更新 spec，再改代码。已有功能的变更补到原 spec；独立功能或跨模块的共用功能使用新编号，并更新索引。
- 功能 spec 文件名：`NNNN-<短名>.md`，从 `0001` 起编号递增，不复用。
- 平台文档文件名：`platform/<客户端>.md`，用小写短名，例如 `forever.md`、`retail-midnight.md`，不编号。
- 功能 spec 包含：背景、范围（做 / 不做）、功能需求、技术设计、验证方式、未决问题。
- 状态写在文件头：`Draft` → `Accepted` → `Implemented` / `Rejected`。
- 可行性结论必须给出来源（官方 API 说明、wiki、现役插件源码）。需要进游戏确认的点标成 **[待验证]**。
- `retail-midnight.md` 是平台基准；其他客户端的平台文档只写与它的差异。

## 功能 spec

| 编号 | 名称 | 插件目录 | 状态 |
| ---- | ---- | -------- | ---- |
| 0001 | [战场敌方名单面板](0001-bg-enemy-frames.md) | `NukeBox/` | Draft |
| 0002 | [战场头顶职业标记](0002-bg-class-markers.md) | `NukeBox/` | Draft |
| 0003 | [战场队友面板](0003-bg-ally-frames.md) | `NukeBox/` | Draft |
| 0004 | [关键技能冷却提示](0004-key-cooldowns.md) | `NukeBox/` | Implemented |
| 0005 | [游戏内配置与快捷控制条](0005-options-and-controls.md) | `NukeBox/` | Implemented |
| 0006 | [战场墓地复活倒计时](0006-graveyard-respawn.md) | `NukeBox/` | Implemented |
| 0007 | [战场资源点争夺倒计时](0007-alterac-objective-timers.md) | `NukeBox/` | Implemented |
| 0008 | [战场入场邀请倒计时](0008-bg-queue-timer.md) | `NukeBox/` | Implemented |

| 0009 | [团队聊天发送测试](0009-chat-send-test.md) | `NukeBox/` | Retired |
| 0010 | [战场倒计时报点](0010-bg-announcements.md) | `NukeBox/` | Implemented |

| 0011 | [战场局势预测与战术报点](0011-bg-strategy.md) | `NukeBox/` | Implemented |

| 0012 | [触发技能弧形提示](0012-spell-procs.md) | `NukeBox/` | Implemented |
| 0013 | [战场手动治疗标记](0013-bg-healer-marks.md) | `NukeBox/` | Implemented |

| 0014 | [战歌峡谷小屋增益刷新倒计时](0014-warsong-buff-timers.md) | `NukeBox/` | Implemented |

## 用户文档

仓库根目录的 [README](../README.md) 汇总当前 Forever 版本的用户可用功能、配置入口、命令和验证步骤。功能变更后按对应 spec、`NukeBox.toc` 加载模块、配置页和命令帮助核对 README；已退役的功能只保留在规格索引中。仍需进游戏检查的行为以各功能 spec 的验证说明为准。

README 在各功能说明下展示独立的预览占位图。图片都放在 `docs/images/previews/`，每张图下方标明对应文件路径。拿到实机截图后直接替换对应的同名 PNG，README 会沿用原链接。

## 平台文档

| 客户端 | 文档 | Interface | 状态 |
| ------ | ---- | --------- | ---- |
| Retail Midnight (12.x) | [retail-midnight.md](platform/retail-midnight.md) | 120107 | Draft（基准） |
| WoW Forever (1.60.x) | [forever.md](platform/forever.md) | 16001 | Draft（v1 目标） |
