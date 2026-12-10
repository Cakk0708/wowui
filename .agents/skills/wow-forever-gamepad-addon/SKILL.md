---
name: wow-forever-gamepad-addon
description: >-
  Guides the design, implementation, and verification of World of Warcraft: Forever
  (Interface 16001) UI addons targeting Blizzard's native GamePad mode. Use this skill
  when creating or modifying Forever addons, remapping controller keys (PAD1-PAD4)
  dynamically in/out of combat, or overlaying custom icons onto Blizzard's native
  Gamepad Action Bar without taint.
---

# WoW: Forever Native GamePad Addon Development

Use this skill when building or extending UI addons for **World of Warcraft: Forever** (`Interface: 16001`) using Blizzard's built-in GamePad mode.

## 1. Project & TOC Structure

- Place each addon in a directory whose name **exactly matches** its `.toc` filename:
  `<AddonName>/<AddonName>.toc`.
- Declare `## Interface: 16001` for WoW: Forever (1.60.x).
- Split core secure/binding logic (`Core.lua`) from non-secure visual overlays (`Overlay.lua`) to keep taint boundaries clear.

## 2. Dual-Track GamePad Architecture

Use two decoupled layers so controller input works even if the player switches from keyboard/mouse to gamepad mid-combat:

1. **Keybinding Track (Secure / Combat-Safe)**:
   - Register the `SecureHandlerStateTemplate` combat state driver whenever `C_GamePad.IsEnabled()` (or `GetCVarBool("GamePadEnable")`) is `true` and class/equipment prerequisites are met—do **not** unregister on temporary keyboard focus changes, because raw `PAD*` keys do not collide with keyboard input.
   - Use `[combat,nooverridebar,novehicleui,nopossessbar] on; off` so unmodified `PAD*` keys are overridden only during standard combat and automatically restored on combat exit.
   - `self:SetBindingClick(true, "PAD3", ...)` overrides only unmodified `PAD3`; trigger chords (`LT+X`, `RT+X`, `LT+RT+X`) remain untouched.

2. **Visual Overlay Track (Non-Secure / Zero-Taint)**:
   - Parent the overlay to `UIParent` with `EnableMouse(false)`.
   - Re-attempt anchoring on `PLAYER_ENTERING_WORLD`, `GAME_PAD_ACTIVE_CHANGED`, and `PLAYER_REGEN_DISABLED` because Blizzard's native gamepad frames may initialize lazily.
   - Mirror native button visibility via `HookScript("OnShow" / "OnHide")` and hide automatically whenever the native button is hidden, out of combat, or in a vehicle/override bar.

For exact Blizzard native GamePad frame names, strata/level sandwich layering, mask reuse, and button mappings, read [Native GamePad UI Reference](./references/native-gamepad-ui.md).

## 3. Built-In Verification Commands

Every addon should expose a lightweight slash command (e.g., `/fwx`) with:

- `status`: Print enabled state, class match, `C_GamePad.IsEnabled()`, equipment/spell readiness, driver status, and whether the target native GamePad button was located (with its `FrameStrata` and `FrameLevel`).
- `preview`: Display the visual overlay for ~5 seconds out of combat so layering (base icon vs. keycap badge) can be verified in town without pulling mobs.
- `toggle` / `icon` / `debug`: Runtime toggles for quick troubleshooting.

## 4. Verification Checklist

Before finishing changes, verify:

1. No protected API is reachable while `InCombatLockdown()` is `true` (all guarded by `pendingRefresh` + `PLAYER_REGEN_ENABLED`).
2. `_onstate-*` snippets use string states (`"on"` / `"off"`) and reference only `self:GetAttribute(...)` and restricted methods.
3. All combat cooldown/telemetry reads are wrapped in `pcall` and handle `issecretvalue`.
4. `SecureActionButtonTemplate` registers `"AnyDown", "AnyUp"` to match `ActionButtonUseKeyDown` and prevent double-triggering toggle spells.
5. Overlay frame level sits strictly between the native button base level and its `.TextOverlayContainer` level so native keycap badges stay visible on top.
