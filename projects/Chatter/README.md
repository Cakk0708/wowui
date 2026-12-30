# Chatter（无限服 Forever 完整复活版）

**版本：`v1.3.0`**（基于原版 Chatter `1.7.5` 适配 **《魔兽世界：无限》World of Warcraft: Forever，Interface `16001` / 12.x 内核**）

Chatter 是一款经典、高度可定制的模块化聊天增强插件。本复活版完整保留原版全部模块与 `ChatterDB` 配置结构，并修复了从 9.0 到 12.x/Forever 之间的全部 API 破坏性变更与机密值冲突。

---

## 核心功能

- **界面美化与排版**：自定义聊天框背景与边框（`ChatFrameBorders`）、隐藏侧边与底部按钮（`Buttons`）、自定义字体与字号（`ChatFont`）、标签页样式调整（`ChatTabs`）、文本对齐（`Justify`）、禁用自动淡出（`ChatFading`）、解除窗口缩放限制（`TinyChat` / `AllResize`）、提升历史缓存行数（`Scrollback`）。
- **输入框增强**：输入框背景/边框/位置自定义与按频道染色（`EditBox`）、输入框历史记录（`EditBoxHistory`）、黏性频道记忆（`StickyChannels`）。
- **阅读与便捷交互**：
  - 时间戳（`Timestamps`）与频道名称缩写（`ChannelNames`）、按名称记忆频道颜色（`ChannelColors`）；
  - 玩家姓名职业染色、等级显示与 Tab 自动补全（`PlayerNames`）；
  - 小号/大号备注联动（`AltNames`）；
  - 聊天内容一键复制（`CopyChat`）与网址链接点击复制（`UrlCopy`）；
  - 鼠标悬停聊天链接显示提示框（`LinkHover`）；
  - 鼠标滚轮快速滚动（`ChatScroll`）；
  - 关键词高亮提醒（`Highlight`）、点击“求组/inv”直接邀请（`ClickInvite`）；
  - `/tt <内容>` 快速密语目标（`Telltarget`）、`/gr <内容>` 自动切换团队/小队/副本频道发言（`GroupSay`）；
  - 长消息拆分（`SplitText`）、自动聊天日志（`AutoLogChat`）、延迟显示公会今日信息（`DelayGMOTD`）。
- **聊天窗口贴合式手柄语音输入栏（`GamepadVoice`，`v1.2.0`）**：
  - **直接融入左下角 Chatter 聊天窗口**：输入栏直接吸附在当前活动聊天框原输入框位置（与聊天框同宽、继承 Chatter 边框背景与字体、自动根据当前切换的聊天标签页匹配默认频道），并在聊天框右下角（复制按钮旁）提供麦克风小图标入口。
  - **零污染设计**：所有框体均挂在 `UIParent` 下，不触碰 `ChatFrame1..10` 子树与 `UISpecialFrames`，与原生手柄 `LB/RB` 分页完全兼容。
  - 配合菜单栏离线语音应用 [`ChatterVoice.app`](../../tools/ChatterVoice/README.md)（无需配置系统听写、无需设系统快捷键），非战斗下**按住右摇杆 `R3` 说话、松手自动上屏**：
    - **`按住 R3`**：展开聊天框语音输入栏并开始独立离线语音识别，**松开 `R3`** 自动经魔兽热词纠错后粘贴上屏；
    - **`A (PAD1)`**：确认发送并收起输入栏；
    - **`Y (PAD4)`**：一键清空（或直接再次按住 `R3` 自动覆盖重说，绝不与上一句拼接）；
    - **`LB / RB` 或 `X (PAD3)`**：循环切换可用发言频道（`智能队/团` → `密语友方目标` → `回复最近密语` → `小队/团队/副本` → `公会` → `说/大喊` → `综合与世界数字频道`）；
    - **`十字键 ↑ / ↓`**：在「回复密语」下切换最近多个密语玩家，在其他频道下翻阅最近发送历史；
    - **`B (PAD2)`**：清空并关闭（按住说话期间按 `B` 直接放弃录音）；**进入战斗或载具时安全状态驱动（`SecureHandlerStateTemplate`）立即原子归还全部手柄按键**。

---

## 安装方式

将 `Chatter` 文件夹复制或软链接到无限服插件目录：

```text
<WoW安装目录>/_forever_/Interface/AddOns/Chatter
```

---

## 使用方法

