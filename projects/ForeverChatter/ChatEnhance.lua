local _, NS = ...

local hookedFrames = {}
local hiddenTracked = {}
local urlFilterRegistered = false
local itemRefHooked = false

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

local function ApplyEditBoxStyle(cf, index, db)
    local editBox = _G["ChatFrame" .. index .. "EditBox"]
    if not editBox then
        return
    end

    if editBox.SetAltArrowKeyMode then
        editBox:SetAltArrowKeyMode(not db.editBoxAltArrows)
    end

    if editBox.ClearAllPoints and editBox.SetPoint then
        editBox:ClearAllPoints()
        if db.editBoxOnTop then
            editBox:SetPoint("BOTTOMLEFT", cf, "TOPLEFT", -5, 22)
            editBox:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", 5, 22)
        else
            editBox:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -5, -2)
            editBox:SetPoint("TOPRIGHT", cf, "BOTTOMRIGHT", 5, -2)
        end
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
        HookChatFrameOnce(cf, index)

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

        ApplyEditBoxStyle(cf, index, db)
        EnsureCopyButton(cf, index)
    end)
end

function NS.InitChatEnhance()
    if not urlFilterRegistered then
        urlFilterRegistered = true
        for _, evt in ipairs(URL_EVENTS) do
            NS.AddMessageEventFilter(evt, UrlMessageFilter)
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

    NS.ApplyChatEnhance()
end
