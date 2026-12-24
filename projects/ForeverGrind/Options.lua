local _, NS = ...

local configFrame
local QUALITY_LABELS = {
    [0] = "|cff9d9d9d粗糙 (灰+)|r",
    [1] = "|cffffffff普通 (白+)|r",
    [2] = "|cff1eff00优秀 (绿+)|r",
    [3] = "|cff0070dd精良 (蓝+)|r",
}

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

local function CreateSlider(parent, label, minVal, maxVal, step, width, formatValue, onValueChanged)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 38)

    local title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    title:SetText(label)

    local valueText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valueText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
    valueText:SetText(formatValue and formatValue(minVal) or tostring(minVal))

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
        local rounded = math.floor((val / step) + 0.5) * step
        valueText:SetText(formatValue and formatValue(rounded) or tostring(rounded))
        if not self._updating and onValueChanged then
            onValueChanged(rounded)
        end
    end)

    function holder:SetValueSilent(val)
        slider._updating = true
        slider:SetValue(val)
        local rounded = math.floor((val / step) + 0.5) * step
        valueText:SetText(formatValue and formatValue(rounded) or tostring(rounded))
        slider._updating = false
    end

    holder.slider = slider
    holder.valueText = valueText
    return holder
end

local function CreateModeRadio(parent, label, modeKey, onSelect)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    text:SetText(label)
    cb.modeKey = modeKey
    cb:SetScript("OnClick", function()
        if onSelect then
            onSelect(modeKey)
        end
    end)
    return cb
end