- 打开配置窗口：
  - 点击**小地图边缘的 Chatter 圆形快捷按钮**（左键打开/关闭独立配置窗口，右键切换手柄语音输入栏，Shift+右键输出自检状态，左键沿小地图边缘拖动位置）；
  - 或在聊天框输入 `/chatter`，或在聊天标签页右键点击 **Chatter Settings**，或在 `ESC → 选项 → 插件 → Chatter` 中点击「打开 Chatter 独立配置窗口」。
- 常用斜杠命令：
  - `/chatter`：打开 Chatter 独立宽屏配置窗口（支持左侧分类导航、模块实时启停、核心兼容模式、Profile 管理）
  - `/chatter minimap`：显示 / 隐藏小地图快捷按钮（与配置窗口内开关实时同步）
  - `/chatter help`：查看全部斜杠命令帮助
  - `/cv`（或 `/cvoice`、`/chatter voice`）：打开 / 关闭贴合聊天框的手柄语音输入栏
  - `/cv status`（或 `/chatter status`）：查看原生控件污染自检及手柄语音输入状态、当前可切频道队列
  - `/cv key <PADRSTICK|PADLSTICK|PADBACK|NONE>`：快速切换非战斗自动绑定的手柄按住说话键（也可在 `ESC → 按键设置 → Chatter` 中绑定）
  - `/tt <内容>`：密语当前目标
  - `/gr <内容>`：自动发送到当前队伍/团队/副本频道

---

## Forever（16001 / 12.x）复活修复记录

1. **TOC 与环境识别**：更新 `Interface` 为 `16001`；移除会篡改全局 `FCF_StartAlertFlash` 导致 Taint 的过期库 `LibChatAnims`；扩展 `Chatter.IsRetail()` 以识别 Forever 客户端。
2. **内置库 12.x 兼容**：修复 `LibDialog-1.0` 对话框缺失 `BackdropTemplate`；为 `AceGUIWidget-DropDown` 添加无 `UIDropDownMenuTemplate` 时的纯 Lua 兜底；修复 `AceGUIContainer-BlizOptionsGroup` 空父框体引用。
3. **12.x 机密值（Secret Values）保护**：新增 `Chatter.IsSecretValue`，为 `Timestamps`、`ChannelNames`、`PlayerNames`、`AltNames`、`ClickInvite`、`DelayGMOTD`、`UrlCopy`、`Highlight`、`CopyChat`、`LinkHover` 全部加上机密值守卫，防止战斗/副本中触发 Lua 报错。
4. **11.0+ 原生菜单系统迁移**：`Chatter.lua` 聊天标签右键菜单与 `AltNames.lua` 玩家右键「设置大号」菜单全面迁移至 `Menu.ModifyMenu`，移除对已废弃 `UIDropDownMenu_AddButton` 与 `UnitPopupButtons` / `UnitPopupMenus` 的直接依赖。
5. **Backdrop 与旧社交/聊天 API 修复**：修复 `ChatFrameBorders.xml` 废弃 `<Backdrop>` 节点与 `EditBox.lua` 缺少 `BackdropTemplate`；修复 `PlayerNames.lua` 的 `C_FriendList.GetFriendInfoByIndex` / `GetWhoInfo` table 返回值解析；修复 `CopyChat.lua` 坏掉的 `gsub` 正则并改用 `GetMessageInfo`；统一封装 `C_ChatInfo.SendChatMessage` 与 `ChatFrameUtil.AddMessageEventFilter`。

### v1.0.1 手柄翻页兼容性

修复聊天标签缺少旧版纹理时的初始化错误。标签隐藏和滚轮切换保留原生脚本，复制按钮随聊天框显示或隐藏。更新后输入 `/reload`，用 LB/RB 来回翻页，检查聊天标签和复制按钮能否正常显示。

### v1.0.2 原生聊天分页焦点

Forever 由客户端管理标签透明度、淡出和闪烁，隐藏对应的两个 Chatter 设置，保留已保存的配置。输入框标题和聊天窗口锁定改用安全后置钩子。更新后先执行 `/reload`，在聊天焦点下连续用 RB 切换综合、战斗记录、自定义页，再用 LB 反向切回。


### v1.0.3 原生窗口与按钮脚本

- 侧栏、缩放按钮、链接悬停和输入内容变化改用安全后置钩子。翻页时保留原生显示脚本，缩放控件和置底按钮存放在插件内部。
- 临时聊天窗口在客户端完成创建后再装饰，不再主动重排聊天栏。
- 输入 `/chatter status` 查看版本和部分分页字段的污染来源。只显示版本表示检查的字段未报告污染，仍可能存在其他污染路径。
- 若仍卡页且已安装 ForeverTaintWatch，可输入 `/ftw taintlog 2` 后 `/reload`，复现一次后立即输入 `/ftw taintlog 0`。原生日志位于 `_forever_/Logs/taint.log`，详细日志不宜长期开启。

