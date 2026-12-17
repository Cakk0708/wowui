# ForeverRumble（手柄震动反馈）

适用于 **《魔兽世界：无限》（World of Warcraft: Forever，Interface `16001`）** 的零依赖原生手柄震动反馈插件（当前版本 `v1.0.0`）。

基于客户端原生 `C_GamePad.SetVibration("Low" / "High")` 双马达接口，内置多段波形调度引擎、优先级抢占与冷却防粘连机制，为战斗、受击、预警、拾取、任务、排本等 13 个高频场景补充细腻的触觉反馈。

## 功能特性

- **双马达多段波形引擎**：组合使用 `"Low"`（低频重震）与 `"High"`（高频轻震），支持单脉冲、双脉冲、高低频交替与渐弱衰减，不同事件闭眼即可分辨手感。
- **优先级与冷却防粘连**：高优先级事件（死亡、升级、被打断、就位确认）可抢占低优先级微震；每个场景具备独立最小触发间隔，避免 AoE 或连续掉血时马达糊成一团。
- **手柄活跃态门控 & 安全停震**：默认仅在手柄模式开启且当前输入源为手柄时触发，键鼠游玩不误震；切换键鼠、手柄断开、重载或登出时自动调用 `StopVibration()` 兜底。
- **12.x / 16001 Secret Values 安全兼容**：血量、战斗受击与拾取消息读取均带 `pcall` 与 `issecretvalue` 防护，战斗中无报错、无污染。
- **可视化配置弹窗 & 即时试震**：通过 `/frumble`、小地图图标或 `ESC → 选项 → 插件` 打开，支持全局强度、低血量阈值、Low/High 硬件测试，以及 13 个场景的独立开关、强度滑条与「试震」按钮。
- **跨插件联动接口**：暴露全局 `ForeverRumble:Play(patternId, opts)` / `ForeverRumble:Trigger(sceneId, opts)`，方便与其他 `Forever*` 插件联动。

## 内置触发场景

| 场景 | 默认状态 | 说明 |
| :--- | :---: | :--- |
| 进入战斗 | 开启 | 进入战斗时低频短沉一震 |
| 战斗受击反馈 | 开启 | 自身受到伤害时轻度低频冲击（0.35s 冷却） |
| 施法被打断 | 开启 | 读条被打断时急促高频双震 |
| 低血量预警 | 开启 | 血量跌破设定阈值（默认 30%）时低频心跳双脉冲 |
| 角色死亡 | 开启 | 角色阵亡时三段渐弱低频长震 |
| 就位确认 / 排本弹窗 | 开启 | 就位确认、随机本或战场确认进本时强双震提醒 |
| 复活邀请 | 开启 | 收到队友复活请求时高低频提示震动 |
| 蓝紫装掉落 | 开启 | 自己拾取精良/史诗/传说物品时双马达庆祝波形 |
| 拾取物品 | 开启 | 打开拾取窗口时轻快高频提示 |
| 任务完成 | 开启 | 交付任务时清脆高低频组合震动 |
| 角色升级 | 开启 | 升级时三段式重磅庆祝震动 |
| 施法完成轻触 | 关闭 | 每次成功施放技能时极轻高频微震（按需开启） |
| 施法失败提示 | 关闭 | 施法失败时轻微高频短震（按需开启） |

## 安装方式

将 `ForeverRumble` 文件夹复制或通过仓库根目录 `./ln.sh` 软链接到无限服插件目录：

```text
<WoW安装目录>/_forever_/Interface/AddOns/ForeverRumble
```

确保目录内直接包含 `ForeverRumble.toc`、`Patterns.lua`、`Engine.lua`、`Core.lua`、`Options.lua`、`Minimap.lua`、`README.md`。

## 使用方法与命令

- **小地图按钮**：左键打开/关闭设置弹窗，右键快速试震，`Shift + 右键` 开关全局震动，左键沿小地图边缘拖动。
- **系统设置入口**：`ESC → 选项 → 插件 → ForeverRumble - 手柄震动反馈`。

| 斜杠命令 | 说明 |
| :--- | :--- |
| `/frumble` 或 `/fr` | 打开 / 关闭配置窗口 |
| `/frumble status` | 查看版本号、原生 API 状态、手柄活跃状态、强度与上次震动 |
| `/frumble toggle` | 开启 / 关闭全局震动总开关 |
| `/frumble test [low\|high\|both] [强度0~1] [毫秒]` | 直接测试硬件马达（默认 `low 0.6 250`） |
| `/frumble play <波形名>` | 强制播放内置波形（如 `level_up`、`ready_check`、`alert_proc`） |
| `/frumble stop` | 立即停止当前震动 |
| `/frumble minimap` | 显示 / 隐藏小地图图标 |
| `/frumble debug` | 开启 / 关闭聊天框调试日志 |
| `/frumble reset` | 恢复所有默认设置 |

## 跨插件调用接口

其他插件可直接调用全局 `ForeverRumble` 对象触发震动：

```lua
if ForeverRumble and ForeverRumble:IsAvailable() then
    -- 播放内置通用波形：alert_proc / alert_warn / tick_light / thump_heavy
    ForeverRumble:Play("alert_proc")

    -- 或触发指定场景（遵循该场景开关与冷却）
    ForeverRumble:Trigger("rare_loot")
end
```
