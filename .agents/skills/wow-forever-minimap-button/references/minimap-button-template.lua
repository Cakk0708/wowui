-- Reusable zero-dependency Minimap quick-access button template for WoW: Forever (Interface 16001)
-- Requirements in Core.lua DEFAULTS:
--   showMinimapButton = true
--   minimapAngle = 220

local _, NS = ...

local minimapBtn = nil

local function UpdateMinimapButtonPosition()
    if not minimapBtn or not Minimap then
        return
    end
    local angleDeg = (NS.db and NS.db.minimapAngle) or 220
    local angleRad = math.rad(angleDeg)
    local minimapWidth = Minimap:GetWidth() or 140
    local radius = (minimapWidth / 2) + 8
    local x = math.cos(angleRad) * radius
    local y = math.sin(angleRad) * radius
    minimapBtn:ClearAllPoints()
    minimapBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function NS.UpdateMinimapButtonVisibility()
    if not minimapBtn then
        return
    end
    local show = (not NS.db) or (NS.db.showMinimapButton ~= false)
    minimapBtn:SetShown(show)
    if show then
        UpdateMinimapButtonPosition()
    end
end

function NS.CreateMinimapButton(opts)
    -- opts = { frameName, title, iconTexture, onLeftClick, onRightClick, onShiftRightClick }
    if minimapBtn or not Minimap then
        return minimapBtn
    end
    opts = opts or {}

    local btn = CreateFrame("Button", opts.frameName or "AddonMinimapButton", Minimap)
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
    icon:SetTexture(opts.iconTexture or 134400)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:AddMaskTexture(mask)
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local isDragging = false

    btn:SetScript("OnDragStart", function(self)
        isDragging = true
        self:SetScript("OnUpdate", function()
            local cx, cy = Minimap:GetCenter()
            local mx, my = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale() or 1
            mx = mx / scale
            my = my / scale
            local angle = math.deg(math.atan2(my - cy, mx - cx))
            if NS.db then
                NS.db.minimapAngle = angle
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

    btn:SetScript("OnClick", function(self, button)
        if isDragging then
            return
        end
        if button == "LeftButton" and opts.onLeftClick then
            opts.onLeftClick()
        elseif button == "RightButton" then
            if IsShiftKeyDown() and opts.onShiftRightClick then
                opts.onShiftRightClick()
            elseif opts.onRightClick then
                opts.onRightClick()
            end
        end
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff44ddff" .. (opts.title or "Addon") .. "|r")
        GameTooltip:AddLine("左键：打开 / 关闭设置弹窗", 1, 1, 1)
        if opts.onRightClick then
            GameTooltip:AddLine("右键：预览效果", 0.85, 0.85, 0.85)
        end
        if opts.onShiftRightClick then
            GameTooltip:AddLine("Shift + 右键：解锁 / 锁定位置", 0.85, 0.85, 0.85)
        end
        GameTooltip:AddLine("左键拖动：沿小地图边缘移动按钮", 0.7, 0.85, 1)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    minimapBtn = btn
    NS.UpdateMinimapButtonVisibility()
    return btn
end