### v1.0.4 登录时的受限调用

延迟显示公会公告时直接使用已缓存的消息，移除登录后第 10 秒对 `GetGuildRosterMOTD` 的多余调用。复制聊天窗口在第一次复制时创建，避免登录阶段注册到全局窗口列表。

### v1.0.5 战斗记录与自定义分页

Forever 保留原生标签选中和焦点提示。即使战斗记录模块尚未加载，消息格式化和滚动提醒也会跳过保留的第二个聊天窗口。其他聊天窗口仍按原配置处理。配合 ForeverTaintWatch v1.0.3 的 `/ftw pages` 可查看切页顺序和肩键绑定。

### v1.0.6 手柄原生控件模式

在 Forever 启动时检测到手柄已启用，会交由客户端管理聊天标签、侧栏按钮、窗口边缘缩放、输入框样式及回车发送。Chatter 的长消息拆分也会暂停，原设置保留。频道缩写、姓名染色、链接提示等仍按原设置运行。

- `/chatter status` 显示当前原生控件模式。
- `/chatter native on` 强制开启，`/chatter native off` 恢复原模块，`/chatter native auto` 恢复自动检测。切换后执行 `/reload`。
- 验证时先进入聊天焦点，从综合按两次 RB 到队伍，再按两次 LB 回到综合。ForeverTaintWatch v1.0.4 可通过 `/ftw pages` 比较选择时和 0.3 秒后的窗口及肩键绑定。

### v1.0.7 修复对话框不显示与手柄 LB/RB 无法切页

- **修复冷启动手柄识别与输入框透明隐藏**：
  - `Chatter.lua` 新增检测 Forever 的 `InputDeviceInterfaceStyle` CVar，解决冷启动时 `GamePadEnable` 未写入 `Config.wtf` 导致原生控件模式误判关闭的问题。
  - 修复 `EditBox.lua` 在 11.x / 12.x / Forever 中因 `ChatEdit_SetLastActiveWindow` 在输入框显示后被调用而将活动输入框设为 `SetAlpha(0)`（完全透明看不见）的缺陷，并改用模块内部表存储拖拽/背景引用，避免向原生 `EditBox` 写入污染字段或清空其原生鼠标脚本。
- **彻底清除残留的聊天框与输入框污染源（恢复 RB/LB 标签切换）**：
  - `ChatFrameBorders.lua` 与 `CopyChat.lua` 的边框/按钮改挂在 `UIParent` 下并通过 `SecureHookScript` 同步显示隐藏，不再向 `ChatFrame1..10` 挂载子框体或修改 `ChatFrame` 层级，避免触发暴雪 `FrameControlsManager` 污染。
  - `PlayerNames.lua` 在 Forever 中停用会重写 `ChatFrame*EditBox` `OnTabPressed` 脚本并写入污染字段的 `AceTab-3.0`。
  - `ClickInvite.lua` 改用官方 `AddMessageEventFilter` + `SecureHook("SetItemRef")`，移除对全局 `ChatFrame_MessageEventHandler`、`ChatFrame_OnHyperlinkShow` 和 `AddMessage` 的 `RawHook`（同时修复 Alt 点击邀请选项拼写并支持中文触发词）。
  - `UrlCopy.lua` 改用 `SecureHook("SetItemRef")`，移除对 `ItemRefTooltip.SetHyperlink` 的 `RawHook`。
  - `StickyChannels.lua` 与 `ServerStorage.lua` 纳入原生控件保护；`DelayGMOTD.lua` 在 Forever 加载阶段不再无条件 `RawHook` `ChatFrame1.AddMessage`。
  - 原生手柄模式下默认暂停依赖 `RawHook(ChatFrame, "AddMessage", true)` 的消息改写模块（`ChannelNames` / `Timestamps` / `AltNames`），确保 `ChatFrame1` 及自定义分页与战斗记录一样保持零污染；可通过 `/chatter format on|off|auto` 单独切换（修改后 `/reload` 生效）。
- **扩展 `/chatter status` 诊断输出**：可一并检查 `GamePad` / `InputDeviceInterfaceStyle`、全局聊天函数、`ChatTypeInfo.SAY.sticky`、`ItemRefTooltip` 及各分页 `AddMessage` / `EditBox` / `Tab` 的安全状态。

