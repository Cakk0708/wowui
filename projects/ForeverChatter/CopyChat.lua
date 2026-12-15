local _, NS = ...

local copyFrame = nil
local urlFrame = nil

local function StripEscapeCodes(text)
    if type(text) ~= "string" then
        return ""
    end
    local s = text
    -- Preserve readable link text inside |H...|h[Text]|h
    s = s:gsub("|H[^|]+|h(.-)|h", "%1")
    -- Remove texture tags |T...|t and atlas tags |A...|a
    s = s:gsub("|T.-|t", "")
    s = s:gsub("|A.-|a", "")
    -- Remove color codes
    s = s:gsub("|c%x%x%x%x%x%x%x%x", "")
    s = s:gsub("|r", "")
    -- Unescape double pipes
    s = s:gsub("||", "|")
    return s
end

NS.StripEscapeCodes = StripEscapeCodes

function NS.CollectChatLines(chatFrame)
    local lines = {}
    if not chatFrame or not chatFrame.GetNumMessages or not chatFrame.GetMessageInfo then
        return lines
    end
    local okCount, num = pcall(chatFrame.GetNumMessages, chatFrame)
    if not okCount or type(num) ~= "number" or num <= 0 then
        return lines
    end
    for i = 1, num do
        local okMsg, msg = pcall(chatFrame.GetMessageInfo, chatFrame, i)
        if okMsg then
            local safe = NS.SafeText(msg)
            if safe and safe ~= "" then
                table.insert(lines, StripEscapeCodes(safe))
            end
        end
    end
    return lines
end

local function CreateCopyWindow()
    if copyFrame then
        return copyFrame
    end

    local f = CreateFrame("Frame", "ForeverChatterCopyFrame", UIParent, "BackdropTemplate")
    f:SetSize(640, 420)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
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
    f:SetBackdropBorderColor(0.35, 0.55, 0.72, 0.95)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "ForeverChatterCopyFrame")
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    title:SetText("|cff44ddffForeverChatter|r - 聊天记录复制")

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPRIGHT", f, "TOPRIGHT", -42, -18)
    hint:SetText("|cffaaaaaa全选后按 Ctrl+C / Cmd+C 复制，按 ESC 关闭|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)

    local scrollBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    scrollBox:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -42)
    scrollBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 48)
    scrollBox:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    scrollBox:SetBackdropColor(0.03, 0.04, 0.06, 0.9)
    scrollBox:SetBackdropBorderColor(0.25, 0.35, 0.45, 0.9)

    local scrollFrame = CreateFrame("ScrollFrame", "ForeverChatterCopyScrollFrame", scrollBox, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", scrollBox, "TOPLEFT", 8, -8)
    scrollFrame:SetPoint("BOTTOMRIGHT", scrollBox, "BOTTOMRIGHT", -28, 8)

    local editBox = CreateFrame("EditBox", "ForeverChatterCopyEditBox", scrollFrame)
    editBox:SetMultiLine(true)
    editBox:SetMaxLetters(99999)
    editBox:EnableMouse(true)
    editBox:SetAutoFocus(false)
    editBox:SetFontObject(ChatFontNormal)
    editBox:SetWidth(568)
    editBox:SetHeight(320)
    editBox:SetScript("OnEscapePressed", function()
        f:Hide()
    end)
    scrollFrame:SetScrollChild(editBox)

    local selectAllBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    selectAllBtn:SetSize(110, 26)
    selectAllBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 14)
    selectAllBtn:SetText("全选文本")
    selectAllBtn:SetScript("OnClick", function()
        editBox:SetFocus()
        editBox:HighlightText()
    end)

    local footerClose = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    footerClose:SetSize(96, 26)
    footerClose:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 14)
    footerClose:SetText("关闭")
    footerClose:SetScript("OnClick", function()
        f:Hide()
    end)

    f.editBox = editBox
    f.scrollFrame = scrollFrame
    copyFrame = f
    return f
end

function NS.OpenCopyChat(chatFrame)
    local target = chatFrame or NS.GetActiveChatFrame()
    local lines = NS.CollectChatLines(target)
    local f = CreateCopyWindow()
    local content = table.concat(lines, "\n")
    if content == "" then
        content = "(当前聊天窗口暂无可复制的文本记录)"
    end
    f.editBox:SetText(content)
    f:Show()
    f.editBox:SetFocus()
    f.editBox:HighlightText()
    if f.scrollFrame and f.scrollFrame.SetVerticalScroll then
        f.scrollFrame:SetVerticalScroll(0)
    end
end

local function CreateUrlWindow()
    if urlFrame then
        return urlFrame
    end

    local f = CreateFrame("Frame", "ForeverChatterUrlCopyFrame", UIParent, "BackdropTemplate")
    f:SetSize(460, 122)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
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
    f:SetBackdropBorderColor(0.35, 0.55, 0.72, 0.95)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "ForeverChatterUrlCopyFrame")
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
    title:SetText("|cff44ddffForeverChatter|r - 复制网址（按 Ctrl+C / Cmd+C）")

    local editBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    editBox:SetSize(424, 24)
    editBox:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -42)
    editBox:SetAutoFocus(false)
    editBox:SetScript("OnEscapePressed", function()
        f:Hide()
    end)
    editBox:SetScript("OnEnterPressed", function()
        f:Hide()
    end)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeBtn:SetSize(90, 24)
    closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 14)
    closeBtn:SetText("关闭")
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    f.editBox = editBox
    urlFrame = f
    return f
end

function NS.OpenUrlCopy(url)
    if not url or url == "" then
        return
    end
    local f = CreateUrlWindow()
    f.editBox:SetText(url)
    f:Show()
    f.editBox:SetFocus()
    f.editBox:HighlightText()
end

ForeverChatterAPI.OpenCopyChat = NS.OpenCopyChat
