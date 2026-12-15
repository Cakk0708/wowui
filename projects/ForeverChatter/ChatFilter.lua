local _, NS = ...

local filterInitialized = false
local menuHooked = false
local lastShowByPlayer = {}
local lastLineNumber = nil
local lastLineBlocked = false
local lastLineMessage = nil
local lastLineTrimmed = false

NS.recentSenders = {}

local SCOPED_CHANNEL_PREFIXES = {
    "世",
    "寻",
    "大脚世界频道",
    "世界频道",
    "寻求组队",
    "综合",
    "交易",
    "General",
    "Trade",
    "LookingForGroup",
}

local function StartsWith(str, prefix)
    return type(str) == "string" and str:sub(1, #prefix) == prefix
end

local function IsScopedChannel(chname)
    if type(chname) ~= "string" or chname == "" then
        return false
    end
    for _, prefix in ipairs(SCOPED_CHANNEL_PREFIXES) do
        if StartsWith(chname, prefix) then
            return true
        end
    end
    return false
end

local function RecordRecentSender(fullname)
    local short = NS.ShortPlayerName(fullname)
    if short == "" then
        return
    end
    for i = #NS.recentSenders, 1, -1 do
        if NS.recentSenders[i].short == short then
            table.remove(NS.recentSenders, i)
        end
    end
    table.insert(NS.recentSenders, 1, {
        full = fullname,
        short = short,
        time = GetTime and GetTime() or 0,
    })
    if #NS.recentSenders > 20 then
        table.remove(NS.recentSenders)
    end
end

local function MatchesList(haystackLower, list)
    if type(list) ~= "table" or #list == 0 then
        return false
    end
    for _, kw in ipairs(list) do
        if type(kw) == "string" then
            local lkw = kw:lower()
            if lkw ~= "" and haystackLower:find(lkw, 1, true) then
                return true
            end
        end
    end
    return false
end

local function MatchesBlocklist(fullname, blocklist)
    if type(blocklist) ~= "table" or #blocklist == 0 then
        return false
    end
    local fullLower = fullname:lower()
    local shortLower = NS.ShortPlayerName(fullname):lower()
    for _, entry in ipairs(blocklist) do
        if type(entry) == "string" then
            local target = entry:lower()
            if target ~= "" then
                if target == shortLower or target == fullLower or fullLower:find(target, 1, true) then
                    return true
                end
            end
        end
    end
    return false
end

local function ForwardWhitelistMessage(sender, msg, chnum, chname)
    local db = NS.db
    if not db or not db.filterForwardWhitelist then
        return
    end
    local frameNum = tonumber(db.filterForwardFrame) or 2
    local targetFrame = _G["ChatFrame" .. frameNum]
    if not targetFrame or not targetFrame.AddMessage then
        return
    end
    local shortName = NS.ShortPlayerName(sender)
    local tag = chnum and chname and string.format("[%s.%s]", tostring(chnum), tostring(chname)) or "[关注]"
    local formatted = string.format(
        "|cff44ddff%s|r |Hplayer:%s|h|cff88ffaa[%s]|r|h: %s",
        tag,
        sender,
        shortName,
        msg
    )
    targetFrame:AddMessage(formatted)
    if db.filterForwardFlash and targetFrame.IsShown and not targetFrame:IsShown() and FCF_StartAlertFlash then
        pcall(FCF_StartAlertFlash, targetFrame)
    end
end

-- Core filter logic (pure enough for offline unit testing!)
function NS.EvaluateChannelMessage(event, message, fullname, chatflag, chnum, chname, lineId, playerGuid)
    local db = NS.db or NS.DEFAULTS
    if not db.filterEnabled then
        return false, nil
    end

    local safeMsg = NS.SafeText(message)
    if not safeMsg or safeMsg == "" then
        return false, nil
    end

    local safeSender = NS.SafeText(fullname) or ""
    local safeChannel = NS.SafeText(chname) or ""
    local safeFlag = NS.SafeText(chatflag) or ""
    local safeGuid = NS.SafeText(playerGuid) or safeSender

    -- Never filter our own messages
    local myName = UnitName and UnitName("player") or nil
    if myName and safeSender ~= "" then
        local senderShort = Ambiguate and Ambiguate(safeSender, "none") or NS.ShortPlayerName(safeSender)
        if senderShort == myName then
            return false, nil
        end
    end

    -- Deduplicate repeated invocations for the same chat line across multiple ChatFrames
    if lineId ~= nil and lineId == lastLineNumber then
        if lastLineBlocked then
            return true, nil
        end
        if lastLineTrimmed then
            return false, lastLineMessage
        end
        return false, nil
    end

    lastLineNumber = lineId
    lastLineBlocked = false
    lastLineMessage = safeMsg
    lastLineTrimmed = false

    -- Hide channel join/leave
    if db.filterHideJoinLeave and (event == "CHAT_MSG_CHANNEL_JOIN" or event == "CHAT_MSG_CHANNEL_LEAVE") then
        lastLineBlocked = true
        NS.stats.blockedCount = NS.stats.blockedCount + 1
        return true, nil
    end

    -- Block DND auto-replies/messages
    if db.filterBlockDND and safeFlag == "DND" then
        lastLineBlocked = true
        NS.stats.blockedCount = NS.stats.blockedCount + 1
        return true, nil
    end

    -- Player blocklist applies across all filtered channels
    if db.filterBlocklistEnabled and safeSender ~= "" and MatchesBlocklist(safeSender, db.blocklist) then
        lastLineBlocked = true
        NS.stats.blockedCount = NS.stats.blockedCount + 1
        return true, nil
    end

    local scoped = IsScopedChannel(safeChannel)
    local lowerMsg = safeMsg:lower()
    local lowerSender = safeSender:lower()

    -- Keyword blacklist
    if db.filterBlacklistEnabled then
        if MatchesList(lowerMsg, db.blacklist) or (lowerSender ~= "" and MatchesList(lowerSender, db.blacklist)) then
            lastLineBlocked = true
            NS.stats.blockedCount = NS.stats.blockedCount + 1
            return true, nil
        end
    end

    if not scoped then
        RecordRecentSender(safeSender)
        return false, nil
    end

    -- Same-player spam throttle
    local throttle = tonumber(db.filterThrottleSec) or 0
    if throttle > 0 and safeGuid ~= "" then
        local now = GetTime and GetTime() or 0
        local rec = lastShowByPlayer[safeGuid]
        if rec and (now - rec.time) < throttle and rec.line ~= lineId then
            lastLineBlocked = true
            NS.stats.blockedCount = NS.stats.blockedCount + 1
            return true, nil
        end
        lastShowByPlayer[safeGuid] = { time = now, line = lineId }
    end

    -- Repeat character / phrase compression
    local finalMsg = safeMsg
    if db.filterTrimRepeat and NS.TrimMessage then
        local removed, trimmed = NS.TrimMessage(safeMsg)
        if removed > 0 and trimmed and trimmed ~= safeMsg then
            finalMsg = trimmed
            lastLineMessage = finalMsg
            lastLineTrimmed = true
            NS.stats.trimmedCount = NS.stats.trimmedCount + 1
        end
    end

    -- Whitelist matching
    local matchedWhitelist = MatchesList(lowerMsg, db.whitelist)
    if matchedWhitelist then
        NS.stats.whitelistCount = NS.stats.whitelistCount + 1
        ForwardWhitelistMessage(safeSender, finalMsg, chnum, safeChannel)
        RecordRecentSender(safeSender)
        if lastLineTrimmed then
            return false, finalMsg
        end
        return false, nil
    end

    -- Whitelist-only mode
    if db.filterWhiteOnly then
        lastLineBlocked = true
        NS.stats.blockedCount = NS.stats.blockedCount + 1
        return true, nil
    end

    RecordRecentSender(safeSender)
    if lastLineTrimmed then
        return false, finalMsg
    end
    return false, nil
end

function NS.EvaluateSayYellMessage(message, fullname)
    local db = NS.db or NS.DEFAULTS
    if not db.filterEnabled or not db.filterApplyToSayYell then
        return false
    end
    local safeMsg = NS.SafeText(message)
    local safeSender = NS.SafeText(fullname) or ""
    if not safeMsg then
        return false
    end
    local myName = UnitName and UnitName("player") or nil
    if myName and safeSender ~= "" then
        local senderShort = Ambiguate and Ambiguate(safeSender, "none") or NS.ShortPlayerName(safeSender)
        if senderShort == myName then
            return false
        end
    end
    if db.filterBlocklistEnabled and safeSender ~= "" and MatchesBlocklist(safeSender, db.blocklist) then
        NS.stats.blockedCount = NS.stats.blockedCount + 1
        return true
    end
    if db.filterBlacklistEnabled and MatchesList(safeMsg:lower(), db.blacklist) then
        NS.stats.blockedCount = NS.stats.blockedCount + 1
        return true
    end
    RecordRecentSender(safeSender)
    return false
end

local function ChannelMessageFilter(_, event, message, ...)
    local fullname = select(1, ...)
    local chatflag = select(5, ...)
    local chnum = select(7, ...)
    local chname = select(8, ...)
    local lineId = select(10, ...)
    local playerGuid = select(11, ...)

    local blocked, newMsg = NS.EvaluateChannelMessage(event, message, fullname, chatflag, chnum, chname, lineId, playerGuid)
    if blocked then
        return true
    end
    if newMsg then
        return false, newMsg, ...
    end
    return false
end

local function SayYellMessageFilter(_, _, message, fullname)
    if NS.EvaluateSayYellMessage(message, fullname) then
        return true
    end
    return false
end

function NS.AddBlockedPlayer(name)
    if not NS.db then
        return false
    end
    local short = NS.ShortPlayerName(name)
    if short == "" then
        return false
    end
    local added = NS.AddToList(NS.db.blocklist, short)
    if added and NS.RefreshConfigWindow then
        NS.RefreshConfigWindow()
    end
    return added
end

function NS.RemoveBlockedPlayer(name)
    if not NS.db then
        return false
    end
    local short = NS.ShortPlayerName(name)
    local removed = NS.RemoveFromList(NS.db.blocklist, short)
    if not removed then
        removed = NS.RemoveFromList(NS.db.blocklist, name)
    end
    if removed and NS.RefreshConfigWindow then
        NS.RefreshConfigWindow()
    end
    return removed
end

function NS.ToggleFilter()
    if not NS.db then
        return
    end
    NS.db.filterEnabled = not NS.db.filterEnabled
    NS.Print("消息过滤已" .. (NS.db.filterEnabled and "|cff44ff88开启|r" or "|cffff6666关闭|r"))
    if NS.RefreshMinimapAppearance then
        NS.RefreshMinimapAppearance()
    end
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow()
    end
end

ForeverChatterAPI.ToggleFilter = NS.ToggleFilter

-- 12.x native right-click player menu integration (zero taint)
local function HookPlayerContextMenus()
    if menuHooked or not Menu or not Menu.ModifyMenu then
        return
    end
    menuHooked = true

    local function InjectBlockOption(_, rootDescription, contextData)
        if not contextData or not contextData.name then
            return
        end
        local safeName = NS.SafeText(contextData.name)
        if not safeName or safeName == "" then
            return
        end
        local short = NS.ShortPlayerName(safeName)
        local myName = UnitName and UnitName("player") or nil
        if myName and short == myName then
            return
        end

        local isBlocked = NS.db and NS.ContainsInList(NS.db.blocklist, short)
        rootDescription:CreateDivider()
        if isBlocked then
            rootDescription:CreateButton("|cff44ff88ForeverChatter: 移出屏蔽名单|r", function()
                if NS.RemoveBlockedPlayer(short) then
                    NS.Print("已将 |cff44ff88" .. short .. "|r 移出屏蔽名单。")
                end
            end)
        else
            rootDescription:CreateButton("|cffff7755ForeverChatter: 屏蔽此玩家|r", function()
                if NS.AddBlockedPlayer(short) then
                    NS.Print("已屏蔽玩家 |cffff7755" .. short .. "|r（突破暴雪 50 人上限）。")
                end
            end)
        end
    end

    pcall(Menu.ModifyMenu, "MENU_UNIT_FRIEND", InjectBlockOption)
    pcall(Menu.ModifyMenu, "MENU_UNIT_PLAYER", InjectBlockOption)
    pcall(Menu.ModifyMenu, "MENU_UNIT_PARTY", InjectBlockOption)
    pcall(Menu.ModifyMenu, "MENU_UNIT_RAID_PLAYER", InjectBlockOption)
end

function NS.InitChatFilter()
    if filterInitialized then
        return
    end
    filterInitialized = true

    NS.AddMessageEventFilter("CHAT_MSG_CHANNEL", ChannelMessageFilter)
    NS.AddMessageEventFilter("CHAT_MSG_CHANNEL_JOIN", ChannelMessageFilter)
    NS.AddMessageEventFilter("CHAT_MSG_CHANNEL_LEAVE", ChannelMessageFilter)
    NS.AddMessageEventFilter("CHAT_MSG_SAY", SayYellMessageFilter)
    NS.AddMessageEventFilter("CHAT_MSG_YELL", SayYellMessageFilter)

    HookPlayerContextMenus()
end