### v1.3.0 独立宽屏配置中心、小地图快捷按钮与全模块配置可用性修复

- **新增零依赖小地图快捷按钮（`Minimap.lua`）**：
  - 在小地图边缘新增可自由拖动的圆形按钮 `ChatterMinimapButton`，自动记忆角度与显示状态（`showMinimapButton` / `minimapAngle`）。
  - 左键打开/关闭独立配置窗口，右键切换手柄语音输入栏（未启用语音时复制当前聊天框），Shift+右键输出污染与模式自检；支持 `/chatter minimap` 快捷显隐。
- **重构独立宽屏配置窗口（`Options.lua`）并解耦游戏原生设置**：
  - 移除将 AceConfig 树直接塞入暴雪游戏设置的 `AddToBlizOptions`，改为 `ESC → 选项 → 插件 → Chatter` 轻量快捷页（点击按钮自动关闭游戏设置并弹出独立窗口）。
  - 全新 `760×600` 独立配置中心 `ChatterConfigFrame`（原生 `ESC` 关闭、零 `AceGUI` / 零 `UIDropDownMenuTemplate` 依赖），左侧按「语音与快捷交互 / 外观与窗口布局 / 频道与消息增强 / 命令与聊天记录」分类展示全部模块及状态指示灯，受 Forever 保护模式暂停的模块明确标示原因并提供一键跳转「核心设置与总览」调整 `nativeGamepadChat` / `nativeMessageHooks` 与 Profile。
- **全量 30+ 模块配置逐一审查与修复**：
  - `ChannelColors`：修复 `%w` 仅匹配 ASCII 导致中文频道名无法匹配记忆颜色的问题，补充空频道名守卫。
  - `ChannelNames`：修复密语/战网密语回退标签互换与缺右括号的问题，为自定义函数编译增加 `pcall` 防报错保护。
  - `ChatFont`：修复未选自定义字体时误用 `LibSharedMedia` 默认英文字体及禁用时回退 `"Arial Narrow"` 导致中文方块的问题，补充字号默认值。
  - `ChatFrameBorders`：补全 `tileSize = 16` 默认值，修复首次打开平铺尺寸滑块为空的问题。
  - `Highlight`：修复中文无空格句子无法匹配关键词的问题（非 ASCII 词启用纯子串匹配）、修复子分组查重键错误与空音效路径播放报错。
  - `PlayerNames`：修复 `ColorName` 在 `NAME` 模式下无限递归崩溃的问题，修复「保存小队数据」配置键 `saveGroup`/`saveParty` 不一致的问题。
  - `Timestamps`：修复 `"%I:%M:S"` 拼写错误及清空自定义格式后 `SELECTED_FORMAT` 变 `nil` 的问题。
  - `AltNames`：修复 `DeleteAlt` 读取已清空键、公会备注分隔符未转义导致含 `[` / `(` 时正则崩溃以及动态职级选项空表访问问题。
  - `ChatScroll`：修复 `FloatingChatFrame_OnMouseScroll` 后置钩子叠加滚动导致设置 1 行实际滚 2 行的问题。
  - `ChatFading` / `Justify` / `AutoPopup` / `Telltarget` / `CopyChat` / `EditBox`：补齐 12.x 布尔参数、空引用守卫、跨服 `/tt` 密语目标格式化及模块说明。

### v1.2.0 升级为「按住 R3 说话松手上屏」离线语音方案并融入 Chatter 聊天窗口

- **贴合融入 Chatter 聊天框**：语音输入栏直接吸附在当前活动聊天窗口底部/顶部原生输入框位置（同宽、继承 Chatter 边框背景与字体、自动跟随当前聊天标签页默认频道），并在聊天框右下角（复制按钮左侧）新增麦克风快捷按钮与标签页右键菜单入口。
- **彻底根治跨次串词残留**：支持 `AnyDown / AnyUp` 按住 `R3` 说话联动；每次打开、按 `B` 关闭及再次按住 `R3` 重说时均强制隔离清空旧文本并带异步粘贴拦截保护，彻底杜绝上一句取消内容带入下一句。
- **配套零配置菜单栏离线语音应用 `ChatterVoice.app`**：详见 [`tools/ChatterVoice/README.md`](../../tools/ChatterVoice/README.md)，双击即驻留右上角菜单栏并支持一键开机自启，无需配置 macOS 系统听写与系统快捷键，内置魔兽世界专属热词与谐音纠错表（`hotwords.json`）。
