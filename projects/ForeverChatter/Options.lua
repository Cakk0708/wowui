local _, NS = ...

local configFrame = nil
local activeTab = 1
local activeListKey = "blacklist"
local tabButtons = {}
local tabPanels = {}
local widgets = {}
local listRows = {}
local statusText = nil
local listCountText = nil
local listScrollChild = nil

local LIST_MODES = {
    { key = "blacklist", label = "关键词黑名单", placeholder = "输入要屏蔽的广告关键词（如：代练、包团）..." },
    { key = "blocklist", label = "玩家屏蔽名单", placeholder = "输入要屏蔽的玩家名（突破 50 人上限）..." },
    { key = "whitelist", label = "白名单关键词", placeholder = "输入要关注/转发的关键词（如：MC、通灵）..." },
    { key = "quickPhrases", label = "手柄快捷短语", placeholder = "输入手柄一键发送的常用短语..." },
}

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

local function CreateSlider(parent, label, minVal, maxVal, step, width, onValueChanged)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 38)

    local title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    title:SetText(label)

    local valueText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valueText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
    valueText:SetText(tostring(minVal))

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
        valueText:SetText(tostring(rounded))
        if not self._updating and onValueChanged then
            onValueChanged(rounded)
        end
    end)

    function holder:SetValueSilent(val)
        slider._updating = true
        slider:SetValue(val)
        valueText:SetText(tostring(math.floor(val + 0.5)))
        slider._updating = false
    end

    holder.slider = slider
    holder.valueText = valueText
    return holder
end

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

local function GetActiveListMeta()
    for _, meta in ipairs(LIST_MODES) do
        if meta.key == activeListKey then
            return meta
        end
    end
    return LIST_MODES[1]
end

