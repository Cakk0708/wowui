local _, NS = ...

-- Zero-dependency draggable circular minimap button
local minimapBtn
local ICON = "Interface\\Icons\\INV_Sword_04"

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

local function CreateMinimapButton()
    if minimapBtn or not Minimap then
        return minimapBtn
    end

    local btn = CreateFrame("Button", "ForeverGrindMinimapButton", Minimap)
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
    icon:SetTexture(ICON)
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
            if NS.ToggleConfigWindow then
                NS.ToggleConfigWindow()
            end
        elseif mouseButton == "RightButton" then
            if IsShiftKeyDown() then
                local locked = not NS.db.locked
                NS.SetOption("locked", locked)
                NS.Print(locked and "已锁定 HUD 位置" or "已解锁 HUD 位置（可拖动）")
            else
                local show = not NS.db.shown
                NS.SetOption("shown", show)
                if show and NS.IsHiddenByInstance and NS.IsHiddenByInstance() then
                    NS.Print("已开启刷怪统计 HUD（当前处于副本内，离开副本后将自动显示）")
                else
                    NS.Print(show and "已显示刷怪统计 HUD" or "已隐藏刷怪统计 HUD")
                end
            end
        end
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff44ddffForeverGrind 野外刷怪统计|r  |cff8899aav" .. NS.VERSION .. "|r")
        GameTooltip:AddLine("左键：打开 / 关闭设置窗口", 1, 1, 1)
        GameTooltip:AddLine("右键：显示 / 隐藏主 HUD（联动任务栏互斥）", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Shift + 右键：锁定 / 解锁 HUD 位置", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("左键拖动：沿小地图边缘移动图标", 0.7, 0.85, 1)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function(self)
        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end)

    minimapBtn = btn
    NS.UpdateMinimapButtonVisibility()
    return btn
end

local loginFrame = CreateFrame("Frame")
loginFrame:RegisterEvent("PLAYER_LOGIN")
loginFrame:SetScript("OnEvent", function()
    if not NS.db then
        NS.InitDB()
    end
    CreateMinimapButton()
end)
