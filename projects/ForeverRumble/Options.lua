local _, NS = ...

local configFrame = nil
local widgets = {}
local sceneRows = {}

local function CreateSectionHeader(parent, titleText, yOffset)
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset)
    title:SetText("|cff44ddff" .. titleText .. "|r")

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset - 16)
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -18, yOffset - 16)
    line:SetHeight(1)
    line:SetColorTexture(0.28, 0.45, 0.58, 0.5)
    return title
end

local function CreateCheckbox(parent, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    text:SetText(label)
    cb.label = text
    cb:SetScript("OnClick", function(self)
        if onClick then
            onClick(self:GetChecked() and true or false, self)
        end
    end)
    return cb
end

local function CreateSlider(parent, label, minVal, maxVal, step, width, suffix, onValueChanged)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 38)

    local title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    title:SetText(label)

    local valueText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valueText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
    valueText:SetText(tostring(minVal) .. (suffix or ""))

    local slider = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    slider:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -16)
    slider:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -16)
    slider:SetHeight(16)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    slider:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")

    slider:SetScript("OnValueChanged", function(self, val)
        local rounded = math.floor(val + 0.5)
        valueText:SetText(tostring(rounded) .. (suffix or ""))
        if not self._updating and onValueChanged then
            onValueChanged(rounded)
        end
    end)

    function holder:SetValueSilent(val)
        slider._updating = true
        slider:SetValue(val)
        valueText:SetText(tostring(math.floor(val + 0.5)) .. (suffix or ""))
        slider._updating = false
    end

    holder.slider = slider
    holder.valueText = valueText
    return holder
end

local function CreateCompactRowSlider(parent, width, onValueChanged)
    local slider = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    slider:SetSize(width, 16)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(10, 100)
    slider:SetValueStep(5)
    slider:SetObeyStepOnDrag(true)
    slider:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")

    slider:SetScript("OnValueChanged", function(self, val)
        local rounded = math.floor((val / 5) + 0.5) * 5
        if self.valueText then
            self.valueText:SetText(tostring(rounded) .. "%")
        end
        if not self._updating and onValueChanged then
            onValueChanged(rounded)
        end
    end)

    function slider:SetValueSilent(val)
        self._updating = true
        self:SetValue(val)
        if self.valueText then
            self.valueText:SetText(tostring(math.floor(val + 0.5)) .. "%")
        end
        self._updating = false
    end

    return slider
end

local function GetOrCreateSceneRow(scrollChild, index)
    if sceneRows[index] then
        return sceneRows[index]
    end

    local row = CreateFrame("Frame", nil, scrollChild)
    row:SetSize(628, 34)
    row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -((index - 1) * 36))

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    if (index % 2) == 1 then
        bg:SetColorTexture(1, 1, 1, 0.04)
    else
        bg:SetColorTexture(1, 1, 1, 0.015)
    end
    row.bg = bg

    local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.checkbox = cb

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    nameText:SetWidth(186)
    nameText:SetJustifyH("LEFT")
    row.nameText = nameText

    local slider = CreateCompactRowSlider(row, 230, function(val)
        if row.sceneId and NS.db and NS.db.scenes and NS.db.scenes[row.sceneId] then
            NS.db.scenes[row.sceneId].intensity = val
        end
    end)
    slider:SetPoint("LEFT", row, "LEFT", 232, 0)
    row.slider = slider

    local pctText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pctText:SetPoint("LEFT", slider, "RIGHT", 10, 0)
    pctText:SetWidth(42)
    pctText:SetJustifyH("LEFT")
    slider.valueText = pctText
    row.pctText = pctText

    local testBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    testBtn:SetSize(72, 22)
    testBtn:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    testBtn:SetText("试震")
    row.testBtn = testBtn

    cb:SetScript("OnClick", function(self)
        if row.sceneId and NS.db and NS.db.scenes and NS.db.scenes[row.sceneId] then
            NS.db.scenes[row.sceneId].enabled = self:GetChecked() and true or false
            NS.RefreshConfigWindow()
        end
    end)

    testBtn:SetScript("OnClick", function()
        if not row.sceneId then
            return
        end
        local ok, reason = NS.TriggerScene(row.sceneId, { force = true, source = "options_test" })
        if ok then
            NS.RefreshConfigWindow("已试震场景：" .. tostring(row.sceneName or row.sceneId))
        elseif reason == "zero_intensity" then
            NS.RefreshConfigWindow("全局震动强度为 0%，请先调高全局强度。")
        else
            NS.RefreshConfigWindow("试震失败：" .. tostring(reason))
        end
    end)

    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        if not self.sceneDesc or not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("|cff44ddff" .. tostring(self.sceneName or "") .. "|r")
        GameTooltip:AddLine(self.sceneDesc, 1, 1, 1, true)
        if self.sceneCooldown then
            GameTooltip:AddLine(string.format("最小触发间隔：%.2f 秒 | 优先级：%d", self.sceneCooldown, self.scenePriority or 5), 0.7, 0.85, 1)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    sceneRows[index] = row
    return row