local function RefreshManagedList()
    if not listScrollChild or not NS.db then
        return
    end
    local items = NS.db[activeListKey] or {}
    local meta = GetActiveListMeta()

    if listCountText then
        listCountText:SetText(string.format("%s（共 |cff44ddff%d|r 项）", meta.label, #items))
    end
    if widgets.listInputPlaceholder then
        widgets.listInputPlaceholder:SetText(meta.placeholder)
    end

    for _, mode in ipairs(LIST_MODES) do
        local btn = widgets["listModeBtn_" .. mode.key]
        if btn then
            if mode.key == activeListKey then
                btn:Disable()
            else
                btn:Enable()
            end
        end
    end

    local rowHeight = 26
    for i, value in ipairs(items) do
        local row = listRows[i]
        if not row then
            row = CreateFrame("Frame", nil, listScrollChild, "BackdropTemplate")
            row:SetSize(624, rowHeight)
            row:SetPoint("TOPLEFT", listScrollChild, "TOPLEFT", 2, -(i - 1) * (rowHeight + 2))
            row:SetBackdrop({
                bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
            })
            row:SetBackdropColor(0.08, 0.11, 0.16, 0.72)

            local txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            txt:SetPoint("LEFT", row, "LEFT", 10, 0)
            txt:SetPoint("RIGHT", row, "RIGHT", -86, 0)
            txt:SetJustifyH("LEFT")
            row.text = txt

            local delBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            delBtn:SetSize(64, 20)
            delBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            delBtn:SetText("移除")
            row.delBtn = delBtn

            listRows[i] = row
        end

        row.text:SetText(string.format("%d. %s", i, tostring(value)))
        row.delBtn:SetScript("OnClick", function()
            NS.RemoveFromList(NS.db[activeListKey], value)
            NS.RefreshConfigWindow("已移除：" .. tostring(value))
        end)
        row:Show()
    end

    for i = #items + 1, #listRows do
        listRows[i]:Hide()
    end

    listScrollChild:SetHeight(math.max(100, #items * (rowHeight + 2) + 8))
end

local function SelectTab(idx)
    activeTab = idx
    for i, panel in ipairs(tabPanels) do
        panel:SetShown(i == idx)
    end
    for i, btn in ipairs(tabButtons) do
        if i == idx then
            btn:Disable()
        else
            btn:Enable()
        end
    end
    if idx == 3 then
        RefreshManagedList()
    end
end

local EDITBOX_POS_MODES = {
    { key = "bottom", label = "聊天框底部", desc = "聊天框下方（推荐）" },
    { key = "top", label = "聊天框顶部", desc = "聊天框上方" },
    { key = "free", label = "自由拖动", desc = "可拖动到屏幕任意位置" },
    { key = "default", label = "系统默认", desc = "不接管，保留暴雪原始位置" },
}

local function GetEditBoxPositionLabel(mode)
    for _, item in ipairs(EDITBOX_POS_MODES) do
        if item.key == mode then
            return item.label
        end
    end
    return "聊天框底部"
end

local function BuildEnhanceTab(panel)
    CreateSectionHeader(panel, "经典聊天增强", -8)

    local items = {
        { key = "hideButtons", label = "隐藏侧边/底部多余聊天按钮", col = 1, row = 1 },
        { key = "disableFading", label = "禁用聊天文字自动淡出", col = 2, row = 1 },
        { key = "timestamps", label = "显示消息时间戳 [HH:MM]", col = 1, row = 2 },
        { key = "shortChannels", label = "频道名称缩写（如 [1.综] / [会]）", col = 2, row = 2 },
        { key = "classColors", label = "聊天职业染色", col = 1, row = 3 },
        { key = "fontOutline", label = "聊天字体描边（更清晰）", col = 2, row = 3 },
        { key = "urlCopy", label = "聊天网址可点击复制", col = 1, row = 4 },
        { key = "linkHover", label = "鼠标悬停自动预览装备/法术链接", col = 2, row = 4 },
        { key = "mouseWheelScroll", label = "滚轮翻页（Shift整页 / Ctrl顶底）", col = 1, row = 5 },
        { key = "allowAllResize", label = "解除聊天框最小/最大尺寸限制", col = 2, row = 5 },
        { key = "editBoxAltArrows", label = "输入框直接用方向键移动光标", col = 1, row = 6 },
        { key = "stickyChannels", label = "常用频道黏性记忆", col = 2, row = 6 },
        { key = "copyButton", label = "聊天框右上角显示一键复制按钮", col = 1, row = 7 },
        { key = "showMinimapButton", label = "显示小地图快捷按钮", col = 2, row = 7 },
    }

    for _, item in ipairs(items) do
        local x = (item.col == 1) and 20 or 365
        local y = -34 - (item.row - 1) * 26
        local cb = CreateCheckbox(panel, item.label, function(checked)
            NS.db[item.key] = checked
            NS.ApplyAllSettings()
        end)
        cb:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
        widgets["cb_" .. item.key] = cb
    end

    CreateSectionHeader(panel, "聊天输入框位置", -224)

    for i, mode in ipairs(EDITBOX_POS_MODES) do
        local btn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        btn:SetSize(158, 24)
        btn:SetPoint("TOPLEFT", panel, "TOPLEFT", 20 + (i - 1) * 168, -248)
        btn:SetText(mode.label)
        btn:SetScript("OnClick", function()
            if NS.SetEditBoxPosition then
                NS.SetEditBoxPosition(mode.key)
            else
                NS.db.editBoxPosition = mode.key
                NS.db.editBoxOnTop = (mode.key == "top")
                NS.ApplyAllSettings()
            end
            NS.RefreshConfigWindow("输入框位置已切换为：" .. mode.label)
        end)
        widgets["editBoxPosBtn_" .. mode.key] = btn
    end

    local moverBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    moverBtn:SetSize(158, 24)
    moverBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -278)
    moverBtn:SetText("解锁拖动输入框")
    moverBtn:SetScript("OnClick", function()
        if NS.ToggleEditBoxMover then
            NS.ToggleEditBoxMover()
        end
    end)
    widgets.btn_editBoxMover = moverBtn

    local resetPosBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    resetPosBtn:SetSize(130, 24)
    resetPosBtn:SetPoint("LEFT", moverBtn, "RIGHT", 10, 0)
    resetPosBtn:SetText("重置自由位置")
    resetPosBtn:SetScript("OnClick", function()
        if NS.ResetEditBoxFreePosition then
            NS.ResetEditBoxFreePosition()
        end
    end)
    widgets.btn_editBoxResetPos = resetPosBtn

    local posHint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    posHint:SetPoint("LEFT", resetPosBtn, "RIGHT", 12, 0)
    posHint:SetPoint("RIGHT", panel, "RIGHT", -20, 0)
    posHint:SetJustifyH("LEFT")
    posHint:SetText("")
    widgets.editBoxPosHint = posHint

    CreateSectionHeader(panel, "字体与历史记录", -314)

    local fontSlider = CreateSlider(panel, "聊天字号 (10 ~ 28)", 10, 28, 1, 315, function(val)
        NS.db.fontSize = val
        NS.ApplyAllSettings()
    end)
    fontSlider:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -342)
    widgets.slider_fontSize = fontSlider

    local linesSlider = CreateSlider(panel, "历史消息缓存行数 (128 ~ 2000)", 128, 2000, 64, 315, function(val)
        NS.db.scrollbackLines = val
        NS.ApplyAllSettings()
    end)
    linesSlider:SetPoint("TOPLEFT", panel, "TOPLEFT", 365, -342)
    widgets.slider_scrollbackLines = linesSlider

    local copyNowBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    copyNowBtn:SetSize(160, 24)
    copyNowBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -396)
    copyNowBtn:SetText("立即复制当前聊天")
    copyNowBtn:SetScript("OnClick", function()
        if NS.OpenCopyChat then
            NS.OpenCopyChat()
        end
    end)

    local resetBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    resetBtn:SetSize(160, 24)
    resetBtn:SetPoint("LEFT", copyNowBtn, "RIGHT", 12, 0)
    resetBtn:SetText("恢复全部默认设置")
    resetBtn:SetScript("OnClick", function()
        if NS.SetEditBoxMoverShown then
            NS.SetEditBoxMoverShown(false)
        end
        NS.ResetDB()
        NS.RefreshConfigWindow("已恢复默认设置。")
    end)
end

local function BuildFilterTab(panel)
    CreateSectionHeader(panel, "消息过滤与防刷屏", -8)

    local items = {
        { key = "filterEnabled", label = "启用消息过滤总开关", col = 1, row = 1 },
        { key = "filterTrimRepeat", label = "压缩刷屏中的重复字句与符号", col = 2, row = 1 },
        { key = "filterBlacklistEnabled", label = "启用关键词黑名单", col = 1, row = 2 },
        { key = "filterBlocklistEnabled", label = "启用玩家屏蔽名单（突破50人上限）", col = 2, row = 2 },
        { key = "filterHideJoinLeave", label = "隐藏频道进入/离开提示", col = 1, row = 3 },
        { key = "filterBlockDND", label = "过滤勿扰 (DND) 自动刷屏", col = 2, row = 3 },
        { key = "filterApplyToSayYell", label = "黑名单/屏蔽名单同时作用于说/喊", col = 1, row = 4 },
        { key = "filterWhiteOnly", label = "仅显示命中白名单的消息（专注模式）", col = 2, row = 4 },
        { key = "filterForwardWhitelist", label = "白名单消息转发到指定聊天窗口", col = 1, row = 5 },
        { key = "filterForwardFlash", label = "转发白名单消息时闪烁标签提醒", col = 2, row = 5 },
    }

    for _, item in ipairs(items) do
        local x = (item.col == 1) and 20 or 365
        local y = -34 - (item.row - 1) * 26
        local cb = CreateCheckbox(panel, item.label, function(checked)
            NS.db[item.key] = checked
            NS.ApplyAllSettings()
        end)
        cb:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
        widgets["cb_" .. item.key] = cb
    end

    CreateSectionHeader(panel, "节流与转发参数", -180)

    local throttleSlider = CreateSlider(panel, "同人发言间隔节流秒数 (0=关闭, 0 ~ 60)", 0, 60, 1, 315, function(val)
        NS.db.filterThrottleSec = val
    end)
    throttleSlider:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -210)
    widgets.slider_filterThrottleSec = throttleSlider

    local forwardSlider = CreateSlider(panel, "白名单转发目标聊天窗口编号 (1 ~ 10)", 1, 10, 1, 315, function(val)
        NS.db.filterForwardFrame = val
    end)
    forwardSlider:SetPoint("TOPLEFT", panel, "TOPLEFT", 365, -210)
    widgets.slider_filterForwardFrame = forwardSlider

    local tipBox = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    tipBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -276)
    tipBox:SetSize(660, 100)
    tipBox:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    tipBox:SetBackdropColor(0.03, 0.05, 0.08, 0.85)
    tipBox:SetBackdropBorderColor(0.25, 0.35, 0.45, 0.9)

    local tipText = tipBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tipText:SetPoint("TOPLEFT", tipBox, "TOPLEFT", 14, -12)
    tipText:SetPoint("RIGHT", tipBox, "RIGHT", -14, 0)
    tipText:SetJustifyH("LEFT")
    tipText:SetText(
        "|cff44ddff使用提示：|r\n"
        .. "• 在聊天框中右键点击任意玩家名字，可直接选择 |cffff7755ForeverChatter: 屏蔽此玩家|r（账号全局共享，不受暴雪 50 人上限限制）。\n"
        .. "• 也可以使用斜杠命令 |cff88ccff/fchatter block 玩家名|r 快速拉黑，或切到「名单管理」页签增删黑/白名单。\n"
        .. "• 所有过滤逻辑已内置 12.x 机密值（Secret Values）安全保护，不会在副本或战斗中触发 Lua 报错。"
    )
