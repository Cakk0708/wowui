# WoW: Forever Native GamePad UI Reference

## 1. Controller Face Button Key Strings

| Physical Layout | South | East | West | North |
| :--- | :--- | :--- | :--- | :--- |
| **Blizzard Binding Key** | `PAD1` | `PAD2` | `PAD3` | `PAD4` |
| **Xbox** | A (Jump) | B (Cancel) | **X (Interact / Context)** | Y |
| **PlayStation** | Cross (✕) | Circle (○) | Square (□) | Triangle (△) |
| **Switch** | B | A | Y | X |

- Overriding `"PAD3"` with `self:SetBindingClick(true, "PAD3", ...)` intercepts **only** unmodified `PAD3`, preserving `LT`/`RT` action bar chord layers.

## 2. Native GamePad Action Bar Frame Hierarchy (Verified via `/fstack`)

```text
GamepadMainActionBarFrame                              (MEDIUM, L1)
└── GamepadMainActionBarFramePageUnit                  (MEDIUM, L2)
    └── GamepadMainActionBarFramePageUnitTopCenteredAnchor (MEDIUM, L3)
        └── ...TopBar                                  (LOW, L4)
            └── GamepadMainActionBarFramePageUnitTopCenteredAnchorTopBarActionButton5 (LOW, L6)  <-- Default X key slot
                ├── .CircleMask                        (LOW, L6) -- Circular alpha mask
                ├── .CircleShadow                      (LOW, L6) -- Drop shadow
                ├── .SlotArt                           (LOW, L6) -- Circular slot art
                ├── .SpecialActionIcon                 (LOW, L6) -- Default contextual/attack icon
                ├── ...NormalTexture                   (LOW, L6)
                └── .TextOverlayContainer              (LOW, L500) -- Keycap badge ('X')
```

## 3. Sandwich Layering Pattern (Preserving Native Keycap Badges)

To replace the button's icon cleanly without tainting the native button or hiding its `X` badge:

1. **Anchor**: `overlay:SetAllPoints(targetBtn.CircleMask or targetBtn)`.
2. **Strata & Level**: Match `targetBtn:GetFrameStrata()` (`"LOW"`), and set level strictly between `baseLevel` (`6`) and `topLevel` (`500`):
   ```lua
   local baseLevel = targetBtn:GetFrameLevel() or 6
   local topLevel = (targetBtn.TextOverlayContainer and targetBtn.TextOverlayContainer:GetFrameLevel()) or 500
   local desiredLevel = baseLevel + 15
   if desiredLevel >= topLevel then
       desiredLevel = math.max(baseLevel + 1, topLevel - 1)
   end
   overlay:SetFrameStrata(targetBtn:GetFrameStrata() or "LOW")
   overlay:SetFrameLevel(desiredLevel)
   ```
3. **Mask Reuse**: Copy `.CircleMask` atlas or texture onto a `CreateMaskTexture()` applied to the overlay's dark backing, spell icon (`SetTexCoord(0.08, 0.92, 0.08, 0.92)`), and active glow texture. Fall back to `"Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"`.
4. **Auto-Repeat Visual Feedback**: Listen to `START_AUTOREPEAT_SPELL`, `STOP_AUTOREPEAT_SPELL`, and `PLAYER_REGEN_ENABLED` to toggle a pulsing glow inside the circular mask while Wand Shoot (`5019`) is active.

## 4. Reference Secure Snippet Pattern

```lua
local shootButton = CreateFrame("Button", "MySecureShootButton", UIParent, "SecureActionButtonTemplate")
shootButton:RegisterForClicks("AnyDown", "AnyUp")
shootButton:SetAttribute("type", "spell")
-- Set out of combat: shootButton:SetAttribute("spell", C_Spell.GetSpellName(5019))

local stateHandler = CreateFrame("Frame", "MySecureStateHandler", UIParent, "SecureHandlerStateTemplate")
stateHandler:SetAttribute("key", "PAD3")
stateHandler:SetAttribute("btn", "MySecureShootButton")
stateHandler:SetAttribute("_onstate-combat", [[
    if newstate == "on" then
        local key = self:GetAttribute("key")
        local btn = self:GetAttribute("btn")
        if key and btn then
            self:SetBindingClick(true, key, btn, "LeftButton")
        end
    else
        self:ClearBindings()
    end
]])

-- Activate out of combat:
-- RegisterStateDriver(stateHandler, "combat", "[combat,nooverridebar,novehicleui,nopossessbar] on; off")
```
