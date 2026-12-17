local _, NS = ...

local hookedFrames = {}
local hiddenTracked = {}
local origEditBoxPoints = {}
local hookedEditBoxes = {}
local editBoxToChatFrame = {}
local editBoxMover = nil
local urlFilterRegistered = false
local itemRefHooked = false
local chatEditHeaderHooked = false

local LINK_HOVER_TYPES = {
    item = true,
    spell = true,
    enchant = true,
    quest = true,
    talent = true,
    glyph = true,
    achievement = true,
    instancelock = true,
    currency = true,
    battlepet = true,
}

local STICKY_TYPES = {
    "SAY",
    "YELL",
    "PARTY",
    "PARTY_LEADER",
    "RAID",
    "RAID_LEADER",
    "GUILD",
    "OFFICER",
    "WHISPER",
    "CHANNEL",
    "INSTANCE_CHAT",
    "INSTANCE_CHAT_LEADER",
}

local CLASS_COLOR_GROUPS = {
    "SAY",
    "YELL",
    "GUILD",
    "OFFICER",
    "WHISPER",
    "PARTY",
    "PARTY_LEADER",
    "RAID",
    "RAID_LEADER",
    "RAID_WARNING",
    "INSTANCE_CHAT",
    "INSTANCE_CHAT_LEADER",
    "CHANNEL1",
    "CHANNEL2",
    "CHANNEL3",
    "CHANNEL4",
    "CHANNEL5",
    "CHANNEL6",
    "CHANNEL7",
    "CHANNEL8",
    "CHANNEL9",
    "CHANNEL10",
}

local URL_EVENTS = {
    "CHAT_MSG_SAY",
    "CHAT_MSG_YELL",
    "CHAT_MSG_GUILD",
    "CHAT_MSG_OFFICER",
    "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER",
    "CHAT_MSG_WHISPER",
    "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_BN_WHISPER",
    "CHAT_MSG_BN_WHISPER_INFORM",
    "CHAT_MSG_CHANNEL",
}

-- Short channel replacement table (CN + EN friendly)
local CHANNEL_SHORT_MAP = {
    ["大脚世界频道"] = "世",
    ["世界频道"] = "世",
    ["寻求组队"] = "寻",
    ["综合"] = "综",
    ["交易"] = "交",
    ["本地防务"] = "防",
    ["世界防务"] = "世防",
    ["公会招募"] = "招",
    ["General"] = "Gen",
    ["Trade"] = "Trd",
    ["LookingForGroup"] = "LFG",
    ["LocalDefense"] = "Def",
}

