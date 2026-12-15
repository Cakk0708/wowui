local _, NS = ...

local focusActive = false
local phrasePanelActive = false
local phraseSelectedIndex = 1
local zoomActive = false
local zoomedFrame = nil
local savedZoomSize = nil

local inputFrame = nil
local focusBorder = nil
local hintBar = nil
local phraseFrame = nil
local phraseRows = {}

local CHANNEL_CYCLE = {
    { key = "AUTO", label = "智能(队/团/说)" },
    { key = "PARTY", label = "小队" },
    { key = "RAID", label = "团队" },
    { key = "GUILD", label = "公会" },
    { key = "SAY", label = "说" },
}
local phraseChannelIndex = 1

function NS.IsGamePadFocusActive()
    return focusActive
end

function NS.IsGamePadZoomActive(cf)
    if not zoomActive then
        return false
    end
    if cf then
        return cf == zoomedFrame
    end
    return true
end

local function GetDockedChatFrames()
    local frames = {}
    if GENERAL_CHAT_DOCK and GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES then
        for _, cf in ipairs(GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES) do
            if cf then
                table.insert(frames, cf)
            end
        end
    end
    if #frames == 0 then
        NS.ForEachChatFrame(function(cf)
            if cf and (not cf.IsShown or cf:IsShown() or cf == DEFAULT_CHAT_FRAME) then
                table.insert(frames, cf)
            end
        end)
    end
    return frames
end