end

local function CreateConfigWindow()
    if configFrame then
        return configFrame
    end

    local f = CreateFrame("Frame", "ForeverRumbleConfigFrame", UIParent, "BackdropTemplate")
    f:SetSize(700, 610)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.06, 0.08, 0.11, 0.96)
    f:SetBackdropBorderColor(0.35, 0.55, 0.72, 0.95)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "ForeverRumbleConfigFrame")
    end

    local closeTop = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeTop:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    title:SetText("|cff44ddffForeverRumble|r 手柄震动反馈  |cff88aaccv" .. tostring(NS.VERSION) .. "|r")

    local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -36)
    subtitle:SetText("基于原生 Low / High 双马达的震动波形引擎，可按场景独立开关、调强度并即时试震。")

    -- Section 1: 常规设置
    CreateSectionHeader(f, "常规设置", -60)

    local cbEnabled = CreateCheckbox(f, "启用手柄震动", function(checked)
        if NS.db then
            NS.db.enabled = checked
            if not checked then
                NS.StopVibration()
            end
            NS.RefreshConfigWindow()
        end
    end)
    cbEnabled:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -84)
    widgets.cbEnabled = cbEnabled

    local cbActiveOnly = CreateCheckbox(f, "仅手柄活跃时震动（键鼠游玩不误震）", function(checked)
        if NS.db then
            NS.db.onlyWhenGamePadActive = checked
            NS.RefreshConfigWindow()
        end
    end)
    cbActiveOnly:SetPoint("TOPLEFT", f, "TOPLEFT", 365, -84)
    widgets.cbActiveOnly = cbActiveOnly

    local cbMinimap = CreateCheckbox(f, "显示小地图快捷按钮", function(checked)
        if NS.db then
            NS.db.showMinimapButton = checked
            if NS.UpdateMinimapButtonVisibility then
                NS.UpdateMinimapButtonVisibility()
            end
            NS.RefreshConfigWindow()
        end
    end)
    cbMinimap:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -110)
    widgets.cbMinimap = cbMinimap

    local cbDebug = CreateCheckbox(f, "反转高低频马达（不同手柄/系统校准）", function(checked)
        if NS.db then
            NS.db.swapMotors = checked
            NS.RefreshConfigWindow(checked and "已反转高低频马达映射。" or "已恢复默认高低频马达映射。")
        end
    end)
    cbDebug:SetPoint("TOPLEFT", f, "TOPLEFT", 365, -110)
    widgets.cbSwapMotors = cbDebug

    -- Section 2: 全局强度与硬件测试
    CreateSectionHeader(f, "全局强度与硬件测试", -146)

    local masterSlider = CreateSlider(f, "全局震动强度", 0, 100, 5, 315, "%", function(val)
        if NS.db then
            NS.db.masterIntensity = val
            NS.RefreshConfigWindow()
        end
    end)
    masterSlider:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -170)
    widgets.masterSlider = masterSlider

    local lowHpSlider = CreateSlider(f, "低血量预警阈值", 10, 60, 5, 315, "%", function(val)
        if NS.db then
            NS.db.lowHealthThreshold = val
            NS.RefreshConfigWindow()
        end
    end)
    lowHpSlider:SetPoint("TOPLEFT", f, "TOPLEFT", 365, -170)
    widgets.lowHpSlider = lowHpSlider

    local btnTestLow = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnTestLow:SetSize(158, 24)
    btnTestLow:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -216)
    btnTestLow:SetText("测试低频重震")
    btnTestLow:SetScript("OnClick", function()
        local ok, err = NS.TestMotor("low", 0.6, 250)
        NS.RefreshConfigWindow(ok and "已触发低频重震测试（60% / 250ms）。" or ("测试失败：" .. tostring(err)))
    end)

    local btnTestHigh = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnTestHigh:SetSize(158, 24)
    btnTestHigh:SetPoint("LEFT", btnTestLow, "RIGHT", 10, 0)
    btnTestHigh:SetText("测试高频轻震")
    btnTestHigh:SetScript("OnClick", function()
        local ok, err = NS.TestMotor("high", 0.6, 250)
        NS.RefreshConfigWindow(ok and "已触发高频轻震测试（60% / 250ms）。" or ("测试失败：" .. tostring(err)))
    end)

    local btnStop = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnStop:SetSize(158, 24)
    btnStop:SetPoint("LEFT", btnTestHigh, "RIGHT", 10, 0)
    btnStop:SetText("立即停震")
    btnStop:SetScript("OnClick", function()
        NS.StopVibration()
        NS.RefreshConfigWindow("已停止手柄震动。")
    end)

    local btnReset = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnReset:SetSize(158, 24)
    btnReset:SetPoint("LEFT", btnStop, "RIGHT", 10, 0)
    btnReset:SetText("恢复默认")
    btnReset:SetScript("OnClick", function()
        NS.ResetDB()
    end)

    -- Section 3: 触发场景配置
    CreateSectionHeader(f, "触发场景配置（悬停行可查看说明）", -254)

    local listBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    listBox:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -278)
    listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 62)
    listBox:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    listBox:SetBackdropColor(0.03, 0.04, 0.06, 0.85)
    listBox:SetBackdropBorderColor(0.25, 0.35, 0.45, 0.9)

    local scrollFrame = CreateFrame("ScrollFrame", "ForeverRumbleScrollFrame", listBox, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", listBox, "TOPLEFT", 6, -6)
    scrollFrame:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 6)

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(628, 100)
    scrollFrame:SetScrollChild(scrollChild)
    widgets.scrollChild = scrollChild

    -- Footer
    local statusText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 22)
    statusText:SetWidth(540)
    statusText:SetJustifyH("LEFT")
    widgets.statusText = statusText

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeBtn:SetSize(100, 26)
    closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    closeBtn:SetText("关闭")
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    f:SetScript("OnShow", function()
        NS.RefreshConfigWindow()
    end)

    configFrame = f
    return f