end

local function BuildListTab(panel)
    CreateSectionHeader(panel, "黑名单 / 玩家屏蔽 / 白名单 / 手柄短语管理", -8)

    for i, mode in ipairs(LIST_MODES) do
        local btn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        btn:SetSize(158, 24)
        btn:SetPoint("TOPLEFT", panel, "TOPLEFT", 20 + (i - 1) * 168, -34)
        btn:SetText(mode.label)
        btn:SetScript("OnClick", function()
            activeListKey = mode.key
            RefreshManagedList()
        end)
        widgets["listModeBtn_" .. mode.key] = btn
    end

    local input = CreateFrame("EditBox", "ForeverChatterListInputBox", panel, "InputBoxTemplate")
    input:SetSize(416, 24)
    input:SetPoint("TOPLEFT", panel, "TOPLEFT", 24, -70)
    input:SetAutoFocus(false)

    local placeholder = input:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    placeholder:SetPoint("LEFT", input, "LEFT", 6, 0)
    placeholder:SetText("输入关键词...")
    widgets.listInputPlaceholder = placeholder

    input:SetScript("OnTextChanged", function(self)
        placeholder:SetShown(self:GetText() == "")
    end)
    input:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    local function SubmitInput()
        local val = NS.TrimString(input:GetText() or "")
        if val == "" then
            return
        end
        if NS.AddToList(NS.db[activeListKey], val) then
            input:SetText("")
            NS.RefreshConfigWindow("已添加到列表：" .. val)
        else
            NS.RefreshConfigWindow("该条目已存在或无效：" .. val)
        end
    end

    input:SetScript("OnEnterPressed", function(self)
        SubmitInput()
        self:ClearFocus()
    end)

    local addBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    addBtn:SetSize(116, 24)
    addBtn:SetPoint("LEFT", input, "RIGHT", 10, 0)
    addBtn:SetText("添加条目")
    addBtn:SetScript("OnClick", SubmitInput)

    local clearBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    clearBtn:SetSize(110, 24)
    clearBtn:SetPoint("LEFT", addBtn, "RIGHT", 8, 0)
    clearBtn:SetText("清空当前列表")
    clearBtn:SetScript("OnClick", function()
        NS.db[activeListKey] = {}
        NS.RefreshConfigWindow("已清空当前列表。")
    end)

    listCountText = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    listCountText:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -104)
    listCountText:SetText("")

    local listBox = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    listBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -124)
    listBox:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -20, 8)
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

    local scrollFrame = CreateFrame("ScrollFrame", "ForeverChatterListScrollFrame", listBox, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", listBox, "TOPLEFT", 6, -6)
    scrollFrame:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 6)

    listScrollChild = CreateFrame("Frame", nil, scrollFrame)
    listScrollChild:SetSize(628, 100)
    scrollFrame:SetScrollChild(listScrollChild)