local function AbbreviateChannelLabel(numStr, nameStr)
    local cleanName = nameStr:gsub("%s*%-%s*.*$", "")
    for full, short in pairs(CHANNEL_SHORT_MAP) do
        if cleanName == full or cleanName:sub(1, #full) == full then
            return string.format("|h[%s.%s]|h", numStr, short)
        end
    end
    return string.format("|h[%s]|h", numStr)
end

function NS.FormatChatMessage(text)
    local safe = NS.SafeText(text)
    if not safe or safe == "" then
        return text
    end
    local db = NS.db or NS.DEFAULTS
    local result = safe

    if db.shortChannels then
        -- Numbered channels: |Hchannel:channel:1|h[1. 综合 - 奥格瑞玛]|h
        result = result:gsub("|h%[(%d+)%.%s*([^%]]+)%]|h", AbbreviateChannelLabel)
        -- Named built-in channels
        result = result:gsub("|h%[公会%]|h", "|h[会]|h")
        result = result:gsub("|h%[官员%]|h", "|h[官]|h")
        result = result:gsub("|h%[小队%]|h", "|h[队]|h")
        result = result:gsub("|h%[小队队长%]|h", "|h[队长]|h")
        result = result:gsub("|h%[团队%]|h", "|h[团]|h")
        result = result:gsub("|h%[团队领袖%]|h", "|h[团长]|h")
        result = result:gsub("|h%[团队警报%]|h", "|h[警报]|h")
        result = result:gsub("|h%[副本%]|h", "|h[副]|h")
        result = result:gsub("|h%[副本领袖%]|h", "|h[副长]|h")
        result = result:gsub("|h%[Guild%]|h", "|h[G]|h")
        result = result:gsub("|h%[Party%]|h", "|h[P]|h")
        result = result:gsub("|h%[Raid%]|h", "|h[R]|h")
        result = result:gsub("|h%[Instance%]|h", "|h[I]|h")
    end

    if db.timestamps then
        local fmt = db.timestampFormat or "[%H:%M] "
        if fmt ~= "" and not result:match("^|cff%x%x%x%x%x%x%[%d%d:%d%d") and not result:match("^%[%d%d:%d%d") then
            local ok, stamp = pcall(date, fmt)
            if ok and type(stamp) == "string" then
                result = "|cff8899aa" .. stamp .. "|r" .. result
            end
        end
    end

    return result
end

function NS.HighlightUrls(msg)
    local safe = NS.SafeText(msg)
    if not safe or safe == "" then
        return msg, false
    end
    if safe:find("|Hfchatterurl:", 1, true) then
        return safe, false
    end

    local changed = false
    local out = safe:gsub("(https?://[%w%-%._~:/%?#%[%]@!$&'()*+,;=%%]+)", function(url)
        changed = true
        return "|cff55bbff|Hfchatterurl:" .. url .. "|h[" .. url .. "]|h|r"
    end)

    if not changed then
        out = out:gsub("(%f[%w]www%.[%w%-]+%.[%w%-%._~:/%?#%[%]@!$&'()*+,;=%%]+)", function(url)
            changed = true
            return "|cff55bbff|Hfchatterurl:" .. url .. "|h[" .. url .. "]|h|r"
        end)
    end

    return out, changed
end

local function UrlMessageFilter(_, _, msg, ...)
    if not NS.db or not NS.db.urlCopy then
        return false
    end
    local out, changed = NS.HighlightUrls(msg)
    if changed then
        return false, out, ...
    end
    return false
end

local function SetTrackedHidden(frame, shouldHide)
    if not frame then
        return
    end
    if not hiddenTracked[frame] then
        hiddenTracked[frame] = true
        if frame.HookScript then
            frame:HookScript("OnShow", function(self)
                if NS.db and NS.db.hideButtons then
                    self:Hide()
                end
            end)
        end
    end
    if shouldHide then
        frame:Hide()
    else
        frame:Show()
    end
end

local function EnsureCopyButton(cf, index)
    if index == 2 then
        return
    end
    if not cf._chatterCopyBtn then
        local btn = CreateFrame("Button", nil, cf)
        btn:SetSize(22, 18)
        btn:SetPoint("TOPRIGHT", cf, "TOPRIGHT", -2, -2)
        btn:SetAlpha(0.25)

        local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("CENTER", btn, "CENTER", 0, 0)
        label:SetText("|cff88ccff复|r")
        btn.label = label

        btn:SetScript("OnEnter", function(self)
            self:SetAlpha(1)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetText("点击复制当前聊天窗口记录")
                GameTooltip:Show()
            end
        end)
        btn:SetScript("OnLeave", function(self)
            self:SetAlpha(0.25)
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        btn:SetScript("OnClick", function()
            NS.OpenCopyChat(cf)
        end)
        cf._chatterCopyBtn = btn
    end
    cf._chatterCopyBtn:SetShown(NS.db.copyButton and true or false)
end

local function HookChatFrameOnce(cf, index)
    if hookedFrames[cf] then
        return
    end
    hookedFrames[cf] = true

    -- Safe AddMessage wrapper (skip Combat Log ChatFrame2)
    if index ~= 2 and cf.AddMessage then
        local origAddMessage = cf.AddMessage
        cf.AddMessage = function(self, text, ...)
            local formatted = NS.FormatChatMessage(text)
            return origAddMessage(self, formatted, ...)
        end
    end

    -- Mouse wheel scroll enhancement
    if cf.SetScript and cf.EnableMouseWheel then
        cf:EnableMouseWheel(true)
        cf:HookScript("OnMouseWheel", function(self, delta)
            if not NS.db or not NS.db.mouseWheelScroll then
                return
            end
            if IsControlKeyDown and IsControlKeyDown() then
                if delta > 0 then
                    if self.ScrollToTop then self:ScrollToTop() end
                else
                    if self.ScrollToBottom then self:ScrollToBottom() end
                end
            elseif IsShiftKeyDown and IsShiftKeyDown() then
                if delta > 0 then
                    if self.PageUp then self:PageUp() end
                else
                    if self.PageDown then self:PageDown() end
                end
            else
                if delta > 0 then
                    if self.ScrollUp then self:ScrollUp() end
                else
                    if self.ScrollDown then self:ScrollDown() end
                end
            end
        end)
    end

    -- Hover link preview
    if cf.HookScript then
        cf:HookScript("OnHyperlinkEnter", function(self, linkData)
            if not NS.db or not NS.db.linkHover or not GameTooltip then
                return
            end
            local safe = NS.SafeText(linkData)
            if not safe then
                return
            end
            local linkType = safe:match("^([^:]+):")
            if linkType and LINK_HOVER_TYPES[linkType] then
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                pcall(GameTooltip.SetHyperlink, GameTooltip, safe)
                GameTooltip:Show()
            end
        end)
        cf:HookScript("OnHyperlinkLeave", function()
            if NS.db and NS.db.linkHover and GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end
end

local function GetChatEditBox(cf, index)
    if cf and cf.editBox then
        return cf.editBox
    end
    return _G["ChatFrame" .. index .. "EditBox"]
end

local function GetEffectiveEditBoxPosition(db)
    if db and db.editBoxPosition then
        if NS.NormalizeEditBoxPosition then
            return NS.NormalizeEditBoxPosition(db.editBoxPosition)
        end
        return db.editBoxPosition
    end
    if db and db.editBoxOnTop then
        return "top"
    end
    return "bottom"
end

local function SaveOriginalEditBoxPoints(editBox)
    if origEditBoxPoints[editBox] then
        return
    end
    local pts = {}
    if editBox.GetNumPoints and editBox.GetPoint then
        local okNum, num = pcall(editBox.GetNumPoints, editBox)
        if okNum and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okPt, p, rel, rp, x, y = pcall(editBox.GetPoint, editBox, i)
                if okPt and p then
                    table.insert(pts, { p, rel, rp, x or 0, y or 0 })
                end
            end
        end
    end
    origEditBoxPoints[editBox] = pts
end

local function ApplyEditBoxAnchor(editBox, cf, db)
    if not editBox or not editBox.ClearAllPoints or not editBox.SetPoint then
        return
    end

    SaveOriginalEditBoxPoints(editBox)

    local pos = GetEffectiveEditBoxPosition(db)
    if pos == "default" then
        local saved = origEditBoxPoints[editBox]
        if saved and #saved > 0 then
            editBox:ClearAllPoints()
            for _, pt in ipairs(saved) do
                editBox:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
            end
        end
        return
    end

    editBox:ClearAllPoints()
    if pos == "top" then
        editBox:SetPoint("BOTTOMLEFT", cf, "TOPLEFT", -5, 22)
        editBox:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", 5, 22)
    elseif pos == "free" then
        local freePos = (db and type(db.editBoxFreePos) == "table") and db.editBoxFreePos or NS.DEFAULTS.editBoxFreePos
        local width = (cf and cf.GetWidth and cf:GetWidth()) or 420
        width = math.max(260, math.min(800, math.floor(width + 0.5)))
        if editBox.SetWidth then
            editBox:SetWidth(width)
        end
        editBox:SetPoint(
            freePos.point or "CENTER",
            UIParent,
            freePos.relPoint or "CENTER",
            freePos.x or 0,
            freePos.y or -180
        )
    else
        editBox:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -5, -2)
        editBox:SetPoint("TOPRIGHT", cf, "BOTTOMRIGHT", 5, -2)
    end
end

local function HookEditBoxOnce(editBox, cf)
    if not editBox then
        return
    end
    editBoxToChatFrame[editBox] = cf
    if hookedEditBoxes[editBox] then
        return
    end
    hookedEditBoxes[editBox] = true
    if editBox.HookScript then
        editBox:HookScript("OnShow", function(self)
            local db = NS.db or NS.DEFAULTS
            if GetEffectiveEditBoxPosition(db) ~= "default" then
                local owner = editBoxToChatFrame[self] or self.chatFrame or cf
                if owner then
                    pcall(ApplyEditBoxAnchor, self, owner, db)
                end
            end
        end)
    end
end

local function ApplyEditBoxStyle(cf, index, db)
    local editBox = GetChatEditBox(cf, index)
    if not editBox then
        return
    end

    HookEditBoxOnce(editBox, cf)

    if editBox.SetAltArrowKeyMode then
        editBox:SetAltArrowKeyMode(not db.editBoxAltArrows)
    end

    ApplyEditBoxAnchor(editBox, cf, db)
end

function NS.ApplyEditBoxPositions()
    local db = NS.db or NS.DEFAULTS
    NS.ForEachChatFrame(function(cf, index)
        local ok, err = pcall(ApplyEditBoxStyle, cf, index, db)
        if not ok then
            NS.ReportError("ChatFrame" .. index .. " 输入框", err)
        end
    end)
end

local function SyncEditBoxMoverPosition()
    if not editBoxMover then
        return
    end
    local db = NS.db or NS.DEFAULTS
    local freePos = (db and type(db.editBoxFreePos) == "table") and db.editBoxFreePos or NS.DEFAULTS.editBoxFreePos
    local activeCf = NS.GetActiveChatFrame and NS.GetActiveChatFrame() or _G["ChatFrame1"]
    local width = (activeCf and activeCf.GetWidth and activeCf:GetWidth()) or 420
    width = math.max(260, math.min(800, math.floor(width + 0.5)))
    editBoxMover:SetSize(width, 32)
    editBoxMover:ClearAllPoints()
    editBoxMover:SetPoint(
        freePos.point or "CENTER",
        UIParent,
        freePos.relPoint or "CENTER",
        freePos.x or 0,
        freePos.y or -180
    )
end

local function EnsureEditBoxMover()
    if editBoxMover then
        return editBoxMover
    end
    local m = CreateFrame("Frame", "ForeverChatterEditBoxMover", UIParent, "BackdropTemplate")
    m:SetSize(420, 32)
    m:SetFrameStrata("DIALOG")
    m:SetClampedToScreen(true)
    m:SetMovable(true)
    m:EnableMouse(true)
    m:RegisterForDrag("LeftButton")
    m:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    m:SetBackdropColor(0.06, 0.16, 0.24, 0.9)
    m:SetBackdropBorderColor(0.3, 0.85, 1.0, 0.95)

    local label = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER", m, "CENTER", 0, 0)
    label:SetText("|cff44ddff聊天输入框自由定位条|r  左键拖动 · 右键锁定")
    m.label = label

    m:SetScript("OnDragStart", function(self)
        if self.StartMoving then
            self:StartMoving()
        end
    end)
    m:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then
            self:StopMovingOrSizing()
        end
        if not NS.db then
            NS.InitDB()
        end
        if self.GetPoint then
            local ok, point, _, relPoint, x, y = pcall(self.GetPoint, self, 1)
            if ok and point then
                NS.db.editBoxFreePos = {
                    point = point,
                    relPoint = relPoint or point,
                    x = math.floor((x or 0) + 0.5),
                    y = math.floor((y or 0) + 0.5),
                }
            end
        end
        NS.db.editBoxPosition = "free"
        NS.db.editBoxOnTop = false
        NS.ApplyEditBoxPositions()
        if NS.RefreshConfigWindow then
            NS.RefreshConfigWindow("已保存聊天输入框自由位置。")
        end
    end)
    m:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            NS.SetEditBoxMoverShown(false)
        end
    end)

    m:Hide()
    editBoxMover = m
    return m
