local _, NS = ...

-- Zero-dependency draggable circular minimap button
local minimapBtn

local function UpdateMinimapButtonPosition()
    if not minimapBtn or not Minimap then
        return
    end
    local angleDeg = (NS.db and NS.db.minimapAngle) or 220
    local angleRad = math.rad(angleDeg)
    local radius = ((Minimap:GetWidth() or 140) / 2) + 8
    minimapBtn:ClearAllPoints()
    minimapBtn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angleRad) * radius, math.sin(angleRad) * radius)
end

function NS.UpdateMinimapStatus()
    if not minimapBtn or not NS.db then return end
    minimapBtn.icon:SetDesaturated(not NS.db.enabled)
    minimapBtn.warning:SetShown(NS.db.enabled and NS.IsAllowedClass() and not NS.HasWandEquipped())
    if NS.db.enabled and NS.isActive and NS.isAutoShooting then
        minimapBtn.ring:SetVertexColor(1, 0.8, 0.2)
    else
        minimapBtn.ring:SetVertexColor(1, 1, 1)
    end
end

function NS.UpdateMinimapButtonVisibility()
    if not minimapBtn then
        return
    end
    local show = NS.db.showMinimapButton
    NS.UpdateMinimapStatus()
    minimapBtn:SetShown(show)
    if show then
        UpdateMinimapButtonPosition()
    end
end

local function CreateMinimapButton()
    if minimapBtn or not Minimap then
        return minimapBtn
    end

    local btn = CreateFrame("Button", "ForeverWandXMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local mask = btn:CreateMaskTexture()
    mask:SetSize(22, 22)
    mask:SetPoint("CENTER", btn, "CENTER", 0, 0)
    mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(22, 22)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 0)
    bg:SetColorTexture(0.05, 0.05, 0.08, 1)
    bg:AddMaskTexture(mask)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(21, 21)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    icon:SetTexture(NS.GetShootSpellTexture())
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:AddMaskTexture(mask)
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    btn.ring = border
    btn.warning = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    btn.warning:SetPoint("BOTTOMRIGHT", 0, -2)
    btn.warning:SetText("|cffff8833!|r")

    local isDragging = false

    btn:SetScript("OnDragStart", function(self)
        isDragging = true
        self:SetScript("OnUpdate", function()
            local cx, cy = Minimap:GetCenter()
            local mx, my = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale() or 1
            mx, my = mx / scale, my / scale
            if NS.db and cx and cy then
                NS.db.minimapAngle = math.deg(math.atan2(my - cy, mx - cx))
            end
            UpdateMinimapButtonPosition()
        end)
    end)

    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        if C_Timer and C_Timer.After then
            C_Timer.After(0.05, function()
                isDragging = false
            end)
        else
            isDragging = false
        end
    end)

    btn:SetScript("OnClick", function(_, mouseButton)
        if isDragging or not NS.db then
            return
        end
        if mouseButton == "LeftButton" then
            NS.ToggleConfigWindow()
        elseif mouseButton == "RightButton" then
            if IsShiftKeyDown() then
                SlashCmdList.FOREVERWANDX("toggle")
            else
                NS.PreviewOverlay(5)
            end
        end
    end)

    local function RefreshTooltip()
        GameTooltip:ClearLines()
        GameTooltip:AddLine("射击助手   v" .. NS.VERSION)
        GameTooltip:AddLine(NS.Status(), 0.4, 0.9, 1)
        GameTooltip:AddLine(NS.SoundStatus(), 1, 1, 1)
        GameTooltip:AddLine("左键打开设置，右键预览 5 秒")
        GameTooltip:AddLine("Shift + 右键切换助手，左键拖动移位")
        GameTooltip:Show()
    end
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        RefreshTooltip()
        self.tooltipTicker = C_Timer.NewTicker(0.5, function()
            if GameTooltip:IsOwned(self) then RefreshTooltip() end
        end)
    end)
    local function HideTooltip(self)
        if self.tooltipTicker then
            self.tooltipTicker:Cancel()
            self.tooltipTicker = nil
        end
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    btn:SetScript("OnLeave", HideTooltip)
    btn:SetScript("OnHide", HideTooltip)
    minimapBtn = btn
    NS.UpdateMinimapButtonVisibility()
end

local loginFrame = CreateFrame("Frame")
loginFrame:RegisterEvent("PLAYER_LOGIN")
loginFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
loginFrame:SetScript("OnEvent", CreateMinimapButton)