end

function NS.RefreshConfigWindow(statusOverride)
    if not configFrame or not NS.db then
        return
    end

    widgets.cbEnabled:SetChecked(NS.db.enabled and true or false)
    widgets.cbActiveOnly:SetChecked(NS.db.onlyWhenGamePadActive and true or false)
    widgets.cbMinimap:SetChecked(NS.db.showMinimapButton ~= false)
    widgets.cbSwapMotors:SetChecked(NS.db.swapMotors and true or false)

    widgets.masterSlider:SetValueSilent(tonumber(NS.db.masterIntensity) or 75)
    widgets.lowHpSlider:SetValueSilent(tonumber(NS.db.lowHealthThreshold) or 30)

    local enabledCount = 0
    for i, scene in ipairs(NS.SCENES) do
        local row = GetOrCreateSceneRow(widgets.scrollChild, i)
        local cfg = NS.db.scenes and NS.db.scenes[scene.id]
        local isEnabled = cfg and cfg.enabled and true or false
        local intensity = (cfg and tonumber(cfg.intensity)) or scene.defaultIntensity or 100
        if isEnabled then
            enabledCount = enabledCount + 1
        end

        row.sceneId = scene.id
        row.sceneName = scene.name
        row.sceneDesc = scene.desc
        row.sceneCooldown = scene.cooldown
        row.scenePriority = scene.priority

        row.checkbox:SetChecked(isEnabled)
        row.nameText:SetText(isEnabled and scene.name or ("|cff888888" .. scene.name .. "|r"))
        row.slider:SetValueSilent(intensity)
        row:Show()
    end

    for i = #NS.SCENES + 1, #sceneRows do
        sceneRows[i]:Hide()
    end

    local totalHeight = math.max(100, #NS.SCENES * 36 + 6)
    widgets.scrollChild:SetHeight(totalHeight)

    if statusOverride then
        widgets.statusText:SetText("|cff88ffaa" .. tostring(statusOverride) .. "|r")
    else
        local gpState = NS.IsGamePadEnabled()
            and (NS.gamePadActive and "|cff44ff44手柄已激活|r" or "|cffffcc44手柄待机（当前键鼠）|r")
            or "|cffff6666未开启手柄模式|r"
        widgets.statusText:SetText(string.format(
            "状态：%s  |  全局强度：%d%%  |  已启用场景：%d/%d",
            gpState,
            tonumber(NS.db.masterIntensity) or 75,
            enabledCount,
            #NS.SCENES
        ))
    end
end

function NS.ToggleConfigWindow()
    local f = CreateConfigWindow()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
        NS.RefreshConfigWindow()
    end
end

function NS.RegisterBlizzardOptions()
    if not Settings or not Settings.RegisterCanvasLayoutCategory then
        return
    end
    local panel = CreateFrame("Frame")
    panel.name = "ForeverRumble - 手柄震动反馈"

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("ForeverRumble - 手柄震动反馈 (v" .. tostring(NS.VERSION) .. ")")

    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    desc:SetWidth(520)
    desc:SetJustifyH("LEFT")
    desc:SetText("适用于《魔兽世界：无限》的原生手柄双马达震动反馈插件。点击下方按钮打开独立配置窗口，调整全局强度、各场景开关与即时试震。")

    local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBtn:SetSize(180, 28)
    openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
    openBtn:SetText("打开配置窗口")
    openBtn:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then
            HideUIPanel(SettingsPanel)
        end
        NS.ToggleConfigWindow()
    end)

    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, panel.name)
    if ok and category then
        pcall(Settings.RegisterAddOnCategory, category)
    end
end