end

function NS.IsEditBoxMoverShown()
    return editBoxMover ~= nil and editBoxMover:IsShown() and true or false
end

function NS.SetEditBoxMoverShown(shown)
    if shown then
        if not NS.db then
            NS.InitDB()
        end
        NS.db.editBoxPosition = "free"
        NS.db.editBoxOnTop = false
        local m = EnsureEditBoxMover()
        SyncEditBoxMoverPosition()
        m:Show()
        NS.ApplyEditBoxPositions()
    elseif editBoxMover then
        editBoxMover:Hide()
    end
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow()
    end
end

function NS.ToggleEditBoxMover()
    NS.SetEditBoxMoverShown(not NS.IsEditBoxMoverShown())
end

function NS.ResetEditBoxFreePosition()
    if not NS.db then
        NS.InitDB()
    end
    NS.db.editBoxFreePos = {
        point = NS.DEFAULTS.editBoxFreePos.point,
        relPoint = NS.DEFAULTS.editBoxFreePos.relPoint,
        x = NS.DEFAULTS.editBoxFreePos.x,
        y = NS.DEFAULTS.editBoxFreePos.y,
    }
    SyncEditBoxMoverPosition()
    NS.ApplyEditBoxPositions()
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow("已重置聊天输入框自由位置。")
    end
