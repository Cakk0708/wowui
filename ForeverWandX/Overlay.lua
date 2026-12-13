local _, NS = ...

local FALLBACK_CIRCLE_MASK = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

-- Non-secure visual overlay parented to UIParent (zero taint to Blizzard secure buttons)
local overlay = CreateFrame("Frame", "ForeverWandXOverlay", UIParent)
overlay:EnableMouse(false)
overlay:Hide()

-- Circular mask texture
local mask = overlay:CreateMaskTexture()
mask:SetAllPoints(overlay)
mask:SetTexture(FALLBACK_CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")

-- Solid dark circular backing so the underlying default SpecialActionIcon doesn't bleed through
local bg = overlay:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints(overlay)
bg:SetColorTexture(0.05, 0.05, 0.06, 1)
bg:AddMaskTexture(mask)

-- Wand Shoot icon
local icon = overlay:CreateTexture(nil, "ARTWORK")
icon:SetAllPoints(overlay)
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
icon:AddMaskTexture(mask)

-- Active auto-shoot glow (pulsing inside the circular mask while wand auto-repeat is active)
local glow = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
glow:SetAllPoints(overlay)
glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
glow:SetBlendMode("ADD")
glow:SetVertexColor(1.0, 0.85, 0.25, 0.9)
glow:AddMaskTexture(mask)
glow:Hide()

local pulseAnim = glow:CreateAnimationGroup()
pulseAnim:SetLooping("BOUNCE")
local fade = pulseAnim:CreateAnimation("Alpha")
fade:SetFromAlpha(0.35)
fade:SetToAlpha(0.95)
fade:SetDuration(0.55)
fade:SetSmoothing("IN_OUT")

-- Cooldown swipe (GCD feedback)
local cooldown = CreateFrame("Cooldown", "ForeverWandXOverlayCooldown", overlay, "CooldownFrameTemplate")
cooldown:SetAllPoints(overlay)
cooldown:SetDrawEdge(false)
cooldown:SetHideCountdownNumbers(true)
if cooldown.SetSwipeTexture then
    cooldown:SetSwipeTexture(FALLBACK_CIRCLE_MASK)
end

-- State tracking
local hookedButton = nil
local previewActive = false
local previewTimer = nil

local function IsSpecialActionBarActive()
    if HasOverrideActionBar and HasOverrideActionBar() then
        return true
    end
    if HasVehicleActionBar and HasVehicleActionBar() then
        return true
    end
    if UnitHasVehicleUI and UnitHasVehicleUI("player") then
        return true
    end
    if IsPossessBarVisible and IsPossessBarVisible() then
        return true
    end
    return false
end

local function SyncMaskFromTarget(targetBtn)
    -- Try to reuse Blizzard's exact CircleMask geometry & texture if available
    local nativeMask = targetBtn and targetBtn.CircleMask
    if nativeMask then
        mask:ClearAllPoints()
        mask:SetAllPoints(nativeMask)
        local atlas = nativeMask.GetAtlas and nativeMask:GetAtlas()
        if atlas and atlas ~= "" then
            mask:SetAtlas(atlas, false)
            return
        end
        local tex = nativeMask.GetTexture and nativeMask:GetTexture()
        if tex then
            mask:SetTexture(tex, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            return
        end
    end

    mask:ClearAllPoints()
    mask:SetAllPoints(overlay)
    mask:SetTexture(FALLBACK_CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
end

local function SyncLayeringFromTarget(targetBtn)
    local strata = targetBtn:GetFrameStrata() or "LOW"
    local baseLevel = targetBtn:GetFrameLevel() or 6
    local topLevel = 500
    if targetBtn.TextOverlayContainer and targetBtn.TextOverlayContainer.GetFrameLevel then
        topLevel = targetBtn.TextOverlayContainer:GetFrameLevel() or 500
    end

    -- Place strictly between the native button base (<6>) and its X keycap TextOverlayContainer (<500>)
    local desiredLevel = baseLevel + 15
    if desiredLevel >= topLevel then
        desiredLevel = math.max(baseLevel + 1, topLevel - 1)
    end

    overlay:SetFrameStrata(strata)
    overlay:SetFrameLevel(desiredLevel)
end

function NS.TryAnchorOverlay()
    local targetBtn = _G[NS.TARGET_BUTTON_NAME]
    if not targetBtn then
        return false
    end

    overlay:ClearAllPoints()
    if targetBtn.CircleMask then
        overlay:SetAllPoints(targetBtn.CircleMask)
    else
        overlay:SetAllPoints(targetBtn)
    end

    SyncMaskFromTarget(targetBtn)
    SyncLayeringFromTarget(targetBtn)

    -- Hook visibility once per frame instance (safe, non-tainting)
    if hookedButton ~= targetBtn then
        hookedButton = targetBtn
        targetBtn:HookScript("OnShow", function()
            NS.UpdateOverlay()
        end)
        targetBtn:HookScript("OnHide", function()
            NS.UpdateOverlay()
        end)
    end

    return true
end

function NS.UpdateOverlayGlow()
    if (NS.isAutoShooting or previewActive) and overlay:IsShown() then
        glow:Show()
        if not pulseAnim:IsPlaying() then
            pulseAnim:Play()
        end
    else
        if pulseAnim:IsPlaying() then
            pulseAnim:Stop()
        end
        glow:Hide()
    end
end

function NS.UpdateOverlayCooldown()
    if not overlay:IsShown() then
        return
    end
    local ok = pcall(function()
        local startTime, duration
        if C_Spell and C_Spell.GetSpellCooldown then
            local info = C_Spell.GetSpellCooldown(NS.SHOOT_SPELL_ID)
            if info then
                startTime, duration = info.startTime, info.duration
            end
        elseif GetSpellCooldown then
            startTime, duration = GetSpellCooldown(NS.SHOOT_SPELL_ID)
        end

        if startTime == nil or duration == nil then
            cooldown:Clear()
            return
        end

        -- 12.x / Forever secret-value safe path: pass directly to Cooldown:SetCooldown
        if issecretvalue and (issecretvalue(startTime) or issecretvalue(duration)) then
            cooldown:SetCooldown(startTime, duration)
            return
        end

        if startTime > 0 and duration > 0 then
            cooldown:SetCooldown(startTime, duration)
        else
            cooldown:Clear()
        end
    end)

    if not ok then
        cooldown:Clear()
    end
end

function NS.UpdateOverlay()
    if not NS.db or not NS.db.showOverlay then
        overlay:Hide()
        NS.UpdateOverlayGlow()
        return
    end

    local targetBtn = _G[NS.TARGET_BUTTON_NAME]
    if not targetBtn then
        overlay:Hide()
        NS.UpdateOverlayGlow()
        return
    end

    if hookedButton ~= targetBtn then
        NS.TryAnchorOverlay()
    else
        SyncLayeringFromTarget(targetBtn)
    end

    local page = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
    local shouldShow = false
    if previewActive then
        shouldShow = targetBtn:IsVisible() and true or false
    elseif NS.isActive and NS.stateHandler:GetAttribute("state-shoot") == "on"
        and page and page.actionBars and page:GetActiveBar() == page.actionBars.topBar
        and NS.HasAttackableTarget() and not IsSpecialActionBarActive() then
        shouldShow = targetBtn:IsVisible() and true or false
    end

    if shouldShow then
        icon:SetTexture(NS.GetShootSpellTexture())
        overlay:Show()
        NS.UpdateOverlayGlow()
        NS.UpdateOverlayCooldown()
    else
        overlay:Hide()
        NS.UpdateOverlayGlow()
        cooldown:Clear()
    end
end

function NS.PreviewOverlay(seconds)
    seconds = seconds or 5
    local targetBtn = _G[NS.TARGET_BUTTON_NAME]
    if not targetBtn or not targetBtn:IsVisible() then
        NS.Print("未检测到可见的原生手柄 X 键按钮（" .. NS.TARGET_BUTTON_NAME .. "），请先切换至手柄模式让手柄动作条显示后再预览。")
        return
    end

    NS.TryAnchorOverlay()
    previewActive = true
    NS.UpdateOverlay()
    NS.Print("正在预览“射击”图标覆盖效果（" .. tostring(seconds) .. " 秒后自动恢复）。")

    if previewTimer and previewTimer.Cancel then
        previewTimer:Cancel()
    end
    if C_Timer and C_Timer.NewTimer then
        previewTimer = C_Timer.NewTimer(seconds, function()
            previewActive = false
            previewTimer = nil
            NS.UpdateOverlay()
        end)
    end
end
