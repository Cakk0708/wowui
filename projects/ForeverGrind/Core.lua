local ADDON_NAME, NS = ...

NS.ADDON_NAME = ADDON_NAME
NS.VERSION = "1.1.1"

NS.DEFAULTS = {
    enabled = true,
    shown = true,
    miniMode = false,
    lootExpanded = false,
    locked = false,
    fadeOnLeave = false,
    confirmReset = true,
    autoStart = true,
    autoPause = true,
    autoPauseMinutes = 3,
    includeVendorValue = true,
    useAuctionatorPrice = true,
    hideQuestTracker = true,
    estimateMode = "recent", -- "recent" | "session" | "last"
    recentWindow = 10,
    minLootQuality = 0, -- 0=Poor, 1=Common, 2=Uncommon, 3=Rare
    scale = 1.0,
    width = 343, -- HUD 宽度（可自定义 220-600）
    bgAlpha = 0.85,
    point = "TOPRIGHT",
    relPoint = "TOPRIGHT",
    x = -40,
    y = -210,
    showMinimapButton = true,
    minimapAngle = 220,
}

local function CreateEmptySession()
    return {
        state = "idle", -- "idle" | "running" | "paused" | "auto_paused"
        elapsed = 0,
        totalXP = 0,
        totalKills = 0,
        recentXP = {},
        lastMobXP = 0,
        lastMobName = "",
        mobs = {},
        moneyCopper = 0,
        loot = {},
    }
end

local MAX_RECENT_HISTORY = 30

-- Runtime-only session timestamps (not persisted across reloads)
local lastTickTime = nil
local lastActivityTime = nil

-- Quest tracker mutual-exclusion state
local trackerHooked = false
local trackerHiddenByUs = false
local trackerWasShown = nil
local pendingTrackerSync = false

-- Pending item info cache backfill queue
local pendingItems = {}