end

function NS.ApplyFontToChatFrame(cf, overrideSize)
    if not cf or not cf.GetFont or not cf.SetFont then
        return
    end
    local db = NS.db or NS.DEFAULTS
    local fontPath = select(1, cf:GetFont())
    if not fontPath then
        return
    end
    local size = overrideSize or db.fontSize or 14
    local flags = db.fontOutline and "OUTLINE" or ""
    pcall(cf.SetFont, cf, fontPath, size, flags)
end

function NS.ApplyChatEnhance()
    local db = NS.db or NS.DEFAULTS

    -- Global chat buttons
    SetTrackedHidden(_G["ChatFrameMenuButton"], db.hideButtons)
    SetTrackedHidden(_G["ChatFrameChannelButton"], db.hideButtons)
    SetTrackedHidden(_G["QuickJoinToastButton"], db.hideButtons)
    SetTrackedHidden(_G["ChatFrameToggleVoiceDeafenButton"], db.hideButtons)
    SetTrackedHidden(_G["ChatFrameToggleVoiceMuteButton"], db.hideButtons)

    -- Sticky channels
    if ChatTypeInfo then
        local stickyVal = db.stickyChannels and 1 or 0
        for _, chatType in ipairs(STICKY_TYPES) do
            if ChatTypeInfo[chatType] then
                ChatTypeInfo[chatType].sticky = stickyVal
            end
        end
    end

    -- Class colors
    if SetChatColorNameByClass then
        for _, grp in ipairs(CLASS_COLOR_GROUPS) do
            pcall(SetChatColorNameByClass, grp, db.classColors and true or false)
        end
    end

    -- Per-frame settings
    NS.ForEachChatFrame(function(cf, index)
        local okHook, errHook = pcall(HookChatFrameOnce, cf, index)
        if not okHook then
            NS.ReportError("ChatFrame" .. index .. " 钩子", errHook)
        end

        if cf.SetFading then
            cf:SetFading(not db.disableFading)
        end
        if cf.SetMaxLines and db.scrollbackLines then
            pcall(cf.SetMaxLines, cf, db.scrollbackLines)
        end

        -- Respect temporary GamePad zoom size if active
        local zoomOverride = nil
        if NS.IsGamePadZoomActive and NS.IsGamePadZoomActive(cf) then
            zoomOverride = db.gamepadZoomFontSize or 18
        end
        NS.ApplyFontToChatFrame(cf, zoomOverride)

        if db.allowAllResize then
            if cf.SetResizeBounds then
                pcall(cf.SetResizeBounds, cf, 120, 60, 1200, 900)
            else
                if cf.SetMinResize then pcall(cf.SetMinResize, cf, 120, 60) end
                if cf.SetMaxResize then pcall(cf.SetMaxResize, cf, 1200, 900) end
            end
        end

        if cf.SetClampRectInsets then
            if db.hideButtons then
                pcall(cf.SetClampRectInsets, cf, 0, 0, 0, 0)
            end
        end

        local btnFrame = _G["ChatFrame" .. index .. "ButtonFrame"]
        SetTrackedHidden(btnFrame, db.hideButtons)

        local ok1, err1 = pcall(ApplyEditBoxStyle, cf, index, db)
        if not ok1 then
            NS.ReportError("ChatFrame" .. index .. " 输入框", err1)
        end
        local ok2, err2 = pcall(EnsureCopyButton, cf, index)
        if not ok2 then
            NS.ReportError("ChatFrame" .. index .. " 复制按钮", err2)
        end
    end)
