# 射击助手（ForeverWandX）v1.1.1

在《魔兽世界：无限》的原生手柄动作条上查看魔杖射击状态。适用于已装备魔杖、学会“射击”（技能 ID `5019`）的法师、术士和牧师。

| 动作条提示 | 含义与操作 |
| --- | --- |
| X 键显示“射击”图标 | 已选中存活的可攻击目标。单按 X 开始射击，战斗前也可以使用。 |
| 图标变红 | 目标超出魔杖射程。靠近后恢复原色，连射高亮也会恢复。无法判断射程时保留原色。 |
| 图标上出现冷却遮罩 | 查看技能冷却进度。 |
| 图标脉冲高亮 | 正在自动连射。再按一次 X 停止。 |
| 目标死亡、切换至友方或取消目标 | 恢复 X 键原有功能，可继续拾取或对话。 |

选中目标不会自动开火。助手仅在默认动作栏使用单独的 X 键（`PAD3`），保留 `LT+X`、`RT+X` 等组合键和载具等特殊动作栏的原有操作。

## 安装方式

将 `ForeverWandX` 文件夹复制（或软链接）到魔兽世界无限服客户端插件目录：

```text
<WoW安装目录>/_forever_/Interface/AddOns/ForeverWandX
```

确保目录内直接包含 `ForeverWandX.toc`、`Core.lua`、`Overlay.lua`、`Sound.lua`、`Options.lua` 和 `Minimap.lua`。升级后重新进入游戏。

## 配置与小地图按钮

输入 `/fwx` 或左键点击小地图上的射击图标打开设置。右键预览原生动作条 5 秒，Shift + 右键切换助手，左键拖动调整位置。隐藏按钮后输入 `/fwx minimap` 恢复。弹窗可拖动，按 Esc 关闭。设置按角色自动保存，恢复全部默认需要确认。

- **基础设置**可关闭脱战射击，让 X 键在非战斗时保留原功能。战斗中修改助手总开关或脱战射击时，按键绑定将在脱战后更新。
- **图标外观**可调整大小、透明度、横纵偏移和深色背景。模拟预览无需装备魔杖。原生动作条预览仅在脱战且 X 键可见时可用，不会触发射击。
- **连射与冷却**默认开启“超出射程时图标变红”，仅改变显示，保留 X 键操作。提供呼吸、常亮、关闭三种模式和五种预设颜色。可调节强度、呼吸时长、冷却遮罩、数字和边缘。冷却信息不代表下一发魔杖的时间。
- **射击音效**默认保留发射声。取消勾选“魔杖射击音效”即可静音，再次勾选恢复。开始和停止连射的提示音彼此独立，默认关闭。

