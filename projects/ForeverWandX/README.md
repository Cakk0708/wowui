# ForeverWandX

适用于 **《魔兽世界：无限》（World of Warcraft: Forever，Interface `16001`）** 暴雪原生手柄模式的轻量级 UI 插件。

## CurseForge 发布信息

### 基础字段

- **Logo**：`logo.png`（`512 × 512` PNG，在网页后台单独上传）
- **Main Category**：`Action Bars`
- **Additional Categories**：`Combat`、`Mage`、`Warlock`、`Priest`

### Summary

- **English（推荐）**：
  > Dynamically binds Xbox X (PAD3) to Wand Shoot for Mage, Warlock & Priest in WoW: Forever native GamePad mode when targeting living enemies, with a seamless native UI icon overlay.
- **中文**：
  > 适用于《魔兽世界：无限》暴雪原生手柄模式：法师、术士、牧师选中存活的可攻击目标时，自动将 Xbox X 键（PAD3）切换为魔杖“射击”并无缝融合原生圆形图标；无目标、目标死亡或选中友方时自动还原默认交互键。
- **双语精简版**：
  > Binds Xbox X (PAD3) to Wand Shoot on living enemies for Mage/Warlock/Priest in WoW: Forever native GamePad mode, restoring interact otherwise. | 无限服原生手柄法/术/牧 X 键智能魔杖射击插件

### Description（可直接复制粘贴）

````markdown
# ForeverWandX

A lightweight, zero-taint UI addon for **World of Warcraft: Forever** (`Interface 16001`) designed specifically for **Blizzard's native GamePad mode**.

When playing a **Mage**, **Warlock**, or **Priest** with a wand equipped, targeting a living attackable enemy automatically switches your **Xbox `X` button (`PAD3`)** to **Wand Shoot** — and seamlessly restores the default Interact / Loot button the moment your target dies, turns friendly, or is cleared.

---

## Features

- **Class-Specific**: Automatically activates only for **Mage**, **Warlock**, and **Priest** when native GamePad mode is enabled, a wand is equipped, and **Shoot** (Spell ID `5019`) is learned.
- **Smart Context-Aware `X` Button (`PAD3`)**:
  - Powered by Blizzard's restricted secure environment (`SecureHandlerStateTemplate` + `RegisterStateDriver`) using `[harm,nodead,nooverridebar,novehicleui,nopossessbar]`.
  - **Targeting a living enemy (in or out of combat)**: Press `X` (`PAD3`) to start Wand Shoot; press `X` again to stop. Modifier combos like `LT+X` and `RT+X` remain completely untouched.
  - **No target, dead target (lootable corpse), or friendly NPC**: Automatically clears the override so `X` works as Blizzard's default Interact / Loot / Talk button.
- **Seamless Native GamePad UI Overlay**:
  - Anchors directly to the native GamePad `X` action button and reuses Blizzard's `.CircleMask`, cleanly layered beneath the `X` keybind badge.
  - Displays the circular **Shoot** icon when targeting a valid enemy with a pulse highlight while auto-shooting, then hides automatically when returning to default interact mode.
- **Combat-Safe & Zero Taint**: All protected changes are deferred outside combat lockdown.

---

## Slash Commands

| Command | Description |
| :--- | :--- |
| `/fwx` or `/fwx status` | Print full diagnostic status (class, GamePad, wand, state driver, native button detection) |
| `/fwx toggle` | Enable or disable the addon |
| `/fwx icon` | Toggle the circular Shoot icon overlay on the native `X` button |
| `/fwx preview` | Preview the Shoot icon and highlight for 5 seconds out of combat |
| `/fwx debug` | Toggle debug chat logging |

---

## Requirements

- **World of Warcraft: Forever** (`Interface 16001`)
- Blizzard **native GamePad mode** enabled
- **Mage**, **Warlock**, or **Priest** with a **Wand** equipped

---

## 中文简介

适用于 **《魔兽世界：无限》（Interface `16001`）** 暴雪原生手柄模式的轻量级插件：