end

local function BuildGamePadTab(panel)
    CreateSectionHeader(panel, "Forever 原生手柄聊天控制", -8)

    local items = {
        { key = "gamepadEnabled", label = "启用手柄聊天焦点控制", col = 1, row = 1 },
        { key = "gamepadExitInCombat", label = "进入战斗自动退出聊天焦点模式", col = 2, row = 1 },
        { key = "gamepadShowHints", label = "焦点模式显示底部按键提示条", col = 1, row = 2 },
    }

    for _, item in ipairs(items) do
        local x = (item.col == 1) and 20 or 365
        local y = -34 - (item.row - 1) * 26
        local cb = CreateCheckbox(panel, item.label, function(checked)
            NS.db[item.key] = checked
            if NS.UpdateGamePadVisuals then
                NS.UpdateGamePadVisuals()
            end
        end)
        cb:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
        widgets["cb_" .. item.key] = cb
    end

    CreateSectionHeader(panel, "滚动与大字阅读参数", -102)

    local zoomSlider = CreateSlider(panel, "大字阅读模式字号 (14 ~ 32)", 14, 32, 1, 315, function(val)
        NS.db.gamepadZoomFontSize = val
    end)
    zoomSlider:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -132)
    widgets.slider_gamepadZoomFontSize = zoomSlider

    local stepSlider = CreateSlider(panel, "十字键单次滚动行数 (1 ~ 10)", 1, 10, 1, 315, function(val)
        NS.db.gamepadScrollStep = val
    end)
    stepSlider:SetPoint("TOPLEFT", panel, "TOPLEFT", 365, -132)
    widgets.slider_gamepadScrollStep = stepSlider

    local pageSlider = CreateSlider(panel, "LT / RT 快速翻页行数 (5 ~ 25)", 5, 25, 1, 315, function(val)
        NS.db.gamepadPageStep = val
    end)
    pageSlider:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -184)
    widgets.slider_gamepadPageStep = pageSlider

    local testFocusBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    testFocusBtn:SetSize(158, 24)
    testFocusBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 365, -196)
    testFocusBtn:SetText("切换聊天焦点模式")
    testFocusBtn:SetScript("OnClick", function()
        if NS.ToggleGamePadFocus then
            NS.ToggleGamePadFocus()
            NS.RefreshConfigWindow()
        end
    end)

    local testPhraseBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    testPhraseBtn:SetSize(148, 24)
    testPhraseBtn:SetPoint("LEFT", testFocusBtn, "RIGHT", 10, 0)
    testPhraseBtn:SetText("预览快捷短语")
    testPhraseBtn:SetScript("OnClick", function()
        if NS.ToggleQuickPhrasePanel then
            NS.ToggleQuickPhrasePanel()
        end
    end)

    local guideBox = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    guideBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -242)
    guideBox:SetSize(660, 178)
    guideBox:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    guideBox:SetBackdropColor(0.03, 0.05, 0.08, 0.85)
    guideBox:SetBackdropBorderColor(0.25, 0.35, 0.45, 0.9)

    local guideText = guideBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    guideText:SetPoint("TOPLEFT", guideBox, "TOPLEFT", 14, -12)
    guideText:SetPoint("RIGHT", guideBox, "RIGHT", -14, 0)
    guideText:SetJustifyH("LEFT")
    guideText:SetText(
        "|cff44ddff如何绑定触发键：|r 打开 ESC → 按键设置 → |cff88ccffForeverChatter 聊天增强与手柄控制|r，为「切换手柄聊天焦点模式」绑定顺手的手柄组合键（也可使用宏 |cff88ccff/fchatter gp|r）。\n\n"
        .. "|cff44ddff聊天焦点模式内手柄键位：|r\n"
        .. "  • |cff88ccff十字键 ↑ / ↓|r ：逐行向上 / 向下滚动聊天记录\n"
        .. "  • |cff88ccffLT / RT|r ：快速整页翻动历史记录\n"
        .. "  • |cff88ccffLB / RB（或 ← / →）|r ：切换聊天标签页（综合 / 公会 / 队伍等）\n"
        .. "  • |cff88ccffY (PAD4)|r ：一键滚回最新消息底部\n"
        .. "  • |cff88ccffA (PAD1)|r ：呼出快捷短语面板（↑↓ 选择，A 发送，X 切频道，B 返回）\n"
        .. "  • |cff88ccffX (PAD3)|r ：切换大字阅读放大模式（远距离/掌机看字）\n"
        .. "  • |cff88ccffB (PAD2)|r ：退出焦点模式并立即归还全部手柄按键"
    )
