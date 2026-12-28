local _, NS = ...

-- Zero-dependency draggable circular Minimap button + Right-Click Quick-Switch Popup Menu

local minimapBtn = nil
local quickMenu = nil
local quickRowPool = {}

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
    elseif quickMenu and quickMenu:IsShown() then
        quickMenu:Hide()
    end
end

--------------------------------------------------------------------------------
-- Quick-Switch Popup Menu (Right-Click on Minimap Button)
--------------------------------------------------------------------------------
local function GetOrCreateQuickMenu()
    if quickMenu then
        return quickMenu
    end

    local m = CreateFrame("Frame", "ForeverAddonSetsQuickMenu", UIParent, "BackdropTemplate")
    m:SetFrameStrata("DIALOG")
    m:SetFrameLevel(42)
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    m:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    m:SetBackdropColor(0.05, 0.07, 0.11, 0.97)
    m:SetBackdropBorderColor(0.35, 0.58, 0.78, 0.95)
    m:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "ForeverAddonSetsQuickMenu")
    end

    local title = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", m, "TOPLEFT", 10, -10)
    title:SetText("|cff44ddff快捷切换插件方案|r")
    m.title = title

    local sub = m:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    sub:SetText("左键立即重载 | Shift+左键预览 | 组合包右键卸载")
    m.sub = sub

    local div = m:CreateTexture(nil, "ARTWORK")
    div:SetPoint("TOPLEFT", m, "TOPLEFT", 8, -40)
    div:SetPoint("TOPRIGHT", m, "TOPRIGHT", -8, -40)
    div:SetHeight(1)
    div:SetColorTexture(0.28, 0.45, 0.58, 0.55)

    quickMenu = m
    return m
end

local function GetOrCreateQuickRow(index)
    if quickRowPool[index] then
        return quickRowPool[index]
    end
    local btn = CreateFrame("Button", nil, quickMenu)
    btn:SetSize(236, 24)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.25, 0.52, 0.76, 0.32)

    local leftTxt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    leftTxt:SetPoint("LEFT", btn, "LEFT", 6, 0)
    leftTxt:SetWidth(164)
    leftTxt:SetJustifyH("LEFT")
    leftTxt:SetWordWrap(false)
    btn.leftTxt = leftTxt

    local rightTxt = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rightTxt:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    rightTxt:SetWidth(66)
    rightTxt:SetJustifyH("RIGHT")
    btn.rightTxt = rightTxt

    quickRowPool[index] = btn
    return btn
end