--------------------------------------------------------------------------------
-- Utilities
--------------------------------------------------------------------------------
function NS.Print(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff44ddff[ForeverGrind]|r " .. tostring(msg))
    end
end

local function CopyMissingDefaults(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            if type(v) == "table" then
                dst[k] = {}
                CopyMissingDefaults(dst[k], v)
            else
                dst[k] = v
            end
        end
    end
end

local function SafeGetItemInfo(itemRef)
    if C_Item and C_Item.GetItemInfo then
        return C_Item.GetItemInfo(itemRef)
    elseif GetItemInfo then
        return GetItemInfo(itemRef)
    end
    return nil
end

function NS.FormatNumber(n)
    n = math.floor((tonumber(n) or 0) + 0.5)
    local sign = ""
    if n < 0 then
        sign = "-"
        n = -n
    end
    local s = tostring(n)
    local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return sign .. formatted
end

function NS.FormatCompactNumber(n)
    n = tonumber(n) or 0
    if n >= 1000000 then
        return string.format("%.2fM", n / 1000000)
    elseif n >= 10000 then
        return string.format("%.1fk", n / 1000)
    elseif n >= 1000 then
        return string.format("%.2fk", n / 1000)
    end
    return tostring(math.floor(n + 0.5))
end

function NS.FormatDuration(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = seconds % 60
    if h > 0 then
        return string.format("%02d:%02d:%02d", h, m, s)
    end
    return string.format("%02d:%02d", m, s)
end

function NS.FormatShortTTL(seconds)
    if not seconds or seconds <= 0 or seconds > 360000 then
        return "--"
    end
    seconds = math.floor(seconds + 0.5)
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    if h > 0 then
        return string.format("%d时%d分", h, m)
    elseif m > 0 then
        return string.format("%d分钟", m)
    end
    return "<1分钟"
end

function NS.FormatMoney(copper, useIcons)
    copper = math.max(0, math.floor(tonumber(copper) or 0))
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100

    if useIcons then
        local gIcon = "|TInterface\\MoneyFrame\\UI-GoldIcon:11:11:2:0|t"
        local sIcon = "|TInterface\\MoneyFrame\\UI-SilverIcon:11:11:2:0|t"
        local cIcon = "|TInterface\\MoneyFrame\\UI-CopperIcon:11:11:2:0|t"
        local parts = {}
        if g > 0 then
            table.insert(parts, "|cffffd700" .. g .. "|r" .. gIcon)
        end
        if s > 0 or g > 0 then
            table.insert(parts, "|cffc7c7cf" .. s .. "|r" .. sIcon)
        end
        if g == 0 then
            table.insert(parts, "|cffeda55f" .. c .. "|r" .. cIcon)
        end
        return table.concat(parts, " ")
    end

    if g > 0 then
        return string.format("|cffffd700%dg|r |cffc7c7cf%ds|r", g, s)
    elseif s > 0 then
        return string.format("|cffc7c7cf%ds|r |cffeda55f%dc|r", s, c)
    end
    return string.format("|cffeda55f%dc|r", c)
end

function NS.GetQualityColor(quality)
    quality = tonumber(quality) or 1
    if ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
        local c = ITEM_QUALITY_COLORS[quality]
        return c.r, c.g, c.b, c.hex
    end
    local fallback = {
        [0] = { 0.62, 0.62, 0.62, "|cff9d9d9d" },
        [1] = { 1.00, 1.00, 1.00, "|cffffffff" },
        [2] = { 0.12, 1.00, 0.00, "|cff1eff00" },
        [3] = { 0.00, 0.44, 0.87, "|cff0070dd" },
        [4] = { 0.64, 0.21, 0.93, "|cffa335ee" },
        [5] = { 1.00, 0.50, 0.00, "|cffff8000" },
    }
    local f = fallback[quality] or fallback[1]
    return f[1], f[2], f[3], f[4]
end

--------------------------------------------------------------------------------
-- Localization-Safe Chat Pattern Compiler
--------------------------------------------------------------------------------
local function CompileGlobalPattern(fmt)
    if type(fmt) ~= "string" or fmt == "" then
        return nil
    end
    local tokens = {}
    local idx = 0
    -- Replace format specifiers with temporary placeholders before escaping magic chars
    local marked = fmt:gsub("%%(%d?%$?)([sd])", function(pos, kind)
        idx = idx + 1
        local p = tonumber(pos:match("(%d+)")) or idx
        tokens[idx] = { argIndex = p, kind = kind }
        return "\001TOK" .. idx .. "\002"
    end)

    -- Escape all Lua pattern magic characters
    local escaped = marked:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")

    -- Restore capture groups
    for i = 1, idx do
        local capture = (tokens[i].kind == "d") and "(%%d+)" or "(.+)" -- 替换串中 %% 才表示字面 %
        escaped = escaped:gsub("\001TOK" .. i .. "\002", capture, 1)
    end

    return {
        pattern = "^" .. escaped .. "$",
        tokens = tokens,
        rawLen = #fmt,
    }
end

local xpMatchers = {}
local lootMatchers = {}
local moneyPatterns = {}

local function BuildChatMatchers()
    xpMatchers = {}
    local xpGlobals = {
        { name = "COMBATLOG_XPGAIN_EXHAUSTION1_GROUP", hasMob = true },
        { name = "COMBATLOG_XPGAIN_EXHAUSTION1_RAID", hasMob = true },
        { name = "COMBATLOG_XPGAIN_EXHAUSTION2_GROUP", hasMob = true },
        { name = "COMBATLOG_XPGAIN_EXHAUSTION2_RAID", hasMob = true },
        { name = "COMBATLOG_XPGAIN_EXHAUSTION4_GROUP", hasMob = true },
        { name = "COMBATLOG_XPGAIN_EXHAUSTION4_RAID", hasMob = true },
        { name = "COMBATLOG_XPGAIN_EXHAUSTION5_GROUP", hasMob = true },
        { name = "COMBATLOG_XPGAIN_EXHAUSTION5_RAID", hasMob = true },
        { name = "COMBATLOG_XPGAIN_EXHAUSTION1", hasMob = true },
        { name = "COMBATLOG_XPGAIN_EXHAUSTION2", hasMob = true },
        { name = "COMBATLOG_XPGAIN_EXHAUSTION4", hasMob = true },
        { name = "COMBATLOG_XPGAIN_EXHAUSTION5", hasMob = true },
        { name = "COMBATLOG_XPGAIN_FIRSTPERSON_GROUP", hasMob = true },
        { name = "COMBATLOG_XPGAIN_FIRSTPERSON_RAID", hasMob = true },
        { name = "COMBATLOG_XPGAIN_FIRSTPERSON", hasMob = true },
    }
    for _, entry in ipairs(xpGlobals) do
        local fmt = _G[entry.name]
        local compiled = CompileGlobalPattern(fmt)
        if compiled then
            compiled.hasMob = entry.hasMob
            table.insert(xpMatchers, compiled)
        end
    end
    -- Try longer / more specific templates first
    table.sort(xpMatchers, function(a, b)
        return a.rawLen > b.rawLen
    end)

    lootMatchers = {}
    local lootGlobals = {
        { name = "LOOT_ITEM_SELF_MULTIPLE", hasCount = true },
        { name = "LOOT_ITEM_PUSHED_SELF_MULTIPLE", hasCount = true },
        { name = "LOOT_ITEM_SELF", hasCount = false },
        { name = "LOOT_ITEM_PUSHED_SELF", hasCount = false },
    }
    for _, entry in ipairs(lootGlobals) do
        local fmt = _G[entry.name]
        local compiled = CompileGlobalPattern(fmt)
        if compiled then
            compiled.hasCount = entry.hasCount
            table.insert(lootMatchers, compiled)
        end
    end
    table.sort(lootMatchers, function(a, b)
        return a.rawLen > b.rawLen
    end)

    moneyPatterns = {}
    local function addMoneyPat(globalName, multiplier)
        local fmt = _G[globalName]
        if type(fmt) == "string" and fmt ~= "" then
            local pat = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
            pat = pat:gsub("%%%%d", "(%%d+)")
            table.insert(moneyPatterns, { pattern = pat, mult = multiplier })
        end
    end
    addMoneyPat("GOLD_AMOUNT", 10000)
    addMoneyPat("SILVER_AMOUNT", 100)
    addMoneyPat("COPPER_AMOUNT", 1)
    -- Fallbacks for zhCN/enUS plain text
    table.insert(moneyPatterns, { pattern = "(%d+)金", mult = 10000, fallback = true })
    table.insert(moneyPatterns, { pattern = "(%d+)银", mult = 100, fallback = true })
    table.insert(moneyPatterns, { pattern = "(%d+)铜", mult = 1, fallback = true })
end

local function ParseMobXPGain(msg)
    if type(msg) ~= "string" then
        return nil, nil
    end
    for _, m in ipairs(xpMatchers) do
        local caps = { msg:match(m.pattern) }
        if #caps > 0 then
            local mobName, xpVal
            for i, tok in ipairs(m.tokens) do
                if tok.argIndex == 1 and tok.kind == "s" then
                    mobName = caps[i]
                elseif tok.argIndex == 2 and tok.kind == "d" then
                    xpVal = tonumber(caps[i])
                elseif not xpVal and tok.kind == "d" then
                    xpVal = tonumber(caps[i])
                elseif not mobName and tok.kind == "s" then
                    mobName = caps[i]
                end
            end
            if mobName and xpVal and xpVal > 0 then
                return mobName, xpVal
            end
        end
    end
    return nil, nil
end

local function ParseMoneyGain(msg)
    if type(msg) ~= "string" then
        return 0
    end
    local total = 0
    local matchedPrimary = false
    for _, p in ipairs(moneyPatterns) do
        if not p.fallback then
            local n = msg:match(p.pattern)
            if n then
                total = total + (tonumber(n) or 0) * p.mult
                matchedPrimary = true
            end
        end
    end
    if not matchedPrimary then
        for _, p in ipairs(moneyPatterns) do
            if p.fallback then
                local n = msg:match(p.pattern)
                if n then
                    total = total + (tonumber(n) or 0) * p.mult
                end
            end
        end
    end
    return total
end

local function ParseLootGain(msg)
    if type(msg) ~= "string" then
        return nil, nil
    end
    for _, m in ipairs(lootMatchers) do
        local caps = { msg:match(m.pattern) }
        if #caps > 0 then
            local itemLink, count
            for i, tok in ipairs(m.tokens) do
                if tok.kind == "s" and not itemLink then
                    itemLink = caps[i]
                elseif tok.kind == "d" and not count then
                    count = tonumber(caps[i])
                end
            end
            if itemLink and itemLink:find("|Hitem:", 1, true) then
                return itemLink, count or 1
            end
        end
    end
    return nil, nil
end

--------------------------------------------------------------------------------
-- Quest Tracker Mutual-Exclusion (Combat-Safe)
--------------------------------------------------------------------------------
local function GetQuestTrackerFrame()
    return ObjectiveTrackerFrame or QuestWatchFrame or WatchFrame
end

function NS.SyncQuestTracker()
    local frame = GetQuestTrackerFrame()
    if not frame then
        return
    end

    if InCombatLockdown and InCombatLockdown() then
        pendingTrackerSync = true
        return
    end
    pendingTrackerSync = false

    local db = NS.db
    local shouldHide = db and db.enabled and db.shown and db.hideQuestTracker

    if not trackerHooked then
        trackerHooked = true
        hooksecurefunc(frame, "Show", function(self)
            local d = NS.db
            if d and d.enabled and d.shown and d.hideQuestTracker and trackerHiddenByUs then
                if InCombatLockdown and InCombatLockdown() then
                    pendingTrackerSync = true
                else
                    self:Hide()
                end
            end
        end)
    end

    if shouldHide then
        if not trackerHiddenByUs then
            trackerWasShown = frame:IsShown() and true or false
            trackerHiddenByUs = true
        end
        if frame:IsShown() then
            frame:Hide()
        end
    else
        if trackerHiddenByUs then
            trackerHiddenByUs = false
            if trackerWasShown ~= false then
                frame:Show()
            end
            trackerWasShown = nil
        end
    end
end

--------------------------------------------------------------------------------
-- Session Control
--------------------------------------------------------------------------------
local function FlushElapsed()
    local s = NS.db and NS.db.session
    if not s then
        return
    end
    if s.state == "running" and lastTickTime then
        local now = GetTime()
        local dt = now - lastTickTime
        if dt > 0 and dt < 3600 then
            s.elapsed = (s.elapsed or 0) + dt
        end
        lastTickTime = now
    end
end

function NS.StartSession()
    local s = NS.db and NS.db.session
    if not s then
        return
    end
    local now = GetTime()
    s.state = "running"
    lastTickTime = now
    lastActivityTime = now
    NS.NotifyUIUpdate()
end

function NS.PauseSession(isAuto)
    local s = NS.db and NS.db.session
    if not s or s.state ~= "running" then
        return
    end
    FlushElapsed()
    s.state = isAuto and "auto_paused" or "paused"
    lastTickTime = nil
    NS.NotifyUIUpdate()
end

function NS.TogglePauseSession()
    local s = NS.db and NS.db.session
    if not s then
        return
    end
    if s.state == "running" then
        NS.PauseSession(false)
    else
        NS.StartSession()
    end
end

function NS.ResetSession()
    if not NS.db then
        return
    end
    NS.db.session = CreateEmptySession()
    lastTickTime = nil
    lastActivityTime = nil
    NS.NotifyUIUpdate()
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow("已重置本次刷怪统计会话")
    end
end

--------------------------------------------------------------------------------
-- Recording Events
--------------------------------------------------------------------------------
local function RecordMobKillXP(mobName, xp)
    local db = NS.db
    if not db or not db.enabled then
        return
    end
    local s = db.session

    -- Auto-start or auto-resume on mob kill
    if s.state == "idle" or s.state == "auto_paused" then
        if db.autoStart or s.state == "auto_paused" then
            NS.StartSession()
        end
    elseif s.state == "running" then
        FlushElapsed()
        lastActivityTime = GetTime()
    end

    s.totalKills = (s.totalKills or 0) + 1
    s.totalXP = (s.totalXP or 0) + xp
    s.lastMobXP = xp
    s.lastMobName = mobName

    s.recentXP = s.recentXP or {}
    table.insert(s.recentXP, xp)
    while #s.recentXP > MAX_RECENT_HISTORY do
        table.remove(s.recentXP, 1)
    end

    s.mobs = s.mobs or {}
    local mobEntry = s.mobs[mobName]
    if not mobEntry then
        mobEntry = { kills = 0, totalXP = 0, lastXP = 0 }
        s.mobs[mobName] = mobEntry
    end
    mobEntry.kills = mobEntry.kills + 1
    mobEntry.totalXP = mobEntry.totalXP + xp
    mobEntry.lastXP = xp

    NS.NotifyUIUpdate(true)
end

local function RecordMoney(copper)
    local db = NS.db
    if not db or not db.enabled or copper <= 0 then
        return
    end
    local s = db.session
    if s.state == "running" then
        lastActivityTime = GetTime()
    end
    s.moneyCopper = (s.moneyCopper or 0) + copper
    NS.NotifyUIUpdate()
end

local function RecordLoot(itemLink, count)
    local db = NS.db
    if not db or not db.enabled or not itemLink then
        return
    end
    local itemID = tonumber(itemLink:match("item:(%d+)"))
    if not itemID then
        return
    end

    local s = db.session
    if s.state == "running" then
        lastActivityTime = GetTime()
    end

    s.loot = s.loot or {}
    local entry = s.loot[itemID]
    local itemName, _, itemQuality, _, _, _, _, _, _, itemTexture, sellPrice = SafeGetItemInfo(itemLink)

    if not entry then
        entry = {
            itemID = itemID,
            link = itemLink,
            name = itemName or itemLink:match("%[(.-)%]") or ("物品 #" .. itemID),
            quality = itemQuality or 1,
            icon = itemTexture or "Interface\\Icons\\INV_Misc_QuestionMark",
            sellPrice = sellPrice or 0,
            count = 0,
        }
        s.loot[itemID] = entry
    else
        entry.link = itemLink
        if itemName then entry.name = itemName end
        if itemQuality then entry.quality = itemQuality end
        if itemTexture then entry.icon = itemTexture end
        if sellPrice then entry.sellPrice = sellPrice end
    end

    if not itemName then
        pendingItems[itemID] = true
    end

    entry.count = (entry.count or 0) + (count or 1)
    NS.NotifyUIUpdate()
end

--------------------------------------------------------------------------------
-- Auctionator Optional Valuation
--------------------------------------------------------------------------------
function NS.IsAuctionatorAvailable()
    return type(Auctionator) == "table"
        and type(Auctionator.API) == "table"
        and type(Auctionator.API.v1) == "table"
        and type(Auctionator.API.v1.GetAuctionPriceByItemLink) == "function"
end

function NS.GetItemUnitValue(item)
    if not item then
        return 0, "vendor"
    end
    local sellPrice = tonumber(item.sellPrice) or 0
    local quality = tonumber(item.quality) or 1
    local db = NS.db or NS.DEFAULTS

    -- Poor (grey) items cannot be auctioned; always fall back to vendor price
    if quality >= 1 and db.useAuctionatorPrice and NS.IsAuctionatorAvailable() then
        local api = Auctionator.API.v1
        local ahPrice = nil
        if type(item.link) == "string" and item.link ~= "" then
            local ok, price = pcall(api.GetAuctionPriceByItemLink, "ForeverGrind", item.link)
            if ok and type(price) == "number" and price > 0 then
                ahPrice = price
            end
        end
        if not ahPrice and type(item.itemID) == "number" and type(api.GetAuctionPriceByItemID) == "function" then
            local ok, price = pcall(api.GetAuctionPriceByItemID, "ForeverGrind", item.itemID)
            if ok and type(price) == "number" and price > 0 then
                ahPrice = price
            end
        end
        if ahPrice and ahPrice > sellPrice then
            return ahPrice, "ah"
        end
    end

    return sellPrice, "vendor"
end

--------------------------------------------------------------------------------
-- Metrics Calculation
--------------------------------------------------------------------------------
function NS.GetMetrics()
    local db = NS.db or NS.DEFAULTS
    local s = (NS.db and NS.db.session) or CreateEmptySession()

    local level = UnitLevel("player") or 1
    local curXP = UnitXP("player") or 0
    local maxXP = UnitXPMax("player") or 1
    if maxXP <= 0 then maxXP = 1 end
    local remXP = math.max(0, maxXP - curXP)
    local xpPct = (curXP / maxXP) * 100

    local exhaustion = GetXPExhaustion and GetXPExhaustion() or nil
    local isRested = (exhaustion ~= nil and exhaustion > 0)
    local restedEndPct = xpPct
    if isRested then
        restedEndPct = math.min(100, ((curXP + exhaustion) / maxXP) * 100)
    end

    local elapsed = s.elapsed or 0
    if s.state == "running" and lastTickTime then
        local dt = GetTime() - lastTickTime
        if dt > 0 and dt < 3600 then
            elapsed = elapsed + dt
        end
    end

    local totalXP = s.totalXP or 0
    local totalKills = s.totalKills or 0
    local xph = 0
    if elapsed >= 5 and totalXP > 0 then
        xph = (totalXP / elapsed) * 3600
    end

    -- Average XP per mob according to estimateMode
    local avgMobXP = 0
    local mode = db.estimateMode or "recent"
    if mode == "last" then
        avgMobXP = s.lastMobXP or 0
    elseif mode == "session" then
        if totalKills > 0 then
            avgMobXP = totalXP / totalKills
        end
    else
        local recent = s.recentXP or {}
        local n = math.min(#recent, db.recentWindow or 10)
        if n > 0 then
            local sum = 0
            for i = #recent - n + 1, #recent do
                sum = sum + (recent[i] or 0)
            end
            avgMobXP = sum / n
        end
    end

    local mobsToLevel = nil
    if avgMobXP > 0 then
        mobsToLevel = math.ceil(remXP / avgMobXP)
    end

    local ttlSeconds = nil
    if xph > 0 then
        ttlSeconds = (remXP / xph) * 3600
    end

    -- Loot & valuation totals (optional Auctionator AH price with vendor fallback)
    local ahAvailable = NS.IsAuctionatorAvailable()
    local ahActive = ahAvailable and (db.useAuctionatorPrice ~= false)
    local itemValueCopper = 0
    local ahValueCopper = 0
    local vendorOnlyCopper = 0
    local qualityCounts = { [0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0 }
    local totalItems = 0
    if s.loot then
        for _, item in pairs(s.loot) do
            local cnt = item.count or 0
            if cnt > 0 then
                totalItems = totalItems + cnt
                local unitVal, source = NS.GetItemUnitValue(item)
                local subVal = unitVal * cnt
                itemValueCopper = itemValueCopper + subVal
                if source == "ah" then
                    ahValueCopper = ahValueCopper + subVal
                else
                    vendorOnlyCopper = vendorOnlyCopper + subVal
                end
                local q = math.min(4, math.max(0, tonumber(item.quality) or 1))
                qualityCounts[q] = (qualityCounts[q] or 0) + cnt
            end
        end
    end

    local moneyCopper = s.moneyCopper or 0
    local totalValueCopper = moneyCopper + (db.includeVendorValue and itemValueCopper or 0)

    return {
        level = level,
        curXP = curXP,
        maxXP = maxXP,
        remXP = remXP,
        xpPct = xpPct,
        exhaustion = exhaustion or 0,
        isRested = isRested,
        restedEndPct = restedEndPct,
        state = s.state or "idle",
        elapsed = elapsed,
        totalXP = totalXP,
        totalKills = totalKills,
        xph = xph,
        avgMobXP = avgMobXP,
        lastMobName = s.lastMobName or "",
        mobsToLevel = mobsToLevel,
        ttlSeconds = ttlSeconds,
        moneyCopper = moneyCopper,
        vendorCopper = itemValueCopper,
        itemValueCopper = itemValueCopper,
        ahValueCopper = ahValueCopper,
        vendorOnlyCopper = vendorOnlyCopper,
        ahAvailable = ahAvailable,
        ahActive = ahActive,
        totalValueCopper = totalValueCopper,
        qualityCounts = qualityCounts,
        totalItems = totalItems,
    }
end

function NS.GetSortedLootList(minQualityOverride, sortBy)
    local s = NS.db and NS.db.session
    local list = {}
    if not s or not s.loot then
        return list
    end
    local minQ = minQualityOverride
    if minQ == nil then
        minQ = (NS.db and NS.db.minLootQuality) or 0
    end
    for _, item in pairs(s.loot) do
        if (item.count or 0) > 0 and (item.quality or 1) >= minQ then
            table.insert(list, item)
        end
    end
    table.sort(list, function(a, b)
        local ua = NS.GetItemUnitValue(a)
        local ub = NS.GetItemUnitValue(b)
        local va = ua * (a.count or 0)
        local vb = ub * (b.count or 0)
        if sortBy == "value" then
            if va ~= vb then return va > vb end
        elseif sortBy == "count" then
            if (a.count or 0) ~= (b.count or 0) then
                return (a.count or 0) > (b.count or 0)
            end
        end
        if (a.quality or 1) ~= (b.quality or 1) then
            return (a.quality or 1) > (b.quality or 1)
        end
        if va ~= vb then
            return va > vb
        end
        return (a.name or "") < (b.name or "")
    end)
    return list
end

function NS.GetSortedMobList()
    local s = NS.db and NS.db.session
    local list = {}
    if not s or not s.mobs then
        return list
    end
    for mobName, info in pairs(s.mobs) do
        if (info.kills or 0) > 0 then
            table.insert(list, {
                name = mobName,
                kills = info.kills,
                totalXP = info.totalXP or 0,
                avgXP = (info.totalXP or 0) / info.kills,
                lastXP = info.lastXP or 0,
            })
        end
    end
    table.sort(list, function(a, b)
        if a.kills ~= b.kills then
            return a.kills > b.kills
        end
        return a.totalXP > b.totalXP
    end)
    return list
end

--------------------------------------------------------------------------------
-- Options & DB Init
--------------------------------------------------------------------------------
function NS.NotifyUIUpdate(flashXP)
    if NS.UpdateHUD then
        NS.UpdateHUD(flashXP)
    end
    if NS.UpdateDetailWindow then
        NS.UpdateDetailWindow()
    end
end

function NS.SetOption(key, value)
    if not NS.db then
        NS.InitDB()
    end
    NS.db[key] = value

    if key == "enabled" or key == "shown" or key == "hideQuestTracker" then
        NS.SyncQuestTracker()
    end
    if key == "showMinimapButton" and NS.UpdateMinimapButtonVisibility then
        NS.UpdateMinimapButtonVisibility()
    end
    if NS.ApplyHUDAppearance then
        NS.ApplyHUDAppearance()
    end
    NS.NotifyUIUpdate()
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow()
    end
end

function NS.ResetDefaults()
    if not NS.db then
        NS.InitDB()
    end
    local preservedSession = NS.db.session
    for k, v in pairs(NS.DEFAULTS) do
        NS.db[k] = v
    end
    NS.db.session = preservedSession or CreateEmptySession()

    NS.SyncQuestTracker()
    if NS.ResetHUDPosition then
        NS.ResetHUDPosition()
    end
    if NS.UpdateMinimapButtonVisibility then
        NS.UpdateMinimapButtonVisibility()
    end
    if NS.ApplyHUDAppearance then
        NS.ApplyHUDAppearance()
    end
    NS.NotifyUIUpdate()
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow("已恢复默认设置（保留当前刷怪数据）")
    end
end

function NS.InitDB()
    if type(ForeverGrindDB) ~= "table" then
        ForeverGrindDB = {}
    end
    CopyMissingDefaults(ForeverGrindDB, NS.DEFAULTS)
    if type(ForeverGrindDB.session) ~= "table" then
        ForeverGrindDB.session = CreateEmptySession()
    else
        CopyMissingDefaults(ForeverGrindDB.session, CreateEmptySession())
    end
    NS.db = ForeverGrindDB

    -- Resume runtime tick clock if reloaded while running
    if NS.db.session.state == "running" then
        local now = GetTime()
        lastTickTime = now
        lastActivityTime = now
    end
end

--------------------------------------------------------------------------------
-- Event & Timer Driver
--------------------------------------------------------------------------------
local driver = CreateFrame("Frame")
driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("PLAYER_LOGOUT")
driver:RegisterEvent("PLAYER_XP_UPDATE")
driver:RegisterEvent("PLAYER_LEVEL_UP")
driver:RegisterEvent("UPDATE_EXHAUSTION")
driver:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN")
driver:RegisterEvent("CHAT_MSG_MONEY")
driver:RegisterEvent("CHAT_MSG_LOOT")
driver:RegisterEvent("GET_ITEM_INFO_RECEIVED")
driver:RegisterEvent("PLAYER_REGEN_ENABLED")

driver:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        NS.InitDB()
        BuildChatMatchers()
    elseif event == "PLAYER_LOGIN" then
        if not NS.db then
            NS.InitDB()
            BuildChatMatchers()
        end
        if NS.CreateHUD then
            NS.CreateHUD()
        end
        NS.SyncQuestTracker()
        NS.NotifyUIUpdate()
    elseif event == "PLAYER_LOGOUT" then
        FlushElapsed()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingTrackerSync then
            NS.SyncQuestTracker()
        end
    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
        local mobName, xp = ParseMobXPGain(arg1)
        if mobName and xp then
            RecordMobKillXP(mobName, xp)
        end
    elseif event == "CHAT_MSG_MONEY" then
        local copper = ParseMoneyGain(arg1)
        if copper and copper > 0 then
            RecordMoney(copper)
        end
    elseif event == "CHAT_MSG_LOOT" then
        local itemLink, count = ParseLootGain(arg1)
        if itemLink then
            RecordLoot(itemLink, count)
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        local itemID, success = arg1, arg2
        if success and pendingItems[itemID] and NS.db and NS.db.session and NS.db.session.loot then
            local entry = NS.db.session.loot[itemID]
            if entry then
                local itemName, _, itemQuality, _, _, _, _, _, _, itemTexture, sellPrice = SafeGetItemInfo(entry.link or itemID)
                if itemName then entry.name = itemName end
                if itemQuality then entry.quality = itemQuality end
                if itemTexture then entry.icon = itemTexture end
                if sellPrice then entry.sellPrice = sellPrice end
                pendingItems[itemID] = nil
                NS.NotifyUIUpdate()
            end
        end
    elseif event == "PLAYER_XP_UPDATE" or event == "PLAYER_LEVEL_UP" or event == "UPDATE_EXHAUSTION" then
        NS.NotifyUIUpdate()
    end
end)

local tickAccum = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    tickAccum = tickAccum + elapsed
    if tickAccum < 1.0 then
        return
    end
    tickAccum = 0

    local db = NS.db
    if not db or not db.enabled then
        return
    end
    local s = db.session
    if s and s.state == "running" then
        FlushElapsed()
        if db.autoPause and lastActivityTime then
            local idleLimit = (db.autoPauseMinutes or 3) * 60
            if (GetTime() - lastActivityTime) >= idleLimit then
                NS.PauseSession(true)
                return
            end
        end
        if NS.UpdateHUD then
            NS.UpdateHUD(false)
        end
    end
end)

--------------------------------------------------------------------------------
-- Slash Commands
--------------------------------------------------------------------------------
SLASH_FOREVERGRIND1 = "/fg"
SLASH_FOREVERGRIND2 = "/forevergrind"
SlashCmdList["FOREVERGRIND"] = function(rawMsg)
    if not NS.db then
        NS.InitDB()
    end
    local cmd = (rawMsg or ""):match("^%s*(%S*)"):lower()
    if cmd == "" or cmd == "config" or cmd == "opt" or cmd == "options" then
        if NS.ToggleConfigWindow then
            NS.ToggleConfigWindow()
        end
    elseif cmd == "show" then
        NS.SetOption("shown", true)
    elseif cmd == "hide" then
        NS.SetOption("shown", false)
    elseif cmd == "toggle" then
        NS.SetOption("shown", not NS.db.shown)
    elseif cmd == "mini" then
        NS.SetOption("miniMode", not NS.db.miniMode)
    elseif cmd == "lock" then
        NS.SetOption("locked", not NS.db.locked)
        NS.Print(NS.db.locked and "已锁定 HUD 位置" or "已解锁 HUD 位置")
    elseif cmd == "pause" then
        NS.TogglePauseSession()
    elseif cmd == "reset" then
        NS.ResetSession()
        NS.Print("已重置本次刷怪统计")
    elseif cmd == "detail" or cmd == "details" then
        if NS.ToggleDetailWindow then
            NS.ToggleDetailWindow()
        end
    elseif cmd == "minimap" then
        NS.SetOption("showMinimapButton", not NS.db.showMinimapButton)
        NS.Print(NS.db.showMinimapButton and "已显示小地图图标" or "已隐藏小地图图标")
    elseif cmd == "quest" then
        NS.SetOption("hideQuestTracker", not NS.db.hideQuestTracker)
        NS.Print(NS.db.hideQuestTracker and "已开启：显示本插件时隐藏系统任务追踪栏" or "已关闭：不再隐藏系统任务追踪栏")
    else
        NS.Print("可用命令 (v" .. NS.VERSION .. ")：")
        NS.Print("  /fg           - 打开/关闭设置弹窗")
        NS.Print("  /fg toggle    - 显示/隐藏主 HUD（支持 show / hide）")
        NS.Print("  /fg mini      - 切换迷你条 / 标准模式")
        NS.Print("  /fg detail    - 打开/关闭本次统计详情窗")
        NS.Print("  /fg pause     - 暂停/继续计时")
        NS.Print("  /fg reset     - 重置本次刷怪统计")
        NS.Print("  /fg lock      - 锁定/解锁 HUD 位置")
        NS.Print("  /fg quest     - 切换是否隐藏系统任务追踪栏")
        NS.Print("  /fg minimap   - 显示/隐藏小地图图标")
    end
end