local function CreateConfigWindow()
    if configFrame then
        return configFrame
    end

    local f = CreateFrame("Frame", "ForeverGrindConfigFrame", UIParent, "BackdropTemplate")
    f:SetSize(700, 564)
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
        table.insert(UISpecialFrames, "ForeverGrindConfigFrame")
    end

    -- Title & Close
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    title:SetText("|cff44ddffForeverGrind|r - 野外刷怪统计设置  |cff8899aav" .. NS.VERSION .. "|r")

    local closeX = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeX:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeX:SetScript("OnClick", function()
        f:Hide()
    end)

    ----------------------------------------------------------------------------
    -- Section 1: Basic Settings (2-Column Grid)
    ----------------------------------------------------------------------------
    CreateSectionHeader(f, "基础行为与互斥设置", -44)

    local function BindCheckbox(key, label, colX, rowIndex, customStatus)
        local cb = CreateCheckbox(f, label, function(checked)
            NS.SetOption(key, checked)
            local note = customStatus and customStatus(checked) or nil
            if (key == "hideQuestTracker" or key == "shown" or key == "enabled" or key == "hideInInstance") and InCombatLockdown and InCombatLockdown() then
                note = "战斗中：系统任务追踪栏将在脱战后自动同步"
            end
            NS.RefreshConfigWindow(note)
        end)
        cb:SetPoint("TOPLEFT", f, "TOPLEFT", colX, -68 - (rowIndex - 1) * 26)
        return cb
    end

    f.cbEnabled = BindCheckbox("enabled", "启用刷怪统计插件", 20, 1)
    f.cbHideQuest = BindCheckbox("hideQuestTracker", "显示本插件时隐藏系统任务追踪栏（关闭时自动恢复）", 20, 2, function(v)
        return v and "已开启：显示刷怪 HUD 时自动隐藏系统任务栏" or "已关闭：已恢复系统任务追踪栏"
    end)
    f.cbAutoStart = BindCheckbox("autoStart", "首次杀怪获得经验时自动开始计时", 20, 3)
    f.cbAutoPause = BindCheckbox("autoPause", "长时间无击杀自动暂停计时（防挂机拉低效率）", 20, 4)
    f.cbVendorVal = BindCheckbox("includeVendorValue", "掉落收益汇总包含物品估值（卖店 / 拍卖行）", 20, 5)
    f.cbAuctionator = BindCheckbox("useAuctionatorPrice", "优先使用 Auctionator 拍卖行估值", 20, 6, function(v)
        if v and not NS.IsAuctionatorAvailable() then
            return "已勾选拍卖行估值（未检测到 Auctionator，当前自动回退卖店价）"
        end
        return v and "已开启：白色以上物品优先采用 Auctionator 拍卖价" or "已关闭：统一采用 NPC 卖店价估值"
    end)
    f.cbStalePrompt = BindCheckbox("staleResetPrompt", "长时间未获经验后再次获经验时弹窗提示清除旧数据", 20, 7, function(v)
        return v and "已开启：距上次获经验超过阈值后再次杀怪将弹窗提示清除" or "已关闭：不再提示清除旧刷怪数据"
    end)

    f.cbShown = BindCheckbox("shown", "显示主 HUD 悬浮窗", 380, 1)
    f.cbLocked = BindCheckbox("locked", "锁定 HUD 窗口位置（防误拖）", 380, 2)
    f.cbFade = BindCheckbox("fadeOnLeave", "鼠标离开 HUD 时自动淡化透明度", 380, 3)
    f.cbMinimap = BindCheckbox("showMinimapButton", "显示小地图快捷图标", 380, 4)
    f.cbConfirmReset = BindCheckbox("confirmReset", "点击重置按钮前弹出二次确认", 380, 5)
    f.cbHideInInstance = BindCheckbox("hideInInstance", "在副本内自动隐藏插件（离开后自动恢复）", 380, 6, function(v)
        return v and "已开启：进入副本时自动隐藏 HUD 并恢复任务栏" or "已关闭：副本内继续显示刷怪统计"
    end)

    ----------------------------------------------------------------------------
    -- Section 2: Estimate Mode
    ----------------------------------------------------------------------------
    CreateSectionHeader(f, "单怪经验估算基准", -260)

    local function SelectEstimateMode(modeKey)
        NS.SetOption("estimateMode", modeKey)
        NS.RefreshConfigWindow("已切换单怪经验估算方式")
    end

    f.modeRecent = CreateModeRadio(f, "最近 10 只滑动平均（推荐，换怪区响应快且平滑）", "recent", SelectEstimateMode)
    f.modeRecent:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -284)

    f.modeSession = CreateModeRadio(f, "本次会话总平均", "session", SelectEstimateMode)
    f.modeSession:SetPoint("TOPLEFT", f, "TOPLEFT", 380, -284)

    f.modeLast = CreateModeRadio(f, "最近 1 只怪物经验", "last", SelectEstimateMode)
    f.modeLast:SetPoint("TOPLEFT", f, "TOPLEFT", 525, -284)

    ----------------------------------------------------------------------------
    -- Section 3: Appearance & Threshold Sliders
    ----------------------------------------------------------------------------
    CreateSectionHeader(f, "外观与阈值参数", -320)

    f.sliderScale = CreateSlider(f, "HUD 缩放比例", 75, 140, 5, 315, function(v)
        return tostring(v) .. "%"
    end, function(v)
        NS.SetOption("scale", v / 100)
    end)
    f.sliderScale:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -344)

    f.sliderAlpha = CreateSlider(f, "HUD 背景透明度", 30, 100, 5, 315, function(v)
        return tostring(v) .. "%"
    end, function(v)
        NS.SetOption("bgAlpha", v / 100)
    end)
    f.sliderAlpha:SetPoint("TOPLEFT", f, "TOPLEFT", 365, -344)

    f.sliderIdle = CreateSlider(f, "空闲自动暂停阈值", 1, 10, 1, 315, function(v)
        return tostring(v) .. " 分钟"
    end, function(v)
        NS.SetOption("autoPauseMinutes", v)
    end)
    f.sliderIdle:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -390)

    f.sliderQuality = CreateSlider(f, "掉落抽屉最低显示品质", 0, 3, 1, 315, function(v)
        return QUALITY_LABELS[v] or tostring(v)
    end, function(v)
        NS.SetOption("minLootQuality", v)
    end)
    f.sliderQuality:SetPoint("TOPLEFT", f, "TOPLEFT", 365, -390)

    f.sliderWidth = CreateSlider(f, "HUD 宽度", 220, 600, 10, 315, function(v)
        return tostring(v)
    end, function(v)
        NS.SetOption("width", v)
    end)
    f.sliderWidth:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -436)

    f.sliderStaleReset = CreateSlider(f, "旧数据过期重置提示阈值", 10, 180, 10, 315, function(v)
        return tostring(v) .. " 分钟"
    end, function(v)
        NS.SetOption("staleResetMinutes", v)
    end)
    f.sliderStaleReset:SetPoint("TOPLEFT", f, "TOPLEFT", 365, -436)

    ----------------------------------------------------------------------------
    -- Quick Action Button Row (4 x 158px)
    ----------------------------------------------------------------------------
    local btnMini = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnMini:SetSize(158, 24)
    btnMini:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -486)
    btnMini:SetText("切换迷你 / 标准模式")
    btnMini:SetScript("OnClick", function()
        NS.SetOption("miniMode", not NS.db.miniMode)
        NS.RefreshConfigWindow(NS.db.miniMode and "已切换为迷你条模式" or "已切换为标准面板模式")
    end)

    local btnDetail = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnDetail:SetSize(158, 24)
    btnDetail:SetPoint("LEFT", btnMini, "RIGHT", 10, 0)
    btnDetail:SetText("打开本次统计详情")
    btnDetail:SetScript("OnClick", function()
        if NS.ToggleDetailWindow then
            NS.ToggleDetailWindow()
        end
    end)

    local btnResetPos = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnResetPos:SetSize(158, 24)
    btnResetPos:SetPoint("LEFT", btnDetail, "RIGHT", 10, 0)
    btnResetPos:SetText("复位 HUD 位置")
    btnResetPos:SetScript("OnClick", function()
        NS.ResetHUDPosition()
        NS.RefreshConfigWindow("已将 HUD 复位到屏幕右侧默认位置")
    end)

    local btnDefaults = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnDefaults:SetSize(158, 24)
    btnDefaults:SetPoint("LEFT", btnResetPos, "RIGHT", 10, 0)
    btnDefaults:SetText("恢复默认配置")
    btnDefaults:SetScript("OnClick", function()
        NS.ResetDefaults()
    end)

    ----------------------------------------------------------------------------
    -- Footer Status & Primary Actions
    ----------------------------------------------------------------------------
    local footerDiv = f:CreateTexture(nil, "ARTWORK")
    footerDiv:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 44)
    footerDiv:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 44)
    footerDiv:SetHeight(1)
    footerDiv:SetColorTexture(0.28, 0.45, 0.58, 0.45)

    local statusText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 18)
    statusText:SetWidth(430)
    statusText:SetJustifyH("LEFT")
    statusText:SetWordWrap(false)
    f.statusText = statusText

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeBtn:SetSize(96, 26)
    closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 12)
    closeBtn:SetText("关闭")
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    local resetSessionBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    resetSessionBtn:SetSize(124, 26)
    resetSessionBtn:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
    resetSessionBtn:SetText("重置本次会话")
    resetSessionBtn:SetScript("OnClick", function()
        NS.ResetSession()
        NS.Print("已重置本次刷怪统计")
    end)

    f:SetScript("OnShow", function()
        NS.RefreshConfigWindow()
    end)

    configFrame = f
    return f