end

local function CreateConfigWindow()
    if configFrame then
        return configFrame
    end

    local f = CreateFrame("Frame", "ForeverChatterConfigFrame", UIParent, "BackdropTemplate")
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
        table.insert(UISpecialFrames, "ForeverChatterConfigFrame")
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    title:SetText("|cff44ddffForeverChatter|r " .. NS.VERSION .. "  |cffaaaaaa聊天增强 · 消息过滤 · 手柄控制|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)

    -- 4 top tab buttons
    local tabTitles = { "聊天增强", "消息过滤", "名单管理", "手柄控制" }
    for i, label in ipairs(tabTitles) do
        local btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        btn:SetSize(158, 26)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", 20 + (i - 1) * 168, -44)
        btn:SetText(label)
        btn:SetScript("OnClick", function()
            SelectTab(i)
        end)
        tabButtons[i] = btn

        local panel = CreateFrame("Frame", nil, f)
        panel:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -76)
        panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 56)
        panel:Hide()
        tabPanels[i] = panel
    end

    BuildEnhanceTab(tabPanels[1])
    BuildFilterTab(tabPanels[2])
    BuildListTab(tabPanels[3])
    BuildGamePadTab(tabPanels[4])

    statusText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 20)
    statusText:SetPoint("RIGHT", f, "BOTTOMRIGHT", -130, 20)
    statusText:SetJustifyH("LEFT")

    local closeFooterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeFooterBtn:SetSize(96, 26)
    closeFooterBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 14)
    closeFooterBtn:SetText("关闭")
    closeFooterBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    f:SetScript("OnShow", function()
        NS.RefreshConfigWindow()
    end)

    configFrame = f
    SelectTab(1)
    return f
