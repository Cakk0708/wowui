local _, NS = ...

-- Strictly zero-taint diagnostic viewer & scanner UI.
-- Deliberately does NOT touch UISpecialFrames, StaticPopupDialogs, or SettingsPanel.

local mainFrame
local activeTab = "logs" -- "logs" | "scanner"
local logFilterMode = "all" -- "all" | "forever" | "blocked"
local selectedLogId = nil
local scannerReportText = "点击「立即扫描」或「仅扫 Forever」检测暴雪关键 UI 的当前污染状态。\n也可先点「记录基线」，操作某个插件后再点「对比新增污染」。"

local function IsGamePadModeEnabled()
    if C_GamePad and C_GamePad.IsEnabled then
        local ok, enabled = pcall(C_GamePad.IsEnabled)
        if ok and enabled then
            return true
        end
    end
    if GetCVarBool then
        local ok, enabled = pcall(GetCVarBool, "GamePadEnable")
        if ok and enabled then
            return true
        end
    end
    return false
end

local function CreateCopyableTextArea(parent, namePrefix, width, height)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    box:SetBackdropColor(0.03, 0.04, 0.06, 0.92)
    box:SetBackdropBorderColor(0.24, 0.36, 0.48, 0.9)

    local scroll = CreateFrame("ScrollFrame", namePrefix .. "Scroll", box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -26, 6)

    local edit = CreateFrame("EditBox", namePrefix .. "Edit", scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject("GameFontHighlightSmall")
    edit:SetWidth(math.max(200, (width or 420) - 36))
    edit:SetHeight(math.max(120, (height or 300) - 12))
    edit:SetTextInsets(4, 4, 4, 4)
    edit:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    edit:SetScript("OnTextChanged", function(self, userInput)
        if userInput and self._lockedText then
            self:SetText(self._lockedText)
        end
    end)
    scroll:SetScrollChild(edit)

    function box:SetReportText(txt)
        txt = txt or ""
        edit._lockedText = txt
        edit:SetText(txt)
        edit:SetCursorPosition(0)
        scroll:SetVerticalScroll(0)
    end

    function box:SelectAllForCopy()
        -- In Forever GamePad mode, calling EditBox:SetFocus() from tainted addon Lua
        -- synchronously triggers Blizzard_GamepadSharedUtility/FrameControlsManager
        -- and taints InputBindingManager (causing SetOverrideBindingClick BLOCKED /
        -- SetPreferredGamepadInteractTarget FORBIDDEN). Only highlight text in GamePad
        -- mode so hardware mouse click handles focus securely.
        if IsGamePadModeEnabled() or (InCombatLockdown and InCombatLockdown()) then
            edit:HighlightText()
            return false
        end
        edit:SetFocus()
        edit:HighlightText()
        return true
    end

    box.scroll = scroll
    box.edit = edit
    return box
end

local function CreateCheckbox(parent, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 3, 0)
    text:SetText(label)
    cb.label = text
    cb:SetScript("OnClick", function(self)
        if onClick then
            onClick(self:GetChecked() and true or false)
        end
    end)
    return cb
end

local function GetKindBadge(kind)
    if kind == "BLOCKED" then
        return "|cffff5555[拦截]|r"
    elseif kind == "FORBIDDEN" then
        return "|cffff3388[禁止]|r"
    elseif kind == "WARNING" then
        return "|cffffcc33[警告]|r"
    end
    return "|cffff9944[报错]|r"
end

local function GetFilteredLogs()
    local out = {}
    if not NS.db or not NS.db.logs then
        return out
    end
    local logs = NS.db.logs
    for i = #logs, 1, -1 do
        local e = logs[i]
        local include = true
        if logFilterMode == "forever" then
            local a = string.lower(NS.SafeStr(e.addon))
            include = (a:find("forever", 1, true) ~= nil)
        elseif logFilterMode == "blocked" then
            include = (e.kind == "BLOCKED" or e.kind == "FORBIDDEN")
        end
        if include then
            table.insert(out, e)
        end
    end
    return out
end

local function GetOrCreateLogRow(idx)
    local row = mainFrame.logRows[idx]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, mainFrame.logListChild)
    row:SetSize(276, 42)
    row:SetPoint("TOPLEFT", mainFrame.logListChild, "TOPLEFT", 0, -(idx - 1) * 44)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.03)
    row.bg = bg

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.25, 0.48, 0.68, 0.25)

    local line1 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line1:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -4)
    line1:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -4)
    line1:SetJustifyH("LEFT")
    line1:SetWordWrap(false)
    row.line1 = line1

    local line2 = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    line2:SetPoint("TOPLEFT", line1, "BOTTOMLEFT", 0, -4)
    line2:SetPoint("TOPRIGHT", line1, "BOTTOMRIGHT", 0, -4)
    line2:SetJustifyH("LEFT")
    line2:SetWordWrap(false)
    row.line2 = line2

    row:SetScript("OnClick", function(self)
        if self.entry then
            selectedLogId = self.entry.id
            NS.RefreshUI()
        end
    end)

    mainFrame.logRows[idx] = row
    return row