function NS.RefreshQuickMenu()
    if not quickMenu or not quickMenu:IsShown() then
        return
    end

    local scopeChar = select(1, NS.AddonAPI.GetPlayerScope())
    local catalog = NS.AddonAPI.BuildCatalog(scopeChar)
    local sets = NS.db.sets or {}

    local entries = {}
    if #sets == 0 then
        entries[#entries + 1] = {
            left = "|cff888888尚未创建任何方案（点此打开面板）|r",
            right = "",
            onClick = function()
                quickMenu:Hide()
                NS.AddonAPI.OpenNativeAddonList()
            end,
        }
    else
        for i = 1, #sets do
            local s = sets[i]
            local defaultAction = (s.mode == "pack") and "add" or "switch"
            local plan = NS.Engine.ComputePlan(s, defaultAction, catalog, NS.db)
            local switchPlan = (defaultAction == "switch") and plan or NS.Engine.ComputePlan(s, "switch", catalog, NS.db)
            local prefix = (s.mode == "pack") and "|cff66ccff◇|r " or "|cffffcc44★|r "
            local badge
            if switchPlan.isMatched then
                badge = "|cff44ff88✓匹配|r"
            elseif plan.changeCount == 0 then
                badge = "|cff44dd88已全启|r"
            else
                badge = string.format("|cff44dd88+%d|r/|cffff6655-%d|r", plan.enableCount, plan.disableCount)
            end

            entries[#entries + 1] = {
                left = prefix .. s.name,
                right = badge,
                setObj = s,
                plan = plan,
                catalog = catalog,
                onClick = function(_, mouseBtn)
                    local action = defaultAction
                    if mouseBtn == "RightButton" then
                        action = "sub"
                    end
                    local previewOnly = IsShiftKeyDown and IsShiftKeyDown()
                    quickMenu:Hide()
                    if previewOnly then
                        local ok, err = NS.AddonAPI.OpenNativeAddonList()
                        if not ok and err then
                            NS.Print(err)
                            return
                        end
                        NS.ApplySetAction(s, action, { reload = false, save = false, forcePlayerScope = true })
                    else
                        NS.ApplySetAction(s, action, { reload = true, save = true, forcePlayerScope = true })
                    end
                end,
            }
        end
    end

    -- Separator-style action items
    if NS.charDB and NS.charDB.lastBeforeSwitch and type(NS.charDB.lastBeforeSwitch.addons) == "table" then
        entries[#entries + 1] = {
            left = "|cffffcc66↩ 恢复上次切换前（并重载）|r",
            right = "",
            onClick = function()
                quickMenu:Hide()
                NS.UndoLastSwitch({ reload = true, save = true, forcePlayerScope = true })
            end,
        }
    end

    entries[#entries + 1] = {
        left = "|cff44ddff打开插件列表与方案面板|r",
        right = "",
        onClick = function()
            quickMenu:Hide()
            local ok, err = NS.AddonAPI.OpenNativeAddonList()
            if not ok and err then
                NS.Print(err)
            end
        end,
    }

    entries[#entries + 1] = {
        left = "|cff999999关闭菜单|r",
        right = "",
        onClick = function()
            quickMenu:Hide()
        end,
    }

    local rowH = 24
    for i = 1, #entries do
        local item = entries[i]
        local row = GetOrCreateQuickRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", quickMenu, "TOPLEFT", 8, -46 - (i - 1) * rowH)
        row.leftTxt:SetText(item.left)
        row.rightTxt:SetText(item.right or "")
        row:SetScript("OnClick", item.onClick)

        if item.setObj and item.plan then
            row:SetScript("OnEnter", function(self)
                if not GameTooltip then
                    return
                end
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                local modeTxt = (item.setObj.mode == "pack") and "叠加组合包" or "完整方案"
                GameTooltip:AddLine(item.setObj.name .. " (" .. modeTxt .. ")", 1, 1, 1)
                if #item.plan.toEnable > 0 then
                    GameTooltip:AddLine(string.format("将启用 (+%d)：", #item.plan.toEnable), 0.3, 1.0, 0.5)
                    local lines = NS.Engine.SummarizeAddonNames(item.plan.toEnable, item.catalog, 8)
                    for k = 1, #lines do
                        GameTooltip:AddLine("  + " .. lines[k], 0.75, 1.0, 0.8)
                    end
                end
                if #item.plan.toDisable > 0 then
                    GameTooltip:AddLine(string.format("将禁用 (-%d)：", #item.plan.toDisable), 1.0, 0.45, 0.4)
                    local lines = NS.Engine.SummarizeAddonNames(item.plan.toDisable, item.catalog, 8)
                    for k = 1, #lines do
                        GameTooltip:AddLine("  - " .. lines[k], 1.0, 0.75, 0.75)
                    end
                end
                if item.plan.changeCount == 0 then
                    GameTooltip:AddLine("当前配置无需变更。", 0.4, 1.0, 0.6)
                end
                GameTooltip:AddLine(" ")
                if item.setObj.mode == "pack" then
                    GameTooltip:AddLine("左键：+叠加启用并重载 | 右键：-禁用并重载", 0.7, 0.85, 1)
                else
                    GameTooltip:AddLine("左键：切换方案并重载 | 右键：-禁用并重载", 0.7, 0.85, 1)
                end
                GameTooltip:AddLine("Shift + 左键：在插件列表中预览（不立即重载）", 0.7, 0.85, 1)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function()
                if GameTooltip then
                    GameTooltip:Hide()
                end
            end)
        else
            row:SetScript("OnEnter", nil)
            row:SetScript("OnLeave", nil)
        end

        row:Show()
    end

    for i = #entries + 1, #quickRowPool do
        quickRowPool[i]:Hide()
    end

    quickMenu:SetSize(252, 54 + #entries * rowH)
end

local function ToggleQuickMenu(anchor)
    local m = GetOrCreateQuickMenu()
    if m:IsShown() then
        m:Hide()
        return
    end
    m:ClearAllPoints()
    m:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 0, -4)
    m:Show()
    m:Raise()
    NS.RefreshQuickMenu()
end

--------------------------------------------------------------------------------
-- Minimap Button Creation (wow-forever-minimap-button standard)
--------------------------------------------------------------------------------
function NS.InitMinimapButton()
    if minimapBtn or not Minimap then
        return minimapBtn
    end

    local btn = CreateFrame("Button", "ForeverAddonSetsMinimapButton", Minimap)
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
    icon:SetTexture(134063) -- INV_Misc_Gear_01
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
        if quickMenu and quickMenu:IsShown() then
            quickMenu:Hide()
        end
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
        if button == "LeftButton" then
            if quickMenu and quickMenu:IsShown() then
                quickMenu:Hide()
            end
            local ok, err = NS.AddonAPI.ToggleNativeAddonList()
            if not ok and err then
                NS.Print(err)
            end
        elseif button == "RightButton" then
            if IsShiftKeyDown and IsShiftKeyDown() then
                if quickMenu and quickMenu:IsShown() then
                    quickMenu:Hide()
                end
                if NS.OpenSetEditor then
                    NS.OpenSetEditor(nil)
                end
            else
                ToggleQuickMenu(self)
            end
        end
    end)

    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff44ddffForeverAddonSets 插件方案管理|r  v" .. NS.VERSION)
        local scopeChar = select(1, NS.AddonAPI.GetPlayerScope())
        local catalog = NS.AddonAPI.BuildCatalog(scopeChar)
        local matched = NS.Engine.FindMatchingSet(NS.db, catalog)
        if matched then
            GameTooltip:AddLine("当前匹配方案：|cff44ff88" .. matched.name .. "|r", 0.85, 0.9, 0.95)
        else
            GameTooltip:AddLine(string.format("已保存方案：%d 个", #(NS.db and NS.db.sets or {})), 0.85, 0.9, 0.95)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("左键：打开 / 关闭插件列表与方案面板", 1, 1, 1)
        GameTooltip:AddLine("右键：弹出快捷切换菜单（一键切方案重载）", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Shift + 右键：新建插件方案 / 组合包", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("左键拖动：沿小地图边缘移动按钮", 0.7, 0.85, 1)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    minimapBtn = btn
    NS.UpdateMinimapButtonVisibility()
    return btn
end