end

function NS.RefreshConfigWindow(statusOverride)
    if not configFrame or not NS.db then
        return
    end
    local db = NS.db

    for key, cb in pairs(widgets) do
        if type(key) == "string" and key:sub(1, 3) == "cb_" then
            local field = key:sub(4)
            cb:SetChecked(db[field] and true or false)
        end
    end

    if widgets.slider_fontSize then widgets.slider_fontSize:SetValueSilent(db.fontSize or 14) end
    if widgets.slider_scrollbackLines then widgets.slider_scrollbackLines:SetValueSilent(db.scrollbackLines or 500) end
    if widgets.slider_filterThrottleSec then widgets.slider_filterThrottleSec:SetValueSilent(db.filterThrottleSec or 10) end
    if widgets.slider_filterForwardFrame then widgets.slider_filterForwardFrame:SetValueSilent(db.filterForwardFrame or 2) end
    if widgets.slider_gamepadZoomFontSize then widgets.slider_gamepadZoomFontSize:SetValueSilent(db.gamepadZoomFontSize or 18) end
    if widgets.slider_gamepadScrollStep then widgets.slider_gamepadScrollStep:SetValueSilent(db.gamepadScrollStep or 3) end
    if widgets.slider_gamepadPageStep then widgets.slider_gamepadPageStep:SetValueSilent(db.gamepadPageStep or 10) end

    local curPos = NS.NormalizeEditBoxPosition and NS.NormalizeEditBoxPosition(db.editBoxPosition) or (db.editBoxPosition or "bottom")
    for _, mode in ipairs(EDITBOX_POS_MODES) do
        local btn = widgets["editBoxPosBtn_" .. mode.key]
        if btn then
            if mode.key == curPos then
                btn:Disable()
            else
                btn:Enable()
            end
        end
    end

    local moverShown = NS.IsEditBoxMoverShown and NS.IsEditBoxMoverShown() or false
    if widgets.btn_editBoxMover then
        widgets.btn_editBoxMover:SetText(moverShown and "锁定输入框位置" or "解锁拖动输入框")
    end
    if widgets.btn_editBoxResetPos then
        if curPos == "free" then
            widgets.btn_editBoxResetPos:Enable()
        else
            widgets.btn_editBoxResetPos:Disable()
        end
    end
    if widgets.editBoxPosHint then
        if moverShown then
            widgets.editBoxPosHint:SetText("|cff44ff88已解锁：拖动定位条调整位置，右键或点锁定保存|r")
        elseif curPos == "free" then
            local fp = db.editBoxFreePos or NS.DEFAULTS.editBoxFreePos
            widgets.editBoxPosHint:SetText(string.format("当前：|cff44ddff自由拖动|r（X:%d, Y:%d）", fp.x or 0, fp.y or -180))
        else
            widgets.editBoxPosHint:SetText("当前：|cff44ddff" .. GetEditBoxPositionLabel(curPos) .. "|r")
        end
    end

    if activeTab == 3 then
        RefreshManagedList()
    end

    if statusText then
        if statusOverride then
            statusText:SetText("|cff44ff88" .. statusOverride .. "|r")
        else
            statusText:SetText(string.format(
                "过滤：%s（已拦截 |cffff8866%d|r / 压缩 |cff88ccff%d|r） | 手柄：%s",
                db.filterEnabled and "|cff44ff88开启|r" or "|cffff6666关闭|r",
                NS.stats.blockedCount,
                NS.stats.trimmedCount,
                NS.IsGamePadEnabled() and "|cff44ff88已启用|r" or "|cffaaaaaa未启用|r"
            ))
        end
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

function NS.RegisterBlizzardOptionsShortcut()
    if not Settings or not Settings.RegisterCanvasLayoutCategory then
        return
    end
    local panel = CreateFrame("Frame")
    panel.name = "ForeverChatter"

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Chatter " .. NS.VERSION)

    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    desc:SetWidth(520)
    desc:SetJustifyH("LEFT")
    desc:SetText("适用于《魔兽世界：无限》（Forever）的聊天增强、消息过滤与原生手柄聊天控制插件。点击下方按钮打开独立宽屏配置窗口，或输入 /fchatter /fchat。")

    local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBtn:SetSize(180, 28)
    openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
    openBtn:SetText("打开 ForeverChatter 配置窗口")
    openBtn:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then
            HideUIPanel(SettingsPanel)
        end
        NS.ToggleConfigWindow()
    end)

    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, "ForeverChatter")
    if ok and category then
        pcall(Settings.RegisterAddOnCategory, category)
    end
end