end

local function CreateMainWindow()
    if mainFrame then
        return mainFrame
    end

    local f = CreateFrame("Frame", "ForeverTaintWatchFrame", UIParent, "BackdropTemplate")
    f:SetSize(820, 560)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 10)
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
    f:SetBackdropColor(0.05, 0.07, 0.10, 0.96)
    f:SetBackdropBorderColor(0.32, 0.52, 0.70, 0.95)
    f:Hide()

    -- Title & Close
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    title:SetText("|cff44ddffForeverTaintWatch|r - 插件污染与拦截诊断  |cff8899aav" .. NS.VERSION .. "|r")

    local closeX = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeX:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    -- Override default UIPanelCloseButton OnClick (HideParentPanel -> HideUIPanel)
    -- so closing this diagnostic frame never touches Blizzard's UIPanel management.
    closeX:SetScript("OnClick", function()
        f:Hide()
    end)

    -- Top Tabs + Native taintLog toggle
    local tabLogs = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabLogs:SetSize(136, 24)
    tabLogs:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -42)
    tabLogs:SetText("拦截与错误日志")
    tabLogs:SetScript("OnClick", function()
        activeTab = "logs"
        NS.RefreshUI()
    end)
    f.tabLogs = tabLogs

    local tabScanner = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabScanner:SetSize(136, 24)
    tabScanner:SetPoint("LEFT", tabLogs, "RIGHT", 8, 0)
    tabScanner:SetText("主动污染扫描")
    tabScanner:SetScript("OnClick", function()
        activeTab = "scanner"
        NS.RefreshUI()
    end)
    f.tabScanner = tabScanner

    local btnTaintLog = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnTaintLog:SetSize(188, 24)
    btnTaintLog:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -42)
    btnTaintLog:SetText("原生 taintLog: 0 (点此切换)")
    btnTaintLog:SetScript("OnClick", function()
        local cur = NS.GetTaintLogLevel()
        local nextLv = (cur + 1) % 3
        if NS.SetTaintLogLevel(nextLv) then
            NS.Print(string.format("已切换暴雪原生 taintLog = %d（日志路径：_forever_/Logs/taint.log，建议 /reload 生效）", nextLv))
            NS.RefreshUI()
        end
    end)
    f.btnTaintLog = btnTaintLog

    ----------------------------------------------------------------------------
    -- Tab 1: Logs View
    ----------------------------------------------------------------------------
    local logsPane = CreateFrame("Frame", nil, f)
    logsPane:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -74)
    logsPane:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 46)
    f.logsPane = logsPane

    local btnFilterAll = CreateFrame("Button", nil, logsPane, "UIPanelButtonTemplate")
    btnFilterAll:SetSize(64, 22)
    btnFilterAll:SetPoint("TOPLEFT", logsPane, "TOPLEFT", 0, 0)
    btnFilterAll:SetText("全部")
    btnFilterAll:SetScript("OnClick", function()
        logFilterMode = "all"
        NS.RefreshUI()
    end)
    f.btnFilterAll = btnFilterAll

    local btnFilterForever = CreateFrame("Button", nil, logsPane, "UIPanelButtonTemplate")
    btnFilterForever:SetSize(92, 22)
    btnFilterForever:SetPoint("LEFT", btnFilterAll, "RIGHT", 4, 0)
    btnFilterForever:SetText("仅 Forever*")
    btnFilterForever:SetScript("OnClick", function()
        logFilterMode = "forever"
        NS.RefreshUI()
    end)
    f.btnFilterForever = btnFilterForever

    local btnFilterBlocked = CreateFrame("Button", nil, logsPane, "UIPanelButtonTemplate")
    btnFilterBlocked:SetSize(84, 22)
    btnFilterBlocked:SetPoint("LEFT", btnFilterForever, "RIGHT", 4, 0)
    btnFilterBlocked:SetText("仅暴雪拦截")
    btnFilterBlocked:SetScript("OnClick", function()
        logFilterMode = "blocked"
        NS.RefreshUI()
    end)
    f.btnFilterBlocked = btnFilterBlocked

    local btnClear = CreateFrame("Button", nil, logsPane, "UIPanelButtonTemplate")
    btnClear:SetSize(74, 22)
    btnClear:SetPoint("TOPRIGHT", logsPane, "TOPRIGHT", 0, 0)
    btnClear:SetText("清空日志")
    btnClear:SetScript("OnClick", function()
        selectedLogId = nil
        NS.ClearLogs()
        NS.Print("已清空历史日志")
    end)

    local btnCopySummary = CreateFrame("Button", nil, logsPane, "UIPanelButtonTemplate")
    btnCopySummary:SetSize(102, 22)
    btnCopySummary:SetPoint("RIGHT", btnClear, "LEFT", -6, 0)
    btnCopySummary:SetText("汇总报告复制")
    btnCopySummary:SetScript("OnClick", function()
        f.detailBox:SetReportText(NS.FormatSummaryReport(20))
        if f.detailBox:SelectAllForCopy() then
            NS.Print("已生成最近 20 条汇总报告并全选，请按 Cmd+C / Ctrl+C 复制。")
        else
            NS.Print("已生成最近 20 条汇总报告（手柄/战斗模式下已跳过自动聚焦防污染，请点一下右侧文本框后按 Cmd+A 再 Cmd+C 复制）。")
        end
    end)

    local btnCopyOne = CreateFrame("Button", nil, logsPane, "UIPanelButtonTemplate")
    btnCopyOne:SetSize(102, 22)
    btnCopyOne:SetPoint("RIGHT", btnCopySummary, "LEFT", -6, 0)
    btnCopyOne:SetText("全选当前详情")
    btnCopyOne:SetScript("OnClick", function()
        if f.detailBox:SelectAllForCopy() then
            NS.Print("已全选当前报告，请按 Cmd+C / Ctrl+C 复制。")
        else
            NS.Print("手柄/战斗模式下已跳过自动聚焦以防污染手柄焦点系统，请点击右侧文本框后按 Cmd+A 再 Cmd+C 复制。")
        end
    end)

    -- Left list box
    local listBox = CreateFrame("Frame", nil, logsPane, "BackdropTemplate")
    listBox:SetPoint("TOPLEFT", logsPane, "TOPLEFT", 0, -28)
    listBox:SetPoint("BOTTOMLEFT", logsPane, "BOTTOMLEFT", 0, 0)
    listBox:SetWidth(310)
    listBox:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    listBox:SetBackdropColor(0.03, 0.04, 0.06, 0.92)
    listBox:SetBackdropBorderColor(0.24, 0.36, 0.48, 0.9)

    local logScroll = CreateFrame("ScrollFrame", "ForeverTaintWatchLogListScroll", listBox, "UIPanelScrollFrameTemplate")
    logScroll:SetPoint("TOPLEFT", listBox, "TOPLEFT", 6, -6)
    logScroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -26, 6)

    local logListChild = CreateFrame("Frame", nil, logScroll)
    logListChild:SetSize(276, 360)
    logScroll:SetScrollChild(logListChild)
    f.logListChild = logListChild
    f.logRows = {}

    local emptyLogsText = listBox:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyLogsText:SetPoint("CENTER", listBox, "CENTER", 0, 0)
    emptyLogsText:SetText("暂无拦截或报错记录")
    f.emptyLogsText = emptyLogsText

    -- Right detail box
    local detailBox = CreateCopyableTextArea(logsPane, "ForeverTaintWatchDetail", 464, 410)
    detailBox:SetPoint("TOPLEFT", listBox, "TOPRIGHT", 10, 0)
    detailBox:SetPoint("BOTTOMRIGHT", logsPane, "BOTTOMRIGHT", 0, 0)
    f.detailBox = detailBox

    ----------------------------------------------------------------------------
    -- Tab 2: Scanner & Baseline Diff View
    ----------------------------------------------------------------------------
    local scanPane = CreateFrame("Frame", nil, f)
    scanPane:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -74)
    scanPane:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 46)
    scanPane:Hide()
    f.scanPane = scanPane

    local btnScanAll = CreateFrame("Button", nil, scanPane, "UIPanelButtonTemplate")
    btnScanAll:SetSize(96, 24)
    btnScanAll:SetPoint("TOPLEFT", scanPane, "TOPLEFT", 0, 0)
    btnScanAll:SetText("立即全量扫描")
    btnScanAll:SetScript("OnClick", function()
        local res = NS.RunTaintScan(nil)
        scannerReportText = NS.FormatScanReport(res)
        NS.RefreshUI()
    end)

    local btnScanForever = CreateFrame("Button", nil, scanPane, "UIPanelButtonTemplate")
    btnScanForever:SetSize(102, 24)
    btnScanForever:SetPoint("LEFT", btnScanAll, "RIGHT", 6, 0)
    btnScanForever:SetText("仅扫 Forever*")
    btnScanForever:SetScript("OnClick", function()
        local res = NS.RunTaintScan("Forever")
        scannerReportText = NS.FormatScanReport(res)
        NS.RefreshUI()
    end)

    local btnBase = CreateFrame("Button", nil, scanPane, "UIPanelButtonTemplate")
    btnBase:SetSize(88, 24)
    btnBase:SetPoint("LEFT", btnScanForever, "RIGHT", 14, 0)
    btnBase:SetText("记录基线")
    btnBase:SetScript("OnClick", function()
        local res = NS.CaptureBaseline()
        scannerReportText = string.format(
            "已记录污染基线（%s），当前共检测到 %d 处污染。\n\n接下来请去操作目标插件（例如打开配置、切换开关或进战），然后点击「对比新增污染」即可定位刚刚产生的污染源。\n\n%s",
            res.timestamp,
            res.taintedCount,
            NS.FormatScanReport(res)
        )
        NS.RefreshUI()
    end)

    local btnDiff = CreateFrame("Button", nil, scanPane, "UIPanelButtonTemplate")
    btnDiff:SetSize(106, 24)
    btnDiff:SetPoint("LEFT", btnBase, "RIGHT", 6, 0)
    btnDiff:SetText("对比新增污染")
    btnDiff:SetScript("OnClick", function()
        local diff = NS.CompareWithBaseline()
        scannerReportText = NS.FormatDiffReport(diff)
        NS.RefreshUI()
    end)

    local btnCopyScan = CreateFrame("Button", nil, scanPane, "UIPanelButtonTemplate")
    btnCopyScan:SetSize(102, 24)
    btnCopyScan:SetPoint("TOPRIGHT", scanPane, "TOPRIGHT", 0, 0)
    btnCopyScan:SetText("全选扫描报告")
    btnCopyScan:SetScript("OnClick", function()
        if f.scanBox:SelectAllForCopy() then
            NS.Print("已全选扫描报告，请按 Cmd+C / Ctrl+C 复制。")
        else
            NS.Print("手柄/战斗模式下已跳过自动聚焦以防污染手柄焦点系统，请点击下方文本框后按 Cmd+A 再 Cmd+C 复制。")
        end
    end)

    local scanMeta = scanPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scanMeta:SetPoint("TOPLEFT", scanPane, "TOPLEFT", 2, -30)
    scanMeta:SetPoint("TOPRIGHT", scanPane, "TOPRIGHT", -2, -30)
    scanMeta:SetJustifyH("LEFT")
    f.scanMeta = scanMeta

    local scanBox = CreateCopyableTextArea(scanPane, "ForeverTaintWatchScan", 784, 384)
    scanBox:SetPoint("TOPLEFT", scanPane, "TOPLEFT", 0, -48)
    scanBox:SetPoint("BOTTOMRIGHT", scanPane, "BOTTOMRIGHT", 0, 0)
    f.scanBox = scanBox

    ----------------------------------------------------------------------------
    -- Footer Bar
    ----------------------------------------------------------------------------
    local footerDiv = f:CreateTexture(nil, "ARTWORK")
    footerDiv:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 40)
    footerDiv:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 40)
    footerDiv:SetHeight(1)
    footerDiv:SetColorTexture(0.28, 0.45, 0.58, 0.45)

    f.cbChatNotify = CreateCheckbox(f, "聊天框实时提醒", function(checked)
        NS.db.chatNotify = checked
    end)
    f.cbChatNotify:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 12)

    f.cbLuaErr = CreateCheckbox(f, "捕获 Lua 报错(挂钩)", function(checked)
        NS.db.captureLuaErrors = checked
        if checked and NS.EnsureLuaErrorHook then
            NS.EnsureLuaErrorHook()
        end
    end)
    f.cbLuaErr:SetPoint("LEFT", f.cbChatNotify.label, "RIGHT", 14, 0)

    f.cbMinimap = CreateCheckbox(f, "小地图图标", function(checked)
        NS.db.showMinimapButton = checked
        if NS.UpdateMinimapButtonVisibility then
            NS.UpdateMinimapButtonVisibility()
        end
    end)
    f.cbMinimap:SetPoint("LEFT", f.cbLuaErr.label, "RIGHT", 14, 0)

    local statusText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    statusText:SetPoint("LEFT", f.cbMinimap.label, "RIGHT", 14, 0)
    statusText:SetPoint("RIGHT", f, "BOTTOMRIGHT", -114, 22)
    statusText:SetJustifyH("RIGHT")
    statusText:SetWordWrap(false)
    f.statusText = statusText

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeBtn:SetSize(88, 24)
    closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 10)
    closeBtn:SetText("关闭")
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    f:SetScript("OnShow", function()
        NS.RefreshUI()
    end)

    mainFrame = f
    return f
