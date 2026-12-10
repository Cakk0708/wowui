---
description: Blizzard WoW addon safety constraints for Combat Lockdown, Restricted Environment, 12.x/Forever Secret Values, SecureActionButton, and zero-taint UI overlays.
---

# WoW Addon Development Rules (Blizzard Conventions)

All World of Warcraft addons in this workspace (especially targeting **WoW: Forever / Interface `16001`** on the modern 12.x client architecture) MUST obey these Blizzard security and API rules.

## 1. Combat Lockdown & Restricted Environment

- **NEVER** call protected functions (`SetBinding*`, `SetOverrideBinding*`, `ClearOverrideBindings`, `PickupSpell`, `PlaceAction`, `RegisterStateDriver`, `UnregisterStateDriver`, or `SetAttribute` / `Show` / `Hide` on secure frames) inside `PLAYER_REGEN_DISABLED` or whenever `InCombatLockdown()` is `true`.
- **Dynamic combat-state switching MUST use `SecureHandlerStateTemplate` + `RegisterStateDriver`**:
  - Pre-register the state driver out of combat.
  - Perform dynamic binding changes inside `_onstate-*` restricted snippets via `self:SetBindingClick(isPriority, key, globalButtonName, mouseButton)` and `self:ClearBindings()`.
  - Inside restricted snippets, never reference external Lua closures or standard global APIs; pass configuration via `self:GetAttribute(...)`.
- **Use explicit string state values (`"on"` / `"off"`)** in `RegisterStateDriver` macro conditionals rather than numeric `1` / `0`, avoiding number-vs-string comparison mismatches inside `_onstate-*`.
- **Defer out-of-combat updates**: Whenever an event (equipment change, spell change, gamepad toggle, `/reload` in combat) requests a protected update during `InCombatLockdown()`, set a `pendingRefresh` flag and flush it on `PLAYER_REGEN_ENABLED`.

## 2. Modern 12.x / Forever API & Secret Values Safety

- Prefer modern `C_*` namespaces (`C_Spell.GetSpellName`, `C_Spell.GetSpellTexture`, `C_Spell.GetSpellCooldown`, `C_SpellBook.IsSpellKnown`, `C_Item.GetItemInfoInstant`, `C_GamePad.IsEnabled`), with safe fallbacks to legacy globals where appropriate.
- **Guard against Secret Values**: In 12.x / Forever combat instances, spell cooldowns and combat telemetry can return opaque `secret value` objects that throw `attempt to compare a secret value` on `>` / `<` / `==` or arithmetic.
  - Always wrap combat cooldown/value reads in `pcall`.
  - Check `if issecretvalue and (issecretvalue(a) or issecretvalue(b))` before comparing; when secret, pass values directly to Blizzard native widgets (e.g., `cooldown:SetCooldown(startTime, duration)`) without inspecting them in Lua.
- **Never hardcode localized spell or item-type strings**:
  - Identify spells by Spell ID (e.g., Wand Shoot = `5019`, Auto Attack = `6603`).
  - Identify equipment types by `GetItemInfoInstant` `classID` / `subClassID` against `Enum.ItemClass` / `Enum.ItemWeaponSubclass` (e.g., Weapon `2`, Wand `19`).

## 3. Secure Action Buttons & Keybinding Hygiene

- Always call `button:RegisterForClicks("AnyDown", "AnyUp")` on `SecureActionButtonTemplate` buttons. Blizzard's modern `SecureActionButton_OnClick` matches `ActionButtonUseKeyDown` automatically, ensuring exactly one trigger per press (critical for toggle spells like Wand Shoot).
- Always give `SecureActionButtonTemplate` buttons targeted by `SetBindingClick` a unique global frame name.
- Include `nooverridebar,novehicleui,nopossessbar` in combat state driver conditionals so overridden/vehicle action bars are never blocked.

## 4. Zero-Taint UI Integration

- **Never** mutate attributes, overwrite scripts, or attach protected child frames directly to Blizzard's secure action buttons.
- Build visual-only overlays as plain non-secure `Frame`s parented to `UIParent` with `EnableMouse(false)`.
- Anchor via `SetAllPoints` and mirror visibility safely via `HookScript("OnShow", ...)` / `HookScript("OnHide", ...)` (hook each button instance at most once).