end

function NS.InitChatEnhance()
    if not urlFilterRegistered then
        urlFilterRegistered = true
        for _, evt in ipairs(URL_EVENTS) do
            local ok, err = pcall(NS.AddMessageEventFilter, evt, UrlMessageFilter)
            if not ok then
                NS.ReportError("URL 过滤注册 " .. evt, err)
            end
        end
    end

    if not itemRefHooked and hooksecurefunc and SetItemRef then
        itemRefHooked = true
        hooksecurefunc("SetItemRef", function(link)
            local safe = NS.SafeText(link)
            if not safe then
                return
            end
            local url = safe:match("^fchatterurl:(.+)$")
            if url then
                NS.OpenUrlCopy(url)
            end
        end)
    end

    if not chatEditHeaderHooked and hooksecurefunc and ChatEdit_UpdateHeader then
        chatEditHeaderHooked = true
        hooksecurefunc("ChatEdit_UpdateHeader", function(editBox)
            local db = NS.db or NS.DEFAULTS
            if editBox and GetEffectiveEditBoxPosition(db) ~= "default" then
                local owner = editBoxToChatFrame[editBox] or editBox.chatFrame or _G["ChatFrame1"]
                if owner then
                    pcall(ApplyEditBoxAnchor, editBox, owner, db)
                end
            end
        end)
    end

    NS.ApplyChatEnhance()
end
