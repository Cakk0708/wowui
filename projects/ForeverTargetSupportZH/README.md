# ForeverTargetSupportLocale v1.1.0

为《魔兽世界：无限》（World of Warcraft: Forever，Interface `16001`）第三方插件 **Forever Target Support**（v1.8.8）提供无侵入式中文语言扩展与界面语言切换能力。

## 功能特性

- **无侵入式扩展**：不修改 `ForeverTargetSupport` 原版任何文件，原插件升级覆盖后依然生效，同时完整保留其 3D 实时预览、配置档、配色预设、受击计数拖动与导入导出等全部原生功能。
- **默认自动识别语言**：
  - 默认模式为 **自动识别（`auto`）**；
  - 当检测到中文客户端（`zhCN` / `zhTW`）时自动切换为简体中文界面，其它语言客户端自动保持原版英文；
  - 支持随时手动切换为 **自动识别 / 简体中文 / English**，**立即生效，无需 `/reload`**。
- **全界面实时汉化**：
  - 主设置窗口（`箭头设置` / `更多功能` 两页全部选项、配置档下拉框、滑条动态数值、配色提示、说明图标气泡、通用只读提示、战斗锁定遮罩）；
  - 3D 实时预览窗口（标题、测试野猪名牌、动态预览说明）；
  - 导入 / 导出配置弹窗（标题、提示语、按钮、导入成功/错误状态，不改动配置字符串本身）；
  - 敌方姓名板关闭提醒弹窗；
  - 受击敌人计数器（自动切换中文字体避免乱码方框，并实时重算框体宽度）；
  - 目标箭头任务进度与距离修复：自动修复原插件箭头上方任务进度文本（`qtext`）因硬编码 `FRIZQT__.TTF` 导致中文显示为方框 `□□□□` 的问题（中文客户端下即使界面切回英文仍保持中文字体），同时在中文模式下将箭头左侧距离单位 `yd` 汉化为 `码`；
  - 小地图按钮提示、友方箭头标记按钮提示、系统按键绑定名称。
- **多入口语言切换**：
  - 在 `Forever Target Support` 设置窗口右上角直接嵌入**语言下拉切换器**；
  - 在系统 `ESC -> 选项 -> 插件 -> ForeverTargetSupport 语言` 中提供图形化语言配置与一键打开设置入口；
  - 支持斜杠命令快捷切换。

## 安装方式

1. 确认已安装并启用原版插件 `ForeverTargetSupport`。
2. 将 `ForeverTargetSupportLocale` 目录复制到（或通过仓库根目录 `./ln.sh` 软链接到）：

```text
<WoW安装目录>/_forever_/Interface/AddOns/ForeverTargetSupportLocale
```

3. 确保目录内直接包含 `ForeverTargetSupportLocale.toc`、`Locale.lua`、`Core.lua`、`UI.lua`。
4. 进入游戏后，中文客户端默认自动切换为简体中文界面；点击原插件小地图按钮或输入 `/fts` 即可看到中文设置窗口与右上角语言切换下拉框。

## 斜杠命令

| 命令 | 说明 |
| :--- | :--- |
| `/ftsl`（兼容 `/ftscn`、`/ftslang`） | 打开 `Forever Target Support` 设置窗口 |
| `/ftsl auto` | 切换为自动识别客户端语言（默认） |
| `/ftsl zh`（兼容 `cn` / `zhcn`） | 强制切换为简体中文 |
| `/ftsl en`（兼容 `enus`） | 强制切换为原版 English |
| `/ftsl status` | 查看客户端语言、当前模式、生效语言、已挂接框体与已修复箭头数量 |
| `/ftsl help` | 查看帮助信息 |
| `/fts lang <auto\|zh\|en>` | 通过原插件命令前缀快捷切换语言 |

## 兼容性与验证

- 接口版本：`16001`（World of Warcraft: Forever），已完整核对 `Forever Target Support v1.8.8` 全部界面文案。
- 零外部依赖，不修改暴雪受保护框体或聊天框体，无 UI 污染风险。
- 如需离线运行测试脚本，可在插件目录下执行：

```bash
lua tests/locale.lua
```
