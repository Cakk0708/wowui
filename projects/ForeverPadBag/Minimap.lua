local _, NS = ...

local minimapBtn = nil
local isDragging = false

local function UpdatePosition()
    if not minimapBtn or not Minimap or not NS.db then
        return
    end
    local angle = math.rad(NS.db.minimapAngle or 205)
    local radius = ((Minimap:GetWidth() or 140) / 2) + 8
    local x = math.cos(angle) * radius
    local y = math.sin(angle) * radius
    minimapBtn:ClearAllPoints()
    minimapBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function NS.UpdateMinimapButtonVisibility()
    if not minimapBtn or not NS.db then
        return
    end
    if NS.db.showMinimapButton then
        UpdatePosition()
        minimapBtn:Show()
    else
        minimapBtn:Hide()
    end
end

function NS.CreateMinimapButton()
    if minimapBtn or not Minimap then
        return
    end

    local btn = CreateFrame("Button", "ForeverPadBagMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")

    local mask = btn:CreateMaskTexture()
    mask:SetSize(22, 22)
    mask:SetPoint("CENTER", 0, 0)
    mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")

    local backing = btn:CreateTexture(nil, "BACKGROUND")
    backing:SetSize(22, 22)
    backing:SetPoint("CENTER", 0, 0)
    backing:SetColorTexture(0.05, 0.05, 0.08, 1)
    backing:AddMaskTexture(mask)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(21, 21)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:AddMaskTexture(mask)

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    btn:SetScript("OnDragStart", function(self)
        isDragging = true
        self:SetScript("OnUpdate", function()
            local mx, my = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale() or 1
            mx, my = mx / scale, my / scale
            local cx, cy = Minimap:GetCenter()
            if cx and cy then
                NS.db.minimapAngle = math.deg(math.atan2(my - cy, mx - cx))
                UpdatePosition()
            end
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

    btn:SetScript("OnClick", function(_, button)
        if isDragging then
            return
        end
        if button == "LeftButton" then
            if NS.ToggleBagFrame then
                NS.ToggleBagFrame()
            end
        elseif button == "RightButton" then
            if NS.ToggleConfigWindow then
                NS.ToggleConfigWindow()
            end
        end
    end)

    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("ForeverPadBag - 手柄背包助手", 0.2, 0.8, 1.0)
        GameTooltip:AddLine("左键: 打开/关闭手柄背包", 1, 1, 1)
        GameTooltip:AddLine("右键: 打开设置窗口", 1, 1, 1)
        GameTooltip:AddLine("拖拽: 沿小地图边缘移动位置", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    minimapBtn = btn
    NS.UpdateMinimapButtonVisibility()
end
