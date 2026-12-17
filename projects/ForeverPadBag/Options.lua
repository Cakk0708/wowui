local _, NS = ...

local configFrame = nil
local widgets = {}

local function CreateSectionHeader(parent, text, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 20, y)
    fs:SetText("|cff33ccff" .. text .. "|r")

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 20, y - 18)
    line:SetPoint("TOPRIGHT", -20, y - 18)
    line:SetColorTexture(0.25, 0.45, 0.65, 0.75)
    return fs
end

local function CreateCheckbox(parent, label, x, y, onToggle)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", x, y)
    local txt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    txt:SetText(label)
    cb.label = txt
    cb:SetScript("OnClick", function(self)
        onToggle(self:GetChecked() and true or false)
    end)
    return cb
end

local function CreateSlider(parent, title, x, y, width, minVal, maxVal, step, fmt, onChange)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 44)
    holder:SetPoint("TOPLEFT", x, y)

    local lbl = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", 0, 0)
    lbl:SetText(title)

    local valTxt = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    valTxt:SetPoint("TOPRIGHT", 0, 0)

    local s = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    s:SetSize(width, 16)
    s:SetPoint("TOPLEFT", 0, -20)
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(minVal, maxVal)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then
        s:SetObeyStepOnDrag(true)
    end
    s:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")

    s._updating = false
    function s:SetValueSilent(v)
        self._updating = true
        self:SetValue(v)
        valTxt:SetText(string.format(fmt, v))
        self._updating = false
    end

    s:SetScript("OnValueChanged", function(self, v)
        if step >= 1 then
            v = math.floor(v + 0.5)
        else
            v = math.floor(v / step + 0.5) * step
        end
        valTxt:SetText(string.format(fmt, v))
        if not self._updating then
            onChange(v)
        end
    end)

    return s
end

local function CreateActionButton(parent, label, x, y, width, height, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, height or 24)
    b:SetPoint("TOPLEFT", x, y)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local function UpdateModeButtons()
    if not widgets.modeButtons or not NS.db then
        return
    end
    local current = NS.db.cursorStartMode or "memory"
    for mode, btn in pairs(widgets.modeButtons) do
        if mode == current then
            btn:LockHighlight()
        else
            btn:UnlockHighlight()
        end
    end
end

function NS.RefreshConfigWindow(statusOverride)
    if not configFrame or not NS.db then
        return
    end
    widgets.cbEnabled:SetChecked(NS.db.enabled)
    widgets.cbTakeover:SetChecked(NS.db.takeoverNative)
    widgets.cbGamepadOnly:SetChecked(NS.db.gamepadOnlyTakeover)
    widgets.cbWrap:SetChecked(NS.db.wrapNavigation)
    widgets.cbCompare:SetChecked(NS.db.autoCompare)
    widgets.cbShowEmpty:SetChecked(NS.db.showEmptySlots)
    widgets.cbMinimap:SetChecked(NS.db.showMinimapButton)

    widgets.slColumns:SetValueSilent(NS.db.columns or 10)
    widgets.slSlotSize:SetValueSilent(NS.db.slotSize or 42)
    widgets.slScale:SetValueSilent(NS.db.scale or 1.0)
    UpdateModeButtons()

    if statusOverride then
        widgets.statusText:SetText("|cff88ff88" .. statusOverride .. "|r")
    else
        local used, total = NS.GetBagUsage and NS.GetBagUsage() or 0, 0
        widgets.statusText:SetText(string.format("版本 v%s  |  手柄状态: %s  |  背包容量: %d/%d",
            NS.VERSION,
            NS.IsGamePadActive() and "已启用" or "未启用",
            used,
            total))
    end
end

