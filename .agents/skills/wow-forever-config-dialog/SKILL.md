---
name: wow-forever-config-dialog
description: >-
  Guides the creation of zero-dependency, standalone interactive configuration
  dialogs (Options.lua) for World of Warcraft: Forever (Interface 16001) and
  12.x addons. Use this skill when adding a visual settings window, wide CJK-friendly
  checkbox/slider/scroll-list layouts, or Blizzard ESC->Options->AddOns shortcuts
  without relying on AceGUI or deprecated XML templates.
---

# WoW: Forever Interactive Config Dialog (`Options.lua`)

Use this skill when building a standalone interactive settings popup for a WoW: Forever (`Interface: 16001`) / 12.x addon without external UI libraries.

## 1. Frame Architecture & Sizing Baseline

- Create the dialog lazily on first open (`CreateConfigWindow()`) and parent it to `UIParent` with `"BackdropTemplate"`:
  - **Recommended size for Chinese/CJK labels**: `700 x 610` (avoid narrow `500px` frames where 2-column Chinese labels or status badges clip).
  - Set `FrameStrata("DIALOG")`, `SetClampedToScreen(true)`, `SetMovable(true)`, `EnableMouse(true)`, and `RegisterForDrag("LeftButton")`.
  - Register its unique global name in `UISpecialFrames` (`table.insert(UISpecialFrames, "<AddonName>ConfigFrame")`) so pressing `ESC` closes it natively.
  - Use guaranteed-available backdrop textures:
    - `bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"`
    - `edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border"`
- Load `Options.lua` **after** `Core.lua` and `UI.lua` in the `.toc` file.

## 2. 12.x / Forever (`16001`) Template-Safe Widgets

Never use deprecated legacy templates such as `OptionsSliderTemplate` (broken/removed in modern retail/12.x). Build reusable factories instead:

- **Checkbox**: `UICheckButtonTemplate` (`24x24`) + `GameFontHighlightSmall` label anchored `LEFT -> RIGHT, 4, 0`.
- **Slider**: Plain `Slider` with `"BackdropTemplate"` (`UI-SliderBar-Background` / `UI-SliderBar-Border` / `UI-SliderBar-Button-Horizontal`) wrapped in a holder frame with title + live numeric value text and a `:SetValueSilent(val)` guard (`slider._updating`) to prevent feedback loops during refresh.
- **Action Button**: `UIPanelButtonTemplate` (`height = 24` for toolbar buttons, `26` for primary footer buttons).
- **Text Input**: `InputBoxTemplate` with `SetAutoFocus(false)`, placeholder `FontString` toggled in `OnTextChanged`, `OnEnterPressed` submit, and `OnEscapePressed` `ClearFocus()`.
- **Scrollable List**: `BackdropTemplate` container + `UIPanelScrollFrameTemplate` (`BOTTOMRIGHT -28, 6` to reserve scrollbar room) + pooled row frames (`GetOrCreateRow`) so refreshing never leaks frames.

For exact copy-paste widget factories, 700px grid coordinates, and row pooling patterns, read [Dialog Widget & Layout Reference](./references/dialog-widgets.md).

## 3. Layout Proportions (700px Wide Grid)

Keep visual hierarchy crisp using section headers with a 1px accent divider line:

1. **Settings Grid (2 Columns)**: Left column `x = 20`, right column `x = 365`, vertical row pitch `26px`.
2. **Appearance Sliders & Action Row**: Two side-by-side `315px` sliders (`x = 20` and `x = 365`), followed by 4 evenly distributed `158px` buttons (`10px` spacing, total `662px`).
3. **Interactive List Section**: Full-width input bar (`416px` input + `116px` primary button + `110px` refresh button) above a dark inset scroll box (`~628px` content width, `310px` item name column).
4. **Status Footer & Primary Actions**: Single-line live status summary above right-aligned primary action + `Close` buttons.

## 4. State Sync, Combat Safety & Entry Points

- Expose `NS.ToggleConfigWindow()` and `NS.RefreshConfigWindow(statusOverride)` on the addon namespace.
- Wire bare slash command (`/addon` or `/addon config`) to `NS.ToggleConfigWindow()`, keeping `/addon help` for CLI help.
- Refresh the dialog automatically in `OnShow` and after any slash command mutates `NS.db`.
- Guard any protected or Blizzard-settings mutation button with `InCombatLockdown()` and surface a clear status message in the footer instead of failing silently.
- Register a lightweight shortcut canvas in Blizzard's `ESC -> Options -> AddOns` panel on `PLAYER_LOGIN` using `pcall(Settings.RegisterCanvasLayoutCategory, ...)` that hides `SettingsPanel` and calls `NS.ToggleConfigWindow()`.

## 5. Verification Checklist

Before finishing a config dialog:

1. No deprecated templates (`OptionsSliderTemplate`, `InterfaceOptions_AddCategory`) are called unguarded.
2. Global frame name is unique and inserted into `UISpecialFrames` for `ESC` close.
3. All sliders implement `_updating` silent-set guards so `RefreshConfigWindow()` never re-triggers save/layout callbacks.
4. Scrollable list rows are pooled/reused and hidden past `#displayItems` on refresh.
5. Every Lua file passes balanced block/bracket verification (`function/if/for/while` == `end`, `()`, `{}`, `[]`).
