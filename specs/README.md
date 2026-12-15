# NukeBox Specs

所有设计文档都放在这个目录，分两类：

- **功能 spec**（`specs/NNNN-<短名>.md`）：一份对应一个插件或一个功能。
- **平台文档**（`specs/platform/<客户端>.md`）：某个 WoW 客户端的 API 限制与可行性，和代码里的 `Platform/<Client>.lua` 一一对应。功能 spec 引用它们，不重复写。

## 约定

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

## 平台文档

| 客户端 | 文档 | Interface | 状态 |
| ------ | ---- | --------- | ---- |
| Retail Midnight (12.x) | [retail-midnight.md](platform/retail-midnight.md) | 120107 | Draft（基准） |
| WoW Forever (1.60.x) | [forever.md](platform/forever.md) | 16001 | Draft（v1 目标） |