local function CreateConfigWindow()
    if configFrame then
        return configFrame
    end

    local f = CreateFrame("Frame", "ForeverPadBagConfigFrame", UIParent, "BackdropTemplate")
    f:SetSize(700, 520)
    f:SetPoint("CENTER")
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
        tileSize = 16,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.06, 0.07, 0.10, 0.96)
    f:SetBackdropBorderColor(0.42, 0.48, 0.60, 0.95)

    if UISpecialFrames then
        table.insert(UISpecialFrames, "ForeverPadBagConfigFrame")
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 20, -16)
    title:SetText("ForeverPadBag - 手柄背包助手设置")

    local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", 20, -38)
    subtitle:SetText("去除冗余背包信息格 · 智能光标记忆 · 任意位置按 Y 一键整理 · 商人按 LT 一键卖垃圾")

    -- Section 1: Core Settings
    CreateSectionHeader(f, "基础与导航设置", -68)

    widgets.cbEnabled = CreateCheckbox(f, "启用 ForeverPadBag", 20, -96, function(val)
        NS.db.enabled = val
        NS.RefreshConfigWindow(val and "已启用插件。" or "已禁用插件。")
    end)
    widgets.cbTakeover = CreateCheckbox(f, "自动接管原生背包打开/关闭", 365, -96, function(val)
        NS.db.takeoverNative = val
        NS.RefreshConfigWindow()
    end)

    widgets.cbGamepadOnly = CreateCheckbox(f, "仅在手柄模式下接管原生背包", 20, -124, function(val)
        NS.db.gamepadOnlyTakeover = val
        NS.RefreshConfigWindow()
    end)
    widgets.cbWrap = CreateCheckbox(f, "方向键边缘循环导航（左右/上下穿透）", 365, -124, function(val)
        NS.db.wrapNavigation = val
        NS.RefreshConfigWindow()
    end)

    widgets.cbCompare = CreateCheckbox(f, "选中装备时自动显示装备对比", 20, -152, function(val)
        NS.db.autoCompare = val
        NS.RefreshConfigWindow()
    end)
    widgets.cbShowEmpty = CreateCheckbox(f, "在“全部”分类中显示空格子", 365, -152, function(val)
        NS.db.showEmptySlots = val
        if NS.RefreshBagFrame then NS.RefreshBagFrame() end
        NS.RefreshConfigWindow()
    end)

    widgets.cbMinimap = CreateCheckbox(f, "显示小地图快捷按钮", 20, -180, function(val)
        NS.db.showMinimapButton = val
        if NS.UpdateMinimapButtonVisibility then NS.UpdateMinimapButtonVisibility() end
        NS.RefreshConfigWindow()
    end)

    -- Section 2: Cursor Start Mode
    CreateSectionHeader(f, "打开背包时的初始光标策略", -216)

    widgets.modeButtons = {}
    local modes = {
        { key = "memory",     label = "记忆上次光标位置", x = 20 },
        { key = "first_item", label = "自动定位首个物品", x = 242 },
        { key = "new_item",   label = "优先定位最新拾取", x = 464 },
    }
    for _, m in ipairs(modes) do
        local b = CreateActionButton(f, m.label, m.x, -244, 212, 26, function()
            NS.db.cursorStartMode = m.key
            NS.RefreshConfigWindow("初始光标策略已切换为: " .. m.label)
        end)
        widgets.modeButtons[m.key] = b
    end

    -- Section 3: Layout Sliders
    CreateSectionHeader(f, "外观与网格布局", -286)

    widgets.slColumns = CreateSlider(f, "每行显示格数", 20, -314, 204, 6, 14, 1, "%d 列", function(v)
        NS.db.columns = v
        if NS.RefreshBagFrame then NS.RefreshBagFrame() end
    end)
    widgets.slSlotSize = CreateSlider(f, "物品格子大小", 248, -314, 204, 32, 56, 2, "%d px", function(v)
        NS.db.slotSize = v
        if NS.RefreshBagFrame then NS.RefreshBagFrame() end
    end)
    widgets.slScale = CreateSlider(f, "背包整体缩放", 476, -314, 204, 0.7, 1.4, 0.05, "%.2fx", function(v)
        NS.db.scale = v
        if NS.ApplyBagLayout then NS.ApplyBagLayout() end
    end)

    -- Section 4: Keymap Reference & Quick Actions
    CreateSectionHeader(f, "手柄按键说明与快捷操作", -372)

    local helpTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    helpTxt:SetPoint("TOPLEFT", 20, -398)
    helpTxt:SetPoint("TOPRIGHT", -20, -398)
    helpTxt:SetJustifyH("LEFT")
    helpTxt:SetText("方向键: 移动光标  |  A: 使用/装备/出售/存银行  |  X: 拿起/交换  |  Y: 全局一键整理  |  LB/RB: 切分类  |  LT: 一键卖垃圾  |  L3: 背包槽抽屉  |  B: 关闭")

    CreateActionButton(f, "打开/关闭背包", 20, -432, 158, 24, function()
        if NS.ToggleBagFrame then NS.ToggleBagFrame() end
    end)
    CreateActionButton(f, "立即整理背包", 188, -432, 158, 24, function()
        if InCombatLockdown and InCombatLockdown() then
            NS.RefreshConfigWindow("战斗中无法整理背包。")
            return
        end
        if NS.SortBags then NS.SortBags() end
        NS.RefreshConfigWindow("已触发背包整理。")
    end)
    CreateActionButton(f, "探测原生框架", 356, -432, 158, 24, function()
        if NS.RunProbe then NS.RunProbe() end
        NS.RefreshConfigWindow("探测结果已输出到聊天框。")
    end)
    CreateActionButton(f, "恢复默认设置", 524, -432, 156, 24, function()
        NS.ResetDB()
    end)

    -- Footer
    widgets.statusText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.statusText:SetPoint("BOTTOMLEFT", 20, 20)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeBtn:SetSize(96, 26)
    closeBtn:SetPoint("BOTTOMRIGHT", -20, 14)
    closeBtn:SetText("关闭")
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    f:SetScript("OnShow", function()
        NS.RefreshConfigWindow()
    end)

    f:Hide()
    configFrame = f
    return f
end

function NS.ToggleConfigWindow()
    local f = CreateConfigWindow()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
    end
end

function NS.RegisterBlizzardOptionsShortcut()
    if not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then
        return
    end
    local panel = CreateFrame("Frame")
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("ForeverPadBag - 手柄背包助手")

    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    desc:SetText("点击下方按钮打开独立设置窗口，或在聊天框输入 /fbag config。")

    local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBtn:SetSize(180, 28)
    openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
    openBtn:SetText("打开 ForeverPadBag 设置")
    openBtn:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel.Hide then
            pcall(SettingsPanel.Hide, SettingsPanel)
        end
        NS.ToggleConfigWindow()
    end)

    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, "ForeverPadBag")
    if ok and category then
        pcall(Settings.RegisterAddOnCategory, category)
    end
end
