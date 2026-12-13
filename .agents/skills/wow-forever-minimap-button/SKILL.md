---
name: wow-forever-minimap-button
description: >-
  Guides the creation of a zero-dependency, draggable circular Minimap
  quick-access button for World of Warcraft: Forever (Interface 16001) and 12.x
  addons. Use this skill when adding a minimap icon to toggle an addon's config
  dialog, preview/lock HUD frames, and persist angular position along the
  Minimap rim without LibDBIcon or LibDataBroker.
---

# WoW: Forever Minimap Quick-Access Button

Use this skill when adding a standalone circular button anchored along the rim of Blizzard's `Minimap` in WoW: Forever (`Interface: 16001`) / 12.x addons without external libraries.

## 1. SavedVariables Contract

Persist two fields in the addon's `DEFAULTS` table (`Core.lua`):

- `showMinimapButton = true` — toggles button visibility (exposed via config checkbox and `/<cmd> minimap`).
- `minimapAngle = 220` — angular position in degrees around `Minimap` center (default `220°` places it cleanly on the lower-left rim, away from Blizzard's top/right tracking & calendar icons).

## 2. Visual Layering & Native Ring Alignment

Build a plain `32x32` `Button` parented to `Minimap` (`FrameStrata = "MEDIUM"`, `FrameLevel = 8`):

1. **Circular Mask**: `22x22` `MaskTexture` centered on the button using `Interface\\CHARACTERFRAME\\TempPortraitAlphaMask` (`"CLAMPTOBLACKADDITIVE"`).
2. **Dark Backing (`BACKGROUND`)**: `22x22` solid dark texture (`0.05, 0.05, 0.08, 1`) clipped by the mask so transparent icon edges never bleed.
3. **Icon (`ARTWORK`)**: `21x21` spell/addon texture cropped with `SetTexCoord(0.08, 0.92, 0.08, 0.92)` and clipped by the same mask.
4. **Native Border Ring (`OVERLAY`)**: `54x54` `Interface\\Minimap\\MiniMap-TrackingBorder` anchored `TOPLEFT, btn, TOPLEFT, 0, 0` (its visible circular ring sits in the upper-left `32x32` quadrant of the texture canvas, aligning centered over the `22x22` icon).
5. **Hover Highlight**: `btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")`.

## 3. Orbital Rim Dragging & Click-vs-Drag Isolation

- Compute screen position from `minimapAngle`:
  - `radius = (Minimap:GetWidth() / 2) + 8` (fallback `Minimap:GetWidth() or 140`).
  - `x = math.cos(math.rad(angleDeg)) * radius`, `y = math.sin(math.rad(angleDeg)) * radius`.
  - Anchor `btn:SetPoint("CENTER", Minimap, "CENTER", x, y)`.
- During `OnDragStart`, attach a temporary `OnUpdate` handler that converts `GetCursorPosition()` by `Minimap:GetEffectiveScale()`, computes `math.deg(math.atan2(my - cy, mx - cx))`, saves to `NS.db.minimapAngle`, and repositions.
- In `OnDragStop`, clear `OnUpdate` and reset `isDragging = false` after `0.05s` via `C_Timer.After` (with a direct fallback if `C_Timer` is absent) so mouse-up at the end of a drag never triggers `OnClick`.

## 4. Standard Click Conventions & Tooltip

- `RegisterForClicks("LeftButtonUp", "RightButtonUp")` and `RegisterForDrag("LeftButton")`.
- **Left-click**: Open / close the addon's configuration dialog (`NS.ToggleConfigWindow()`).
- **Right-click**: Quick secondary action (e.g., 6-second HUD preview).
- **Shift + Right-click**: Toggle HUD lock/unlock for repositioning.
- **Hover Tooltip**: Anchor `GameTooltip:SetOwner(self, "ANCHOR_LEFT")` and list every click/drag shortcut clearly.

## 5. Lifecycle & Reference Implementation

- Create the button on `PLAYER_LOGIN` (after `ADDON_LOADED` initializes `NS.db`) and expose `NS.UpdateMinimapButtonVisibility()`.
- For the complete copy-paste Lua implementation, read [Minimap Button Reference Template](./references/minimap-button-template.lua).

## 6. Verification Checklist

1. Button has a unique global frame name (`<AddonName>MinimapButton`) and does not mutate any field on `Minimap`.
2. Dragging orbits smoothly under any UI scale (`Minimap:GetEffectiveScale()`).
3. Drag release never fires `OnClick`.
4. Position (`minimapAngle`) and visibility (`showMinimapButton`) persist across `/reload`.
5. Visibility toggle stays synced between the config checkbox and `/<cmd> minimap`.
