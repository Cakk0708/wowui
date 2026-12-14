local _, NS = ...

local FALLBACK_CIRCLE_MASK = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

-- Non-secure visual overlay parented to UIParent (zero taint to Blizzard secure buttons)
local overlay = CreateFrame("Frame", "ForeverWandXOverlay", UIParent)
overlay:EnableMouse(false)
overlay:Hide()

NS.colors = {
    {"金色", 1, 0.85, 0.25}, {"绿色", 0.3, 1, 0.45}, {"蓝色", 0.25, 0.7, 1},
    {"紫色", 0.8, 0.4, 1}, {"白色", 1, 1, 1},
}

function NS.CreateVisual(overlay)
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
    glow:AddMaskTexture(mask)
    glow:Hide()

    local pulseAnim = glow:CreateAnimationGroup()
    pulseAnim:SetLooping("BOUNCE")
    local fade = pulseAnim:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.35)
    fade:SetToAlpha(0.95)
    fade:SetSmoothing("IN_OUT")

    -- Cooldown swipe (GCD feedback)
    local cooldown = CreateFrame("Cooldown", nil, overlay, "CooldownFrameTemplate")
    cooldown:SetAllPoints(overlay)
    cooldown:SetDrawEdge(false)
    cooldown:SetHideCountdownNumbers(true)
    if cooldown.SetSwipeTexture then
        cooldown:SetSwipeTexture(FALLBACK_CIRCLE_MASK)
    end

    local visual = { mask = mask, cooldown = cooldown }
    function visual:SetOutOfRange(outside)
        local tint = outside and 0.15 or 1
        icon:SetVertexColor(1, tint, tint)
    end
    function visual:SetGlow(active)
        local mode = NS.db and NS.db.glowMode or 3
        local animate = active and mode == 1
        if animate and not pulseAnim:IsPlaying() then pulseAnim:Play() end
        if not animate and pulseAnim:IsPlaying() then pulseAnim:Stop() end
        glow:SetShown(active and mode ~= 3)
    end
    function visual:Apply()
        local db = NS.db
        local color = NS.colors[db.glowColor] or NS.colors[1]
        overlay:SetAlpha(db.opacity / 100)
        bg:SetShown(db.backdrop)
        icon:SetTexture(NS.GetShootSpellTexture())
        pulseAnim:Stop()
        glow:SetVertexColor(color[2], color[3], color[4], db.glowStrength / 100)
        fade:SetDuration(db.pulseTime / 100)
        cooldown:SetDrawSwipe(db.swipe)
        cooldown:SetDrawEdge(db.edge)
        cooldown:SetHideCountdownNumbers(not db.numbers)
    end
    return visual
end

local visual = NS.CreateVisual(overlay)
local mask, cooldown = visual.mask, visual.cooldown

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
        mask:SetAllPoints(overlay)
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

    local anchor = targetBtn.CircleMask or targetBtn
    local db = NS.db
    overlay:ClearAllPoints()
    -- Keep native dimensions live even when Blizzard rescales the bar.
    if db.scale == 100 then
        overlay:SetPoint("TOPLEFT", anchor, "TOPLEFT", db.offsetX, db.offsetY)
        overlay:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", db.offsetX, db.offsetY)
    else
        local scale = db.scale / 100 * targetBtn:GetEffectiveScale() / UIParent:GetEffectiveScale()
        overlay:SetPoint("CENTER", anchor, "CENTER", db.offsetX, db.offsetY)
        overlay:SetSize(anchor:GetWidth() * scale, anchor:GetHeight() * scale)
    end

    SyncMaskFromTarget(targetBtn)
    SyncLayeringFromTarget(targetBtn)

    -- Hook visibility once per frame instance (safe, non-tainting)
    if hookedButton ~= targetBtn then
        hookedButton = targetBtn
        targetBtn:HookScript("OnSizeChanged", function()
            if NS.db.scale ~= 100 then NS.TryAnchorOverlay() end
        end)
        targetBtn:HookScript("OnShow", function()
            NS.TryAnchorOverlay()
            NS.UpdateOverlay()
        end)
        targetBtn:HookScript("OnHide", function()
            NS.UpdateOverlay()
        end)
    end

    return true
end

local outOfRange = false

function NS.UpdateOverlayGlow()
    visual:SetGlow(not outOfRange and (NS.isAutoShooting or previewActive) and overlay:IsShown())
end

local function CheckRange(check, spell)
    local ok, result = pcall(check, spell, "target")
    if not ok or (issecretvalue and issecretvalue(result)) then return nil end
    if result == false or result == 0 then return false end
    if result == true or result == 1 then return true end
end

local function ShootInRange()
    if C_Spell and C_Spell.IsSpellInRange then
        local result = CheckRange(C_Spell.IsSpellInRange, NS.SHOOT_SPELL_ID)
        if result ~= nil then return result end
    end
    if IsSpellInRange then
        local name = NS.GetShootSpellName()
        if name then return CheckRange(IsSpellInRange, name) end
    end
end

local function RefreshRange()
    -- An unavailable range result must not turn the icon red.
    local outside = not previewActive and NS.db.rangeWarning and ShootInRange() == false
    if outside ~= outOfRange then
        outOfRange = outside
        visual:SetOutOfRange(outside)
        NS.UpdateOverlayGlow()
    end
end

-- Movement alone need not generate a target event. Hidden frames skip OnUpdate.
local elapsed = 0
overlay:SetScript("OnUpdate", function(_, dt)
    if previewActive or not NS.db.rangeWarning then return end
    elapsed = elapsed + dt
    if elapsed >= 0.15 then
        elapsed = 0
        RefreshRange()
    end
end)

function NS.ApplyAppearance()
    visual:Apply()
    NS.TryAnchorOverlay()
    NS.UpdateOverlay()
end

function NS.UpdateOverlayCooldown()
    if not overlay:IsShown() then
        return
    end
    if not (NS.db.swipe or NS.db.numbers or NS.db.edge) then
        cooldown:Clear()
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

function NS.IsShootActionActive()
    local page = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
    return NS.isActive and NS.stateHandler:GetAttribute("state-shoot") == "on"
        and page and page.actionBars and page:GetActiveBar() == page.actionBars.topBar
        and NS.HasAttackableTarget() and not IsSpecialActionBarActive()
end

function NS.UpdateOverlay()
    if not NS.db or (not NS.db.showOverlay and not previewActive) then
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

    local shouldShow = (previewActive or NS.IsShootActionActive()) and targetBtn:IsVisible()

    if shouldShow then
        RefreshRange()
        overlay:Show()
        NS.UpdateOverlayGlow()
        NS.UpdateOverlayCooldown()
    else
        overlay:Hide()
        NS.UpdateOverlayGlow()
        cooldown:Clear()
    end
end

function NS.StopPreview()
    if not previewActive then return end
    previewActive = false
    if previewTimer then previewTimer:Cancel() end
    previewTimer = nil
    NS.UpdateOverlay()
end

function NS.PreviewOverlay(seconds)
    if InCombatLockdown() then
        NS.Print("请脱战后预览原生动作条。")
        return
    end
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

    if previewTimer then previewTimer:Cancel() end
    previewTimer = C_Timer.NewTimer(seconds, NS.StopPreview)
end