静音使用 `MuteSoundFile` 和 `UnmuteSoundFile` 管理 [WoW 文件清单](https://github.com/wowdev/wow-listfile) 中的 8 个 `shootwandlaunch*.ogg` 文件。助手开启期间持续生效，其他玩家使用相同文件时也会静音。命中声和全局音量不变。关闭助手或退出角色时解除本插件设置的静音，避免让多个插件同时管理这些文件。客户端不支持相关接口时会禁用该开关。

## 斜杠命令

| 命令 | 说明 |
| :--- | :--- |
| `/fwx` 或 `/fwx config` | 打开或关闭设置 |
| `/fwx sound` | 切换魔杖发射声 |
| `/fwx minimap` | 显示或隐藏小地图按钮 |
| `/fwx reset` | 确认后恢复当前角色全部默认设置 |
| `/fwx help` | 查看命令 |
| `/fwx status` | 先查看射击状态和操作提示，再查看详细诊断（职业、手柄、魔杖、驱动器状态、原生 X 按钮检测） |
| `/fwx toggle` | 开启 / 关闭插件功能 |
| `/fwx icon` | 开启 / 关闭原生 X 键的“射击”图标覆盖 |
| `/fwx preview` | 脱战状态下预览 5 秒圆形“射击”图标及高亮效果（用于检查与 `X` 角标的贴合度） |
| `/fwx debug` | 开启 / 关闭聊天框调试日志 |

## 进游戏验证步骤

1. 登录法/术/牧角色并装备魔杖，开启暴雪原生手柄模式。
2. 输入 `/fwx status` 确认助手提示选择目标，并找到原生 X 键按钮。
3. 脱战时输入 `/fwx preview`，确认圆形“射击”图标完整盖住原底图且右上角 `X` 角标清晰浮在上方。
4. 选中一只野怪测试：
   - 脱战选中野怪瞬间，X 键图标自动切换为“射击”，直接按 X 即可魔杖射击开怪（图标高亮闪烁），再按一次 X 关闭射击；
   - 野怪死亡或取消目标后，图标立即恢复原样，按 X 键可直接拾取尸体或与 NPC 对话。


5. 取消勾选魔杖射击音效，连射时检查发射声、命中声和环境音。输入 `/reload` 检查静音与小地图位置，重新勾选后确认发射声恢复。
6. 关闭脱战射击，检查非战斗时 X 键、战斗中 X 键及 LT/RT 组合键。战斗中切换总开关，确认脱战后更新绑定。

7. 选中同一个远处敌人，走进射程再退出，确认图标从红色恢复原色再变红。关闭射程提醒后应立即恢复原色。

## CurseForge 发布信息

### 基础字段

- **Logo**：`logo.png`（`512 × 512` PNG，在网页后台单独上传）
- **Main Category**：`Action Bars`
- **Additional Categories**：`Combat`、`Mage`、`Warlock`、`Priest`

### Summary

- **English（推荐）** — Press X to start or stop wand shooting in WoW: Forever. See range warnings and cooldowns on the native GamePad bar, and mute wand launch sounds.
- **中文** — 《魔兽世界：无限》原生手柄魔杖助手。单按 X 开始或停止连射，超出射程时图标变红。支持冷却显示、连射高亮和魔杖发射声静音。
- **双语精简版** — WoW: Forever GamePad wand shooting with X, range alerts and optional mute | 无限服手柄魔杖助手，X 键连射、射程提醒、发射声静音。

### Description（可直接复制粘贴）

````markdown
# ForeverWandX — Wand Shooting Assistant

**Press X once to start shooting and again to stop.** ForeverWandX puts Shoot on the native GamePad bar in **WoW: Forever** so you can see when a target is out of range and whether your wand is firing.

## Getting started

Play a **Mage, Warlock or Priest**, equip a wand, learn **Shoot** and enable Blizzard’s native GamePad mode.

Select a living enemy you can attack. Shoot appears on X on the default bar. Selecting a target never fires a shot. When the target dies, becomes friendly or is cleared, X returns to its usual action for looting or interacting. **LT+X, RT+X and vehicle controls** keep their original actions.

By default, you can open a fight with X. To keep X available for interaction outside combat, turn off out-of-combat shooting in settings. Binding changes made in combat take effect after combat ends.

## Reading the X button

- **Red icon** — The target is out of range. The icon returns to its usual color when you move back into range. If the game cannot determine range, the icon stays its usual color.
- **Pulsing highlight** — Auto-repeat is active. The red range warning takes priority over the glow.
- **Cooldown swipe** — Shows the spell cooldown. It does not predict the next wand shot.

## Customize your controls and feedback

Type `/fwx` or left-click the **minimap button**. Settings are saved per character.

- Preview icon size, opacity and position. Choose a pulsing or steady glow, change its color and intensity, or turn it off.
- Toggle the range warning, cooldown swipe, numbers and edge independently.
- **Prefer quieter fights?** Wand launch sounds are on by default. Use `/fwx sound` to mute or restore them. This also affects other players using the same sound files. Impact sounds and overall volume stay unchanged. Optional start and stop cues are separate.
- Right-click the minimap button for a five-second preview out of combat. Shift + right-click toggles the assistant. Drag to reposition the button.

---

# ForeverWandX 射击助手

**单按 X 开始魔杖连射，再按一次停止。** 在《魔兽世界：无限》的原生手柄动作条上，看一眼 X 键就能看到射程提醒、技能冷却和连射状态。

## 开始使用

适用于**法师、术士和牧师**。装备魔杖、学会“射击”并开启暴雪原生手柄模式后，选中存活且可攻击的敌人，默认动作栏的 X 键就会显示“射击”。

选中目标不会自动开火。目标死亡、变为友方或取消选中后，X 键恢复原有功能，可以直接拾取或对话。**LT+X、RT+X 和载具操作**保持不变。

默认可以按 X 开怪。如果想在脱战时保留 X 键交互，打开“基础设置”，取消勾选“允许脱战射击”。战斗中修改按键相关设置会在脱战后生效。

## 看懂 X 键提示

- **图标变红**表示目标超出射程。靠近后图标恢复原色。游戏无法判断射程时，图标也会保持原色。
- **呼吸高亮**表示正在连射。超出射程时，红色提醒会暂时取代高亮。
- **冷却遮罩**显示技能冷却进度，无法据此判断下一发魔杖的射击时间。

## 个性化设置

输入 `/fwx` 或左键点击**小地图按钮**打开设置。每个角色的设置都会单独保存。

- 实时预览图标大小、透明度和位置。连射高亮可选呼吸、常亮或关闭，也可调整颜色和强度。
- 射程提醒、冷却遮罩、冷却数字和边缘均可独立开关。
- **想安静地练级？** 魔杖发射声默认开启，输入 `/fwx sound` 即可静音或恢复。静音也会影响使用相同音效的其他玩家，命中声和全局音量保持不变。开始和停止连射的提示音可单独开启。
- 右键点击小地图按钮可在脱战时预览 5 秒，Shift + 右键切换助手，左键拖动调整位置。

## Commands / 常用命令

| Command | English | 中文 |
| --- | --- | --- |
| `/fwx` / `/fwx config` | Open or close settings | 打开或关闭设置 |
| `/fwx sound` | Toggle wand launch sounds | 切换魔杖发射声 |
| `/fwx preview` | Preview on the action bar for 5 seconds out of combat | 脱战时在动作条预览 5 秒 |
| `/fwx minimap` | Show or hide the minimap button | 显示或隐藏小地图按钮 |
| `/fwx status` | Check requirements and binding status | 检查使用条件和按键绑定 |
| `/fwx toggle` | Enable or disable the assistant | 开启或关闭助手 |
| `/fwx icon` | Toggle the Shoot icon | 显示或隐藏射击图标 |
| `/fwx reset` | Reset this character’s settings after confirmation | 确认后恢复当前角色的默认设置 |
| `/fwx debug` | Toggle debug logging | 切换调试日志 |
| `/fwx help` | List commands | 查看全部命令 |
````
