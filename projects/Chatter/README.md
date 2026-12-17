# Chatter（无限服 Forever 完整复活版）

**版本：`v1.0.0`**（基于原版 Chatter `1.7.5` 适配 **《魔兽世界：无限》World of Warcraft: Forever，Interface `16001` / 12.x 内核**）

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

---

## 安装方式

将 `Chatter` 文件夹复制或软链接到无限服插件目录：

```text
<WoW安装目录>/_forever_/Interface/AddOns/Chatter
```

---

## 使用方法

- 打开配置窗口：聊天框输入 `/chatter`，或在聊天标签页右键点击 **Chatter Settings**，或前往 `ESC → 选项 → 插件 → Chatter`。
- 常用斜杠命令：
  - `/chatter`：打开 Chatter 模块与设置界面
  - `/tt <内容>`：密语当前目标
  - `/gr <内容>`：自动发送到当前队伍/团队/副本频道

---

## Forever（16001 / 12.x）复活修复记录

1. **TOC 与环境识别**：更新 `Interface` 为 `16001`；移除会篡改全局 `FCF_StartAlertFlash` 导致 Taint 的过期库 `LibChatAnims`；扩展 `Chatter.IsRetail()` 以识别 Forever 客户端。
2. **内置库 12.x 兼容**：修复 `LibDialog-1.0` 对话框缺失 `BackdropTemplate`；为 `AceGUIWidget-DropDown` 添加无 `UIDropDownMenuTemplate` 时的纯 Lua 兜底；修复 `AceGUIContainer-BlizOptionsGroup` 空父框体引用。
3. **12.x 机密值（Secret Values）保护**：新增 `Chatter.IsSecretValue`，为 `Timestamps`、`ChannelNames`、`PlayerNames`、`AltNames`、`ClickInvite`、`DelayGMOTD`、`UrlCopy`、`Highlight`、`CopyChat`、`LinkHover` 全部加上机密值守卫，防止战斗/副本中触发 Lua 报错。
4. **11.0+ 原生菜单系统迁移**：`Chatter.lua` 聊天标签右键菜单与 `AltNames.lua` 玩家右键「设置大号」菜单全面迁移至 `Menu.ModifyMenu`，移除对已废弃 `UIDropDownMenu_AddButton` 与 `UnitPopupButtons` / `UnitPopupMenus` 的直接依赖。
5. **Backdrop 与旧社交/聊天 API 修复**：修复 `ChatFrameBorders.xml` 废弃 `<Backdrop>` 节点与 `EditBox.lua` 缺少 `BackdropTemplate`；修复 `PlayerNames.lua` 的 `C_FriendList.GetFriendInfoByIndex` / `GetWhoInfo` table 返回值解析；修复 `CopyChat.lua` 坏掉的 `gsub` 正则并改用 `GetMessageInfo`；统一封装 `C_ChatInfo.SendChatMessage` 与 `ChatFrameUtil.AddMessageEventFilter`。
