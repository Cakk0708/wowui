# ForeverTaintWatch

**版本：v1.0.4**
适用于《魔兽世界：Forever》（Interface 16001）的**零污染插件污染（Taint）与暴雪保护拦截诊断工具**。

当游戏弹出「xxx 已被禁用，因为该功能只对暴雪的 UI 开放」时，暴雪默认提示不会显示具体被拦截的受保护函数及污染源头。`ForeverTaintWatch` 通过实时拦截记录、案发前事件回放与主动 `issecurevariable()` 污染扫描，帮助你快速定位根因。

---

v1.0.2 的污染快照增加了聊天分页、停靠顺序和手柄焦点字段检查。仅检查字段来源，不采集聊天内容。

## 核心功能

1. **实时捕获暴雪拦截与错误**
   * 自动监听 `ADDON_ACTION_BLOCKED`、`ADDON_ACTION_FORBIDDEN`、`LUA_WARNING`，并可选捕获普通 Lua 报错。
   * 完整记录背锅插件名、被拦截函数名、战斗/区域状态、`debugstack()` 调用栈，并支持短时间重复项自动聚合去重。
2. **案发前事件回放（Ring Buffer）**
   * 轻量环形缓冲区持续记录进/脱战、切场景、切目标、光环刷新、任务更新、背包/拾取等关键事件。
   * 一旦触发保护拦截，自动冻结案发前最近 20 条事件，还原触发现场。
3. **主动污染扫描与基线对比（Baseline Diff）**
   * 使用暴雪原生 `issecurevariable()` 只读扫描高频雷区（`ObjectiveTrackerFrame`、`UISpecialFrames`、`UIPanelWindows`、`SettingsPanel`、冷却管理器 CDM 框体、`GameTooltip`、动作条等）。
   * 支持「记录基线 -> 操作目标插件 -> 对比新增污染」，在脱战状态下就能精准定位是哪一步操作造成了污染。
4. **严格零污染设计（手柄模式特别加固）**
   * 不修改任何暴雪原生框体，不向 `UISpecialFrames` / `StaticPopupDialogs` / `SettingsPanel` 写入数据，右上角关闭按钮覆写为直接 `Hide()`（绕过 `HideUIPanel`）。
   * 手柄模式（`C_GamePad.IsEnabled()`）与战斗中跳过 Lua 主动 `EditBox:SetFocus()`，避免触发 `FrameControlsManager` / `InputBindingManager` 焦点污染；全局 `seterrorhandler` 改为按需开启。
5. **持久化落盘与一键复制报告**
   * 日志自动保存到 `WTF/Account/<账号>/SavedVariables/ForeverTaintWatch.lua`（默认保留最近 100 条）。
   * 面板内置一键全选复制框，可一键复制单条详情、近期汇总或扫描报告。
6. **暴雪原生 `taintLog` 快捷联动**
   * 支持在面板或命令行一键切换 `taintLog`（`0` / `1` / `2`），配合 `_forever_/Logs/taint.log` 追踪 C 引擎层污染源头。
7. **小地图快捷图标（带拦截红点计数）**
   * 可沿小地图边缘自由拖动并记忆角度；当捕获到暴雪保护拦截时自动显示红色计数角标。
   * 左键开关诊断窗、右键一键全量扫描、`Shift + 右键` 记录/对比基线。

---

## 使用方法

### 常用命令

| 命令 | 说明 |
| :--- | :--- |
| `/ftw` 或 `/taintwatch` | 打开 / 关闭诊断面板 |
| `/ftw scan [关键词]` | 立即执行主动污染扫描（可填插件名如 `Forever` 进行筛选） |
| `/ftw base` | 记录当前污染基线 |
| `/ftw diff` | 对比基线，列出刚刚操作新增的污染 |
| `/ftw pages` | 查看最近 12 条聊天分页记录。切页时和最后一次切换 0.3 秒后各记录一次窗口编号及 LB/RB 绑定。原生输入按钮仅代表绑定目标，不代表对应动作已执行。随诊断日志保存，`/ftw clear` 同时清空，不记录消息或窗口标题。 |
| `/ftw taintlog` | 查看当前级别，追加 `0` 关闭、`1` 简要、`2` 详细。设置后回读确认 |
| `/ftw clear` | 清空历史拦截与错误日志 |
| `/ftw minimap` | 显示 / 隐藏小地图快捷图标 |
| `/ftw status` | 查看当前监控状态与日志数量 |

### 推荐排查流程

1. **排查已有拦截弹窗**：
   * 安装并启用 `ForeverTaintWatch`，同时执行 `/ftw taintlog 1` 并 `/reload`。
   * 复现报错后输入 `/ftw`，点击对应记录 -> 点击「全选当前详情」复制报告（必要时一并查看 `_forever_/Logs/taint.log`）。
2. **排查某个插件到底污染了哪里**：
   * 脱战状态下打开 `/ftw` -> 切到「主动污染扫描」-> 点击「记录基线」。
   * 操作目标插件（开关功能、打开配置窗、进战打怪等）。
   * 回到面板点击「对比新增污染」，即可直接看到新增污染的框体字段与归属插件。