local function CycleChatTab(delta)
    local frames = GetDockedChatFrames()
    if #frames <= 1 then
        return
    end
    local current = NS.GetActiveChatFrame()
    local curIdx = 1
    for i, cf in ipairs(frames) do
        if cf == current then
            curIdx = i
            break
        end
    end
    local nextIdx = ((curIdx - 1 + delta) % #frames) + 1
    local target = frames[nextIdx]
    if target then
        if FCF_SelectDockFrame then
            pcall(FCF_SelectDockFrame, target)
        elseif target.Show then
            target:Show()
        end
        if NS.UpdateGamePadVisuals then
            NS.UpdateGamePadVisuals()
        end
    end
end

local function ScrollActiveChat(lines)
    local cf = NS.GetActiveChatFrame()
    if not cf then
        return
    end
    local count = math.abs(lines)
    for _ = 1, count do
        if lines > 0 then
            if cf.ScrollUp then cf:ScrollUp() end
        else
            if cf.ScrollDown then cf:ScrollDown() end
        end
    end
end

local function ScrollActiveToBottom()
    local cf = NS.GetActiveChatFrame()
    if cf and cf.ScrollToBottom then
        cf:ScrollToBottom()
    end
end

local function ResolveSendChannel()
    local entry = CHANNEL_CYCLE[phraseChannelIndex] or CHANNEL_CYCLE[1]
    if entry.key ~= "AUTO" then
        return entry.key, entry.label
    end
    if IsInRaid and IsInRaid() then
        return "RAID", "团队(自动)"
    end
    if IsInGroup and IsInGroup() then
        return "PARTY", "小队(自动)"
    end
    if IsInGuild and IsInGuild() then
        return "GUILD", "公会(自动)"
    end
    return "SAY", "说(自动)"
end

local function SendSelectedQuickPhrase()
    local db = NS.db or NS.DEFAULTS
    local phrases = db.quickPhrases or {}
    local text = phrases[phraseSelectedIndex]
    if not text or text == "" then
        return false
    end
    local chatType = ResolveSendChannel()
    NS.SendChat(text, chatType)
    NS.Debug("手柄发送快捷短语 [" .. chatType .. "]: " .. text)
    return true
end

local function RestoreZoom()
    if not zoomActive then
        return
    end
    local cf = zoomedFrame
    zoomActive = false
    zoomedFrame = nil
    if cf then
        if NS.ApplyFontToChatFrame then
            NS.ApplyFontToChatFrame(cf)
        end
        if savedZoomSize and cf.SetSize and not (InCombatLockdown and InCombatLockdown()) then
            pcall(cf.SetSize, cf, savedZoomSize.w, savedZoomSize.h)
        end
    end
    savedZoomSize = nil
end

function NS.ToggleGamePadZoom()
    local cf = NS.GetActiveChatFrame()
    if not cf then
        return false
    end
    if zoomActive then
        RestoreZoom()
        NS.UpdateGamePadVisuals()
        return false
    end
    local db = NS.db or NS.DEFAULTS
    zoomActive = true
    zoomedFrame = cf
    if cf.GetWidth and cf.GetHeight then
        local w, h = cf:GetWidth(), cf:GetHeight()
        if w and h and w > 0 and h > 0 then
            savedZoomSize = { w = w, h = h }
            if cf.SetSize and not (InCombatLockdown and InCombatLockdown()) then
                pcall(cf.SetSize, cf, math.min(w + 120, 760), math.min(h + 110, 480))
            end
        end
    end
    if NS.ApplyFontToChatFrame then
        NS.ApplyFontToChatFrame(cf, db.gamepadZoomFontSize or 18)
    end
    NS.UpdateGamePadVisuals()
    return true
end

local function EnsureVisualFrames()
    if not CreateFrame or not UIParent then
        return
    end

    if not focusBorder then
        local b = CreateFrame("Frame", "ForeverChatterGamePadFocusBorder", UIParent, "BackdropTemplate")
        b:SetFrameStrata("HIGH")
        b:EnableMouse(false)
        b:SetBackdrop({
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 16,
        })
        b:SetBackdropBorderColor(0.25, 0.85, 1.0, 0.95)
        b:Hide()
        focusBorder = b
    end

    if not hintBar then
        local h = CreateFrame("Frame", "ForeverChatterGamePadHintBar", UIParent, "BackdropTemplate")
        h:SetSize(560, 28)
        h:SetFrameStrata("HIGH")
        h:EnableMouse(false)
        h:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 16,
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        h:SetBackdropColor(0.04, 0.08, 0.13, 0.92)
        h:SetBackdropBorderColor(0.25, 0.75, 0.95, 0.9)

        local txt = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("CENTER", h, "CENTER", 0, 0)
        h.text = txt
        h:Hide()
        hintBar = h
    end

    if not phraseFrame then
        local p = CreateFrame("Frame", "ForeverChatterQuickPhraseFrame", UIParent, "BackdropTemplate")
        p:SetSize(340, 290)
        p:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        p:SetFrameStrata("DIALOG")
        p:SetClampedToScreen(true)
        p:SetMovable(true)
        p:EnableMouse(true)
        p:RegisterForDrag("LeftButton")
        p:SetScript("OnDragStart", p.StartMoving)
        p:SetScript("OnDragStop", p.StopMovingOrSizing)
        p:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 32,
            edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        p:SetBackdropColor(0.05, 0.08, 0.12, 0.96)
        p:SetBackdropBorderColor(0.28, 0.78, 0.96, 0.95)
        p:Hide()

        if UISpecialFrames then
            table.insert(UISpecialFrames, "ForeverChatterQuickPhraseFrame")
        end

        local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", p, "TOPLEFT", 16, -12)
        title:SetText("|cff44ddffForeverChatter|r 快捷短语")

        local channelTag = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        channelTag:SetPoint("TOPRIGHT", p, "TOPRIGHT", -16, -14)
        p.channelTag = channelTag

        local footer = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footer:SetPoint("BOTTOM", p, "BOTTOM", 0, 12)
        footer:SetText("|cff88ccff[↑↓]|r 选择  |cff88ccff[A]|r 发送  |cff88ccff[X]|r 切频道  |cff88ccff[B]|r 返回")
        p.footer = footer

        phraseFrame = p
    end
end

local function RefreshPhrasePanel()
    EnsureVisualFrames()
    if not phraseFrame then
        return
    end
    local db = NS.db or NS.DEFAULTS
    local phrases = db.quickPhrases or {}
    if #phrases == 0 then
        phraseSelectedIndex = 1
    else
        if phraseSelectedIndex < 1 then phraseSelectedIndex = #phrases end
        if phraseSelectedIndex > #phrases then phraseSelectedIndex = 1 end
    end

    local _, chLabel = ResolveSendChannel()
    phraseFrame.channelTag:SetText("频道: |cff44ff88" .. chLabel .. "|r")

    local visibleMax = math.min(#phrases, 8)
    for i = 1, visibleMax do
        local row = phraseRows[i]
        if not row then
            row = CreateFrame("Button", nil, phraseFrame, "BackdropTemplate")
            row:SetSize(306, 26)
            row:SetPoint("TOPLEFT", phraseFrame, "TOPLEFT", 17, -36 - (i - 1) * 28)
            row:SetBackdrop({
                bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
            })
            local txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            txt:SetPoint("LEFT", row, "LEFT", 10, 0)
            txt:SetPoint("RIGHT", row, "RIGHT", -10, 0)
            txt:SetJustifyH("LEFT")
            row.text = txt
            row:SetScript("OnClick", function()
                phraseSelectedIndex = i
                SendSelectedQuickPhrase()
                NS.CloseQuickPhrasePanel()
            end)
            phraseRows[i] = row
        end
        row.text:SetText(string.format("%d. %s", i, phrases[i]))
        if i == phraseSelectedIndex then
            row:SetBackdropColor(0.16, 0.42, 0.62, 0.9)
            row.text:SetTextColor(1, 1, 1)
        else
            row:SetBackdropColor(0.08, 0.11, 0.16, 0.65)
            row.text:SetTextColor(0.82, 0.86, 0.92)
        end
        row:Show()
    end
    for i = visibleMax + 1, #phraseRows do
        phraseRows[i]:Hide()
    end
end

function NS.UpdateGamePadVisuals()
    EnsureVisualFrames()
    if not focusBorder or not hintBar then
        return
    end
    if not focusActive then
        focusBorder:Hide()
        hintBar:Hide()
        return
    end

    local cf = NS.GetActiveChatFrame()
    if cf then
        focusBorder:ClearAllPoints()
        focusBorder:SetPoint("TOPLEFT", cf, "TOPLEFT", -8, 8)
        focusBorder:SetPoint("BOTTOMRIGHT", cf, "BOTTOMRIGHT", 8, -8)
        focusBorder:Show()

        if NS.db and NS.db.gamepadShowHints then
            hintBar:ClearAllPoints()
            hintBar:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -6, -8)
            local zoomLabel = zoomActive and "还原字号" or "大字阅读"
            hintBar.text:SetText(
                "|cff44ddff[聊天焦点]|r  |cff88ccff[LB/RB]|r 切标签  |cff88ccff[↑↓]|r 滚动  |cff88ccff[LT/RT]|r 翻页  |cff88ccff[Y]|r 置底  |cff88ccff[A]|r 短语  |cff88ccff[X]|r "
                .. zoomLabel .. "  |cff88ccff[B]|r 退出"
            )
            hintBar:Show()
        else
            hintBar:Hide()
        end
    end
end

function NS.OpenQuickPhrasePanel()
    EnsureVisualFrames()
    phrasePanelActive = true
    RefreshPhrasePanel()
    if phraseFrame then
        phraseFrame:Show()
    end
end

function NS.CloseQuickPhrasePanel()
    phrasePanelActive = false
    if phraseFrame then
        phraseFrame:Hide()
    end
end

function NS.ToggleQuickPhrasePanel()
    if phrasePanelActive then
        NS.CloseQuickPhrasePanel()
    else
        NS.OpenQuickPhrasePanel()
    end
end

function NS.HandleGamePadButton(button)
    if not focusActive then
        return false
    end
    local db = NS.db or NS.DEFAULTS

    if phrasePanelActive then
        local phrases = db.quickPhrases or {}
        if button == "PADDUP" or button == "PADLSTICKUP" then
            phraseSelectedIndex = phraseSelectedIndex - 1
            if phraseSelectedIndex < 1 then phraseSelectedIndex = math.max(1, #phrases) end
            RefreshPhrasePanel()
            return true
        elseif button == "PADDDOWN" or button == "PADLSTICKDOWN" then
            phraseSelectedIndex = phraseSelectedIndex + 1
            if phraseSelectedIndex > #phrases then phraseSelectedIndex = 1 end
            RefreshPhrasePanel()
            return true
        elseif button == "PAD1" then
            SendSelectedQuickPhrase()
            NS.CloseQuickPhrasePanel()
            return true
        elseif button == "PAD3" then
            phraseChannelIndex = (phraseChannelIndex % #CHANNEL_CYCLE) + 1
            RefreshPhrasePanel()
            return true
        elseif button == "PAD2" then
            NS.CloseQuickPhrasePanel()
            return true
        end
        return true
    end

    if button == "PADDUP" then
        ScrollActiveChat(db.gamepadScrollStep or 3)
        return true
    elseif button == "PADDDOWN" then
        ScrollActiveChat(-(db.gamepadScrollStep or 3))
        return true
    elseif button == "PADLTRIGGER" then
        ScrollActiveChat(db.gamepadPageStep or 10)
        return true
    elseif button == "PADRTRIGGER" then
        ScrollActiveChat(-(db.gamepadPageStep or 10))
        return true
    elseif button == "PAD4" then
        ScrollActiveToBottom()
        return true
    elseif button == "PADLSHOULDER" or button == "PADDLEFT" then
        CycleChatTab(-1)
        return true
    elseif button == "PADRSHOULDER" or button == "PADDRIGHT" then
        CycleChatTab(1)
        return true
    elseif button == "PAD1" then
        NS.OpenQuickPhrasePanel()
        return true
    elseif button == "PAD3" then
        NS.ToggleGamePadZoom()
        return true
    elseif button == "PAD2" then
        NS.ExitGamePadFocus()
        return true
    end

    return false
end

function NS.EnterGamePadFocus()
    local db = NS.db or NS.DEFAULTS
    if not db.gamepadEnabled then
        NS.Print("手柄聊天控制已在设置中关闭。")
        return false
    end
    if db.gamepadExitInCombat and InCombatLockdown and InCombatLockdown() then
        NS.Print("战斗中无法进入手柄聊天焦点模式。")
        return false
    end

    focusActive = true
    if inputFrame then
        inputFrame:Show()
        if inputFrame.EnableGamePadButton then
            pcall(inputFrame.EnableGamePadButton, inputFrame, true)
        end
    end
    NS.UpdateGamePadVisuals()
    NS.Debug("已进入手柄聊天焦点模式")
    return true
end

function NS.ExitGamePadFocus(silent)
    if not focusActive and not phrasePanelActive and not zoomActive then
        return false
    end
    focusActive = false
    NS.CloseQuickPhrasePanel()
    RestoreZoom()
    if inputFrame then
        if inputFrame.EnableGamePadButton then
            pcall(inputFrame.EnableGamePadButton, inputFrame, false)
        end
        inputFrame:Hide()
    end
    NS.UpdateGamePadVisuals()
    if not silent then
        NS.Debug("已退出手柄聊天焦点模式")
    end
    return true
end

function NS.ToggleGamePadFocus()
    if focusActive then
        return NS.ExitGamePadFocus()
    else
        return NS.EnterGamePadFocus()
    end
end

ForeverChatterAPI.ToggleGamePadFocus = NS.ToggleGamePadFocus

function NS.InitGamePadChat()
    if inputFrame or not CreateFrame then
        return
    end

    inputFrame = CreateFrame("Frame", "ForeverChatterGamePadInputFrame", UIParent)
    inputFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    inputFrame:Hide()
    inputFrame:SetScript("OnGamePadButtonDown", function(_, button)
        NS.HandleGamePadButton(button)
    end)

    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    eventFrame:RegisterEvent("GAME_PAD_ACTIVE_CHANGED")
    eventFrame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            if focusActive and NS.db and NS.db.gamepadExitInCombat then
                NS.ExitGamePadFocus(true)
            end
        elseif event == "GAME_PAD_ACTIVE_CHANGED" then
            if focusActive then
                NS.UpdateGamePadVisuals()
            end
        end
    end)
end