- **适用职业**：法师、术士、牧师（开启原生手柄模式且装备魔杖时自动生效）。
- **智能切换 Xbox `X` 键（`PAD3`）**：选中存活的可攻击目标（脱战开怪与战斗中均适用）时，单按 `X` 键自动释放/关闭魔杖 **“射击”**，不影响 `LT+X`、`RT+X` 等组合键；无目标、目标死亡（可拾取）或选中友方 NPC 时，自动无损还原为默认交互/拾取/对话按键。
- **原生圆形图标无缝融合**：选中可攻击目标时在原生手柄 `X` 键上显示圆形“射击”图标并附带自动射击脉冲高亮，`X` 角标清晰浮在上方；切离目标后自动还原。
- **常用命令**：`/fwx`（查看状态）、`/fwx toggle`（开关插件）、`/fwx icon`（开关图标覆盖）、`/fwx preview`（脱战预览 5 秒）。
````

---

## 功能特性

- **职业限定**：仅对 **法师（Mage）**、**术士（Warlock）**、**牧师（Priest）** 生效。
- **选中可攻击目标时接管 Xbox X 键（`PAD3`）**：
  - 使用暴雪受限安全环境（`SecureHandlerStateTemplate` + `RegisterStateDriver`）响应 `[harm,nodead,nooverridebar,novehicleui,nopossessbar]`。
  - **选中存活的可攻击目标（红名/黄名怪，脱战开怪与战斗中均适用）**：单独按下 Xbox `X` 键（`PAD3`）自动切换为魔杖技能 **“射击”（Spell ID `5019`）**，再次按下关闭射击；不影响 `LT+X` / `RT+X` 等组合技能。
  - **无目标、目标死亡（尸体可拾取）或选中友方 NPC 时**：自动清空覆盖绑定，无损还原为暴雪原生默认 `X` 键（交互 / 拾取 / 对话 / 制造）。
- **原生 UI 圆形图标无缝融合**：
  - 锚定至原生手柄按钮 `GamepadMainActionBarFramePageUnitTopCenteredAnchorTopBarActionButton5`，层级精准夹在原生底图（`<6>`）与 `X` 键位角标容器（`<500>`）之间，复用 `.CircleMask` 圆形遮罩。
  - 选中可攻击目标时自动显示圆形“射击”图标，开启自动射击时触发脉冲高亮提示，目标死亡或切离时自动隐藏还原原生图标。
- **智能安全检查**：仅在开启原生手柄模式且远程栏已装备魔杖并学会“射击”时激活；所有受保护改动均在脱战执行，零 Taint。

## 安装方式

将 `ForeverWandX` 文件夹复制（或软链接）到魔兽世界无限服客户端插件目录：

```text
<WoW安装目录>/_forever_/Interface/AddOns/ForeverWandX
```

确保目录内直接包含 `ForeverWandX.toc`、`Core.lua`、`Overlay.lua`。

## 斜杠命令

| 命令 | 说明 |
| :--- | :--- |
| `/fwx` 或 `/fwx status` | 查看完整状态诊断（职业、手柄、魔杖、驱动器状态、原生 X 按钮检测） |
| `/fwx toggle` | 开启 / 关闭插件功能 |
| `/fwx icon` | 开启 / 关闭原生 X 键的“射击”图标覆盖 |
| `/fwx preview` | 脱战状态下预览 5 秒圆形“射击”图标及高亮效果（用于检查与 `X` 角标的贴合度） |
| `/fwx debug` | 开启 / 关闭聊天框调试日志 |

## 进游戏验证步骤

1. 登录法/术/牧角色并装备魔杖，开启暴雪原生手柄模式。
2. 输入 `/fwx` 确认各项状态均为“就绪”且已找到原生 X 键按钮。
3. 脱战时输入 `/fwx preview`，确认圆形“射击”图标完整盖住原底图且右上角 `X` 角标清晰浮在上方。
4. 选中一只野怪测试：
   - 脱战选中野怪瞬间，X 键图标自动切换为“射击”，直接按 X 即可魔杖射击开怪（图标高亮闪烁），再按一次 X 关闭射击；
   - 野怪死亡或取消目标后，图标立即恢复原样，按 X 键可直接拾取尸体或与 NPC 对话。
