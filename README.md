# ForeverWandX

适用于 **《魔兽世界：无限》（World of Warcraft: Forever，Interface `16001`）** 暴雪原生手柄模式的轻量级 UI 插件。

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
# wowui