end

function NS.RefreshConfigWindow(statusOverride)
    if not configFrame or not configFrame:IsShown() or not NS.db then
        return
    end
    local db = NS.db

    configFrame.cbEnabled:SetChecked(db.enabled and true or false)
    configFrame.cbHideQuest:SetChecked(db.hideQuestTracker and true or false)
    configFrame.cbAutoStart:SetChecked(db.autoStart and true or false)
    configFrame.cbAutoPause:SetChecked(db.autoPause and true or false)
    configFrame.cbVendorVal:SetChecked(db.includeVendorValue and true or false)
    configFrame.cbAuctionator:SetChecked(db.useAuctionatorPrice and true or false)
    if NS.IsAuctionatorAvailable() then
        configFrame.cbAuctionator.label:SetText("优先使用 Auctionator 拍卖行估值 |cff33ee66(已检测到 Auctionator)|r")
    else
        configFrame.cbAuctionator.label:SetText("优先使用 Auctionator 拍卖行估值 |cff8899aa(未检测到 Auctionator)|r")
    end

    configFrame.cbStalePrompt:SetChecked(db.staleResetPrompt and true or false)
    configFrame.cbShown:SetChecked(db.shown and true or false)
    configFrame.cbLocked:SetChecked(db.locked and true or false)
    configFrame.cbFade:SetChecked(db.fadeOnLeave and true or false)
    configFrame.cbMinimap:SetChecked(db.showMinimapButton and true or false)
    configFrame.cbConfirmReset:SetChecked(db.confirmReset and true or false)
    configFrame.cbHideInInstance:SetChecked(db.hideInInstance and true or false)

    local mode = db.estimateMode or "recent"
    configFrame.modeRecent:SetChecked(mode == "recent")
    configFrame.modeSession:SetChecked(mode == "session")
    configFrame.modeLast:SetChecked(mode == "last")

    configFrame.sliderScale:SetValueSilent(math.floor((db.scale or 1.0) * 100 + 0.5))
    configFrame.sliderWidth:SetValueSilent(db.width or 343)
    configFrame.sliderAlpha:SetValueSilent(math.floor((db.bgAlpha or 0.85) * 100 + 0.5))
    configFrame.sliderIdle:SetValueSilent(db.autoPauseMinutes or 3)
    configFrame.sliderQuality:SetValueSilent(db.minLootQuality or 0)
    configFrame.sliderStaleReset:SetValueSilent(db.staleResetMinutes or 30)

    if statusOverride then
        configFrame.statusText:SetText("|cff66ddaa" .. statusOverride .. "|r")
    else
        local m = NS.GetMetrics()
        local stateNote
        if NS.IsHiddenByInstance and NS.IsHiddenByInstance() then
            stateNote = "副本内已自动隐藏"
        elseif NS.ShouldShowHUD and NS.ShouldShowHUD() and db.hideQuestTracker then
            stateNote = "已隐藏系统任务栏"
        else
            stateNote = "系统任务栏正常"
        end
        configFrame.statusText:SetText(string.format(
            "|cff99b8cc击杀 %d 只 · 累计 +%s XP · %s|r",
            m.totalKills,
            NS.FormatCompactNumber(m.totalXP),
            stateNote
        ))
    end
end

function NS.ToggleConfigWindow()
    if not NS.db then
        NS.InitDB()
    end
    local f = CreateConfigWindow()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
    end
end

--------------------------------------------------------------------------------
-- Blizzard ESC -> Options -> AddOns Shortcut
--------------------------------------------------------------------------------
local function RegisterBlizzardOptionsShortcut()
    if not Settings or not Settings.RegisterCanvasLayoutCategory then
        return
    end
    local panel = CreateFrame("Frame")
    panel.name = "ForeverGrind - 野外刷怪统计"

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("ForeverGrind - 野外刷怪统计 (v" .. NS.VERSION .. ")")

    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    desc:SetWidth(520)
    desc:SetJustifyH("LEFT")
    desc:SetText("野外纯刷怪升级统计助手：计算升级所需怪数、记录刷怪时长与经验效率、汇总掉落金币与物品估值，并支持与系统任务追踪栏互斥隐藏。点击下方按钮打开独立设置窗口，或输入 /fg。")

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

local shortcutFrame = CreateFrame("Frame")
shortcutFrame:RegisterEvent("PLAYER_LOGIN")
shortcutFrame:SetScript("OnEvent", function()
    RegisterBlizzardOptionsShortcut()
end)