end

function NS.RefreshUI()
    if not mainFrame or not mainFrame:IsShown() or not NS.db then
        return
    end

    local isLogs = (activeTab == "logs")
    mainFrame.logsPane:SetShown(isLogs)
    mainFrame.scanPane:SetShown(not isLogs)
    mainFrame.tabLogs:SetEnabled(not isLogs)
    mainFrame.tabScanner:SetEnabled(isLogs)

    local tlv = NS.GetTaintLogLevel()
    mainFrame.btnTaintLog:SetText(string.format("原生 taintLog: %d (点击切换)", tlv))

    mainFrame.cbChatNotify:SetChecked(NS.db.chatNotify and true or false)
    mainFrame.cbLuaErr:SetChecked(NS.db.captureLuaErrors and true or false)
    mainFrame.cbMinimap:SetChecked(NS.db.showMinimapButton ~= false)
    local totalLogs = (NS.db.logs and #NS.db.logs) or 0
    mainFrame.statusText:SetText(string.format("已存 %d 条 | C引擎日志: _forever_/Logs/taint.log", totalLogs))

    if isLogs then
        mainFrame.btnFilterAll:SetEnabled(logFilterMode ~= "all")
        mainFrame.btnFilterForever:SetEnabled(logFilterMode ~= "forever")
        mainFrame.btnFilterBlocked:SetEnabled(logFilterMode ~= "blocked")

        local list = GetFilteredLogs()
        mainFrame.emptyLogsText:SetShown(#list == 0)

        local selectedEntry = nil
        for _, e in ipairs(list) do
            if e.id == selectedLogId then
                selectedEntry = e
                break
            end
        end
        if not selectedEntry and #list > 0 then
            selectedEntry = list[1]
            selectedLogId = selectedEntry.id
        end

        for i, e in ipairs(list) do
            local row = GetOrCreateLogRow(i)
            row.entry = e
            local isSel = (selectedEntry and e.id == selectedEntry.id)
            if isSel then
                row.bg:SetColorTexture(0.20, 0.42, 0.62, 0.45)
            elseif i % 2 == 0 then
                row.bg:SetColorTexture(1, 1, 1, 0.04)
            else
                row.bg:SetColorTexture(1, 1, 1, 0.015)
            end

            local cntStr = (e.count and e.count > 1) and (" |cff88ddffx" .. e.count .. "|r") or ""
            row.line1:SetText(string.format("%s |cffffffff%s|r%s", GetKindBadge(e.kind), NS.SafeStr(e.addon), cntStr))
            local shortTime = NS.SafeStr(e.lastWall):sub(12, 19)
            row.line2:SetText(string.format("%s | %s | %s",
                shortTime ~= "" and shortTime or NS.SafeStr(e.lastWall),
                e.inCombat and "战斗中" or "脱战",
                NS.SafeStr(e.func)
            ))
            row:Show()
        end
        for i = #list + 1, #mainFrame.logRows do
            mainFrame.logRows[i]:Hide()
        end
        mainFrame.logListChild:SetHeight(math.max(360, #list * 44 + 6))

        if selectedEntry then
            mainFrame.detailBox:SetReportText(NS.FormatEntryReport(selectedEntry))
        else
            mainFrame.detailBox:SetReportText("当前筛选条件下暂无记录。\n\n发生暴雪保护拦截（ADDON_ACTION_BLOCKED）或报错后，此处会自动记录完整调用栈、案发瞬间污染快照与案发前 20 条事件回放。")
        end
    else
        local baseTs = NS.GetBaselineTimestamp and NS.GetBaselineTimestamp() or nil
        local baseStr = baseTs and ("|cff33ee66已记录基线：" .. baseTs .. "|r") or "|cff99aabb尚未记录基线|r"
        mainFrame.scanMeta:SetText("说明：使用 issecurevariable() 主动扫描暴雪关键表/框体（零污染只读）   |   " .. baseStr)
        mainFrame.scanBox:SetReportText(scannerReportText)
    end
end

function NS.ToggleMainWindow()
    if not NS.db then
        NS.InitDB()
    end
    local f = CreateMainWindow()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
    end
end

function NS.ShowScannerTab(scanRes)
    if not NS.db then
        NS.InitDB()
    end
    if scanRes then
        scannerReportText = NS.FormatScanReport(scanRes)
    end
    activeTab = "scanner"
    local f = CreateMainWindow()
    f:Show()
    NS.RefreshUI()
end

function NS.ShowDiffResult(diff)
    if not NS.db then
        NS.InitDB()
    end
    if diff then
        scannerReportText = NS.FormatDiffReport(diff)
    end
    activeTab = "scanner"
    local f = CreateMainWindow()
    f:Show()
    NS.RefreshUI()
end
