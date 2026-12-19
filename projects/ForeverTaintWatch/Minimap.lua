local _, NS = ...

-- Zero-dependency, zero-taint draggable circular minimap button
local minimapBtn
local ICON = "Interface\\Icons\\INV_Misc_Spyglass_03"

local function UpdateMinimapButtonPosition()
    if not minimapBtn or not Minimap then
        return
    end
    local angleDeg = (NS.db and NS.db.minimapAngle) or 255
    local angleRad = math.rad(angleDeg)
    local radius = ((Minimap:GetWidth() or 140) / 2) + 8
    minimapBtn:ClearAllPoints()
    minimapBtn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angleRad) * radius, math.sin(angleRad) * radius)
end

function NS.UpdateMinimapButtonBadge()
    if not minimapBtn or not minimapBtn.badge then
        return
    end
    local blockCount = 0
    if NS.db and NS.db.logs then
        for _, e in ipairs(NS.db.logs) do
            if e.kind == "BLOCKED" or e.kind == "FORBIDDEN" then
                blockCount = blockCount + (e.count or 1)
            end
        end
    end
    if blockCount > 0 then
        minimapBtn.badge:SetText(blockCount > 99 and "99+" or tostring(blockCount))
        minimapBtn.badgeBg:Show()
        minimapBtn.badge:Show()
    else
        minimapBtn.badgeBg:Hide()
        minimapBtn.badge:Hide()
    end
end

function NS.UpdateMinimapButtonVisibility()
    if not minimapBtn then
        return
    end
    local show = (not NS.db) or (NS.db.showMinimapButton ~= false)
    minimapBtn:SetShown(show)
    if show then
        UpdateMinimapButtonPosition()
        NS.UpdateMinimapButtonBadge()
    end
end

local function CreateMinimapButton()
    if minimapBtn or not Minimap then
        return minimapBtn
    end

    local btn = CreateFrame("Button", "ForeverTaintWatchMinimapButton", Minimap)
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

    -- Small red counter badge when blocked/forbidden incidents exist
    local badgeBg = btn:CreateTexture(nil, "OVERLAY", nil, 2)
    badgeBg:SetSize(18, 13)
    badgeBg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -1)
    badgeBg:SetColorTexture(0.78, 0.12, 0.12, 0.95)
    badgeBg:Hide()
    btn.badgeBg = badgeBg

    local badge = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badge:SetPoint("CENTER", badgeBg, "CENTER", 0, 0)
    badge:SetTextColor(1, 1, 1)
    badge:Hide()
    btn.badge = badge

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
            if NS.ToggleMainWindow then
                NS.ToggleMainWindow()
            end
        elseif mouseButton == "RightButton" then
            if IsShiftKeyDown() then
                if NS.HasBaseline and NS.HasBaseline() then
                    local diff = NS.CompareWithBaseline()
                    if diff then
                        NS.Print(string.format("基线对比完成：新增 %d 处污染，消除 %d 处污染。", #diff.added, #diff.removed))
                        if NS.ShowDiffResult then
                            NS.ShowDiffResult(diff)
                        end
                    end
                elseif NS.CaptureBaseline then
                    local res = NS.CaptureBaseline()
                    NS.Print(string.format("已记录污染基线：当前共 %d 处污染。再次 Shift+右键 可对比新增污染。", res.taintedCount))
                end
            else
                if NS.RunTaintScan then
                    local res = NS.RunTaintScan(nil)
                    NS.Print(string.format("扫描完成：共检测 %d 项，发现 %d 处污染（涉及 %d 个插件）。",
                        res.totalChecked, res.taintedCount, res.addonCount))
                    if NS.ShowScannerTab then
                        NS.ShowScannerTab(res)
                    end
                end
            end
        end
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff44ddffForeverTaintWatch 污染诊断|r  |cff8899aav" .. NS.VERSION .. "|r")
        local totalLogs = (NS.db and NS.db.logs) and #NS.db.logs or 0
        GameTooltip:AddDoubleLine("已记录日志：", tostring(totalLogs) .. " 条", 0.85, 0.85, 0.85, 1, 1, 1)
        GameTooltip:AddDoubleLine("原生 taintLog：", tostring(NS.GetTaintLogLevel and NS.GetTaintLogLevel() or 0), 0.85, 0.85, 0.85, 0.4, 0.9, 1)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("左键：打开 / 关闭诊断窗口", 1, 1, 1)
        GameTooltip:AddLine("右键：立即执行全量污染扫描", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Shift + 右键：记录基线 / 对比新增污染", 0.85, 0.85, 0.85)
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
