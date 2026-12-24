local ADDON_NAME, NS = ...

NS.ADDON_NAME = ADDON_NAME
NS.VERSION = "1.0.4"

NS.DEFAULTS = {
    enabled = true,
    captureLuaErrors = false,
    chatNotify = true,
    onlyForeverFilter = false,
    maxLogs = 100,
    ringSize = 30,
    snapshotOnBlock = true,
    showMinimapButton = true,
    minimapAngle = 255,
}

-- Runtime guards (strictly zero-taint, never touch Blizzard frames)
local inCapture = false
local ringBuf = {}
local ringHead = 0
local ringCount = 0
local lastEventThrottle = {}
local lastChatAlert = {}
local pendingUIRefresh = false

local function ScheduleUIRefresh()
    if pendingUIRefresh then
        return
    end
    if C_Timer and C_Timer.After then
        pendingUIRefresh = true
        C_Timer.After(0, function()
            pendingUIRefresh = false
            if NS.UpdateMinimapButtonBadge then
                NS.UpdateMinimapButtonBadge()
            end
            if NS.RefreshUI then
                NS.RefreshUI()
            end
        end)
    else
        if NS.UpdateMinimapButtonBadge then
            NS.UpdateMinimapButtonBadge()
        end
        if NS.RefreshUI then
            NS.RefreshUI()
        end
    end
end

--------------------------------------------------------------------------------
-- Safe Helpers (12.x / Forever 16001 Secret-Value Safe)
--------------------------------------------------------------------------------
local function IsSecret(v)
    if issecretvalue then
        local ok, res = pcall(issecretvalue, v)
        if ok and res then
            return true
        end
    end
    return false
end
NS.IsSecret = IsSecret

local function SafeStr(v)
    if v == nil then
        return "nil"
    end
    if IsSecret(v) then
        return "<SECRET>"
    end
    local ok, s = pcall(tostring, v)
    if not ok then
        return "<ERR>"
    end
    return s
end
NS.SafeStr = SafeStr

function NS.Print(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff44ddff[ForeverTaintWatch]|r " .. SafeStr(msg))
    end
end

local function NowWall()
    if date then
        local ok, s = pcall(date, "%Y-%m-%d %H:%M:%S")
        if ok and s then
            return s
        end
    end
    return "0000-00-00 00:00:00"
end

local function NowShortTime()
    if date then
        local ok, s = pcall(date, "%H:%M:%S")
        if ok and s then
            return s
        end
    end
    return "00:00:00"
end

local function GetInCombat()
    if InCombatLockdown then
        local ok, v = pcall(InCombatLockdown)
        if ok then
            return v and true or false
        end
    end
    return false
end

local function GetContextInfo()
    local zone = ""
    if GetZoneText then
        local ok, z = pcall(GetZoneText)
        if ok and z and not IsSecret(z) then
            zone = z
        end
    end
    local subZone = ""
    if GetSubZoneText then
        local ok, sz = pcall(GetSubZoneText)
        if ok and sz and not IsSecret(sz) then
            subZone = sz
        end
    end
    local inInst, instType = false, "none"
    if IsInInstance then
        local ok, a, b = pcall(IsInInstance)
        if ok then
            inInst = a and true or false
            instType = SafeStr(b or "none")
        end
    end
    local targetExists = false
    if UnitExists then
        local ok, ex = pcall(UnitExists, "target")
        if ok then
            targetExists = ex and true or false
        end
    end
    local zoneStr = (subZone ~= "" and zone ~= "") and (zone .. " - " .. subZone) or (zone ~= "" and zone or "未知区域")
    return {
        inCombat = GetInCombat(),
        zone = zoneStr,
        inInstance = inInst,
        instanceType = instType,
        hasTarget = targetExists,
    }
end

--------------------------------------------------------------------------------
-- CVar Helpers (taintLog)
--------------------------------------------------------------------------------
function NS.GetTaintLogLevel()
    local val
    if C_CVar and C_CVar.GetCVar then
        local ok, v = pcall(C_CVar.GetCVar, "taintLog")
        if ok then val = v end
    elseif GetCVar then
        local ok, v = pcall(GetCVar, "taintLog")
        if ok then val = v end
    end
    return tonumber(val) or 0
end

function NS.SetTaintLogLevel(level)
    if GetInCombat() then
        NS.Print("战斗中禁止修改 taintLog，请脱战后再切换。")
        return false
    end
    level = tonumber(level)
    if level == nil or level < 0 or level > 2 then
        return false
    end
    local valStr = tostring(math.floor(level))
    local ok = false
    if C_CVar and C_CVar.SetCVar then
        ok = pcall(C_CVar.SetCVar, "taintLog", valStr)
    elseif SetCVar then
        ok = pcall(SetCVar, "taintLog", valStr)
    end
    return ok and true or false
end

--------------------------------------------------------------------------------
-- Event Ring Buffer (Pre-Incident Replay)
--------------------------------------------------------------------------------
local function PushRingEvent(evName, detail)
    local maxN = (NS.db and NS.db.ringSize) or NS.DEFAULTS.ringSize
    if maxN < 5 then maxN = 5 end

    ringHead = (ringHead % maxN) + 1
    ringBuf[ringHead] = {
        wall = NowShortTime(),
        t = GetTime and GetTime() or 0,
        ev = evName,
        combat = GetInCombat(),
        detail = detail or "",
    }
    if ringCount < maxN then
        ringCount = ringCount + 1
    end
end

function NS.GetRecentEvents(limit)
    local out = {}
    if ringCount == 0 then
        return out
    end
    local maxN = (NS.db and NS.db.ringSize) or NS.DEFAULTS.ringSize
    if maxN < 5 then maxN = 5 end
    local take = math.min(ringCount, limit or 20)
    -- Oldest to newest among the last `take` entries
    local startOffset = ringCount - take
    local oldestIdx = ((ringHead - ringCount) % maxN) + 1
    for i = startOffset, ringCount - 1 do
        local idx = ((oldestIdx - 1 + i) % maxN) + 1
        local item = ringBuf[idx]
        if item then
            local flag = item.combat and "战" or "脱"
            local suffix = (item.detail and item.detail ~= "") and (" " .. item.detail) or ""
            table.insert(out, string.format("[%s][%s] %s%s", item.wall, flag, item.ev, suffix))
        end
    end
    return out
end

--------------------------------------------------------------------------------
-- DB Init & Log Persistence
--------------------------------------------------------------------------------
local function CopyDefaults(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            dst[k] = v
        end
    end
end

function NS.InitDB()
    if type(ForeverTaintWatchDB) ~= "table" then
        ForeverTaintWatchDB = {}
    end
    CopyDefaults(ForeverTaintWatchDB, NS.DEFAULTS)
    if type(ForeverTaintWatchDB.logs) ~= "table" then
        ForeverTaintWatchDB.logs = {}
    end
    if type(ForeverTaintWatchDB.seq) ~= "number" then
        ForeverTaintWatchDB.seq = #ForeverTaintWatchDB.logs
    end
    NS.db = ForeverTaintWatchDB
end

local function TrimLogs()
    if not NS.db or not NS.db.logs then
        return
    end
    local maxLogs = NS.db.maxLogs or NS.DEFAULTS.maxLogs
    while #NS.db.logs > maxLogs do
        table.remove(NS.db.logs, 1)
    end
end

local function RecordIncident(kind, addonName, funcOrMsg, stackText, extraSnapshot)
    if inCapture then
        return
    end
    inCapture = true
    local ok = pcall(function()
        if not NS.db then
            NS.InitDB()
        end
        if not NS.db.enabled then
            return
        end

        local cleanAddon = SafeStr(addonName or "<unknown>")
        local cleanFunc = SafeStr(funcOrMsg or "<unknown>")
        local nowWall = NowWall()
        local nowT = GetTime and GetTime() or 0
        local dedupKey = kind .. "|" .. cleanAddon .. "|" .. cleanFunc

        local logs = NS.db.logs
        -- Aggregate duplicate incidents within 60 seconds
        local merged = nil
        for i = #logs, math.max(1, #logs - 12), -1 do
            local e = logs[i]
            if e and e.dedupKey == dedupKey and (nowT - (e.lastTick or 0)) <= 60 then
                merged = e
                break
            end
        end

        if merged then
            merged.count = (merged.count or 1) + 1
            merged.lastWall = nowWall
            merged.lastTick = nowT
            merged.inCombat = GetInCombat()
            if stackText and stackText ~= "" then
                merged.stack = stackText
            end
            if extraSnapshot and #extraSnapshot > 0 then
                merged.taintSnapshot = extraSnapshot
            end
        else
            NS.db.seq = (NS.db.seq or 0) + 1
            local ctx = GetContextInfo()
            local entry = {
                id = NS.db.seq,
                kind = kind,
                dedupKey = dedupKey,
                addon = cleanAddon,
                func = cleanFunc,
                count = 1,
                firstWall = nowWall,
                lastWall = nowWall,
                lastTick = nowT,
                inCombat = ctx.inCombat,
                zone = ctx.zone,
                inInstance = ctx.inInstance,
                instanceType = ctx.instanceType,
                hasTarget = ctx.hasTarget,
                stack = stackText or "",
                recentEvents = NS.GetRecentEvents(20),
                taintSnapshot = extraSnapshot or {},
            }
            table.insert(logs, entry)
            TrimLogs()
        end

        -- Throttled chat notification
        if NS.db.chatNotify then
            local lastAlert = lastChatAlert[dedupKey] or 0
            if (nowT - lastAlert) >= 5 then
                lastChatAlert[dedupKey] = nowT
                local color = (kind == "BLOCKED" or kind == "FORBIDDEN") and "|cffff5555" or (kind == "WARNING" and "|cffffcc33" or "|cffff8844")
                local combatTag = GetInCombat() and "|cffff6666[战斗中]|r" or "|cff88cc88[脱战]|r"
                NS.Print(string.format("%s[%s]|r %s 插件=|cffffff00%s|r 动作=|cff88ddff%s|r（输入 /ftw 查看详情）",
                    color, kind, combatTag, cleanAddon, cleanFunc))
            end
        end

        ScheduleUIRefresh()
    end)
    inCapture = false
    return ok
end

function NS.ClearLogs()
    if not NS.db then
        NS.InitDB()
    end
    NS.db.logs = {}
    NS.db.chatPages = {}
    lastChatAlert = {}
    if NS.UpdateMinimapButtonBadge then
        NS.UpdateMinimapButtonBadge()
    end
    if NS.RefreshUI then
        NS.RefreshUI()
    end
end

--------------------------------------------------------------------------------
-- Report Formatter (Copy-Ready for Debugging)
--------------------------------------------------------------------------------
function NS.FormatEntryReport(entry)
    if not entry then
        return "（未选中日志记录）"
    end
    local lines = {
        "=== ForeverTaintWatch 诊断报告 ===",
        string.format("ID: #%d | 类型: %s | 次数: %d", entry.id or 0, SafeStr(entry.kind), entry.count or 1),
        string.format("插件: %s", SafeStr(entry.addon)),
        string.format("拦截/内容: %s", SafeStr(entry.func)),
        string.format("时间: %s ~ %s", SafeStr(entry.firstWall), SafeStr(entry.lastWall)),
        string.format("环境: %s | 区域: %s | 副本: %s (%s) | taintLog=%d",
            entry.inCombat and "战斗中" or "脱战",
            SafeStr(entry.zone),
            entry.inInstance and "是" or "否",
            SafeStr(entry.instanceType),
            NS.GetTaintLogLevel()
        ),
        "",
        "--- 调用栈 (debugstack) ---",
        (entry.stack and entry.stack ~= "") and entry.stack or "(无调用栈)",
    }

    if entry.taintSnapshot and #entry.taintSnapshot > 0 then
        table.insert(lines, "")
        table.insert(lines, "--- 案发瞬间污染快照 (issecurevariable) ---")
        for _, line in ipairs(entry.taintSnapshot) do
            table.insert(lines, "  * " .. SafeStr(line))
        end
    end

    if entry.recentEvents and #entry.recentEvents > 0 then
        table.insert(lines, "")
        table.insert(lines, "--- 案发前事件回放 (最近 20 条) ---")
        for _, ev in ipairs(entry.recentEvents) do
            table.insert(lines, "  " .. SafeStr(ev))
        end
    end

    return table.concat(lines, "\n")
end

function NS.FormatSummaryReport(maxCount)
    if not NS.db or not NS.db.logs or #NS.db.logs == 0 then
        return "=== ForeverTaintWatch 汇总 ===\n暂无拦截或报错记录。"
    end
    local logs = NS.db.logs
    local take = math.min(#logs, maxCount or 15)
    local lines = {
        string.format("=== ForeverTaintWatch 最近 %d 条汇总 (taintLog=%d) ===", take, NS.GetTaintLogLevel()),
    }
    for i = #logs, #logs - take + 1, -1 do
        local e = logs[i]
        table.insert(lines, string.format("#%d [%s] [%s] x%d | 插件=%s | %s | %s",
            e.id or 0,
            SafeStr(e.lastWall),
            SafeStr(e.kind),
            e.count or 1,
            SafeStr(e.addon),
            e.inCombat and "战斗中" or "脱战",
            SafeStr(e.func)
        ))
    end
    return table.concat(lines, "\n")
end

--------------------------------------------------------------------------------
-- Optional Safe Lua Error Hook (Preserves Original Handler)
--------------------------------------------------------------------------------
-- Opt-in Lua Error Hook (only installed when user explicitly enables captureLuaErrors,
-- avoiding unnecessary replacement of Blizzard's global error handler by default)
local errorHookInstalled = false
local function InstallLuaErrorHook()
    if errorHookInstalled or not geterrorhandler or not seterrorhandler then
        return
    end
    errorHookInstalled = true
    local prevHandler = geterrorhandler()
    seterrorhandler(function(errMsg)
        if not inCapture and NS.db and NS.db.enabled and NS.db.captureLuaErrors then
            local msgStr = SafeStr(errMsg)
            local addonGuess = msgStr:match("Interface[/\\]AddOns[/\\]([^/\\]+)") or "<LuaError>"
            local stack = debugstack and debugstack(2, 16, 8) or ""
            RecordIncident("LUA_ERROR", addonGuess, msgStr, stack, nil)
        end
        if prevHandler then
            return prevHandler(errMsg)
        end
    end)
end

function NS.EnsureLuaErrorHook()
    if NS.db and NS.db.captureLuaErrors then
        InstallLuaErrorHook()
    end
end

--------------------------------------------------------------------------------
-- Event Driver
--------------------------------------------------------------------------------
local driver = CreateFrame("Frame")
driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("ADDON_ACTION_BLOCKED")
driver:RegisterEvent("ADDON_ACTION_FORBIDDEN")
driver:RegisterEvent("LUA_WARNING")

-- Pre-incident context events (ring buffer)
local CONTEXT_EVENTS = {
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_ENTERING_WORLD",
    "ZONE_CHANGED_NEW_AREA",
    "PLAYER_TARGET_CHANGED",
    "UNIT_AURA",
    "QUEST_LOG_UPDATE",
    "QUEST_WATCH_UPDATE",
    "BAG_UPDATE_DELAYED",
    "LOOT_OPENED",
    "LOOT_CLOSED",
    "MERCHANT_SHOW",
    "AUCTION_HOUSE_SHOW",
    "PLAYER_LEVEL_UP",
}
for _, ev in ipairs(CONTEXT_EVENTS) do
    pcall(driver.RegisterEvent, driver, ev)
end

-- A lost binding can leave a tab visible without raising ADDON_ACTION_BLOCKED.
-- Observe completed selections only. Never take focus or dispatch clicks.
local function RecordChatPage(phase)
    if not NS.db or not NS.db.enabled then return end
    local dock = GENERAL_CHAT_DOCK
    if not dock or not dock.DOCKED_CHAT_FRAMES then return end
    local pages = {}
    for _, frame in ipairs(dock.DOCKED_CHAT_FRAMES) do
        local id = frame:GetID()
        if not IsSecret(id) and type(id) == "number" then
            pages[#pages + 1] = (frame:IsShown() and "*" or "") .. id
        end
    end
    local function binding(key)
        if not GetBindingAction then return "?" end
        local ok, action = pcall(GetBindingAction, key, true)
        if not ok or IsSecret(action) or type(action) ~= "string" then return "?" end
        if action == "CLICK InputFunctionBindingButton_" .. key .. ":LeftButton" then
            return "原生输入按钮"
        end
        return action ~= "" and action or "-"
    end
    local detail = phase .. " " .. table.concat(pages, "/") .. " LB=" .. binding("PADLSHOULDER")
        .. " RB=" .. binding("PADRSHOULDER")
    PushRingEvent("CHAT_PAGE", detail)
    local history = NS.db.chatPages or {}
    NS.db.chatPages = history
    history[#history + 1] = NowWall() .. " " .. detail
    if #history > 12 then table.remove(history, 1) end
end

local function CaptureQuickSnapshot()
    if NS.db and NS.db.snapshotOnBlock and NS.RunQuickTaintSnapshot then
        local ok, snap = pcall(NS.RunQuickTaintSnapshot)
        if ok and type(snap) == "table" then
            return snap
        end
    end
    return nil
end

driver:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        NS.InitDB()
        NS.EnsureLuaErrorHook()
        return
    elseif event == "PLAYER_LOGIN" then
        if not NS.db then
            NS.InitDB()
        end
        NS.EnsureLuaErrorHook()
        if hooksecurefunc and type(FCFDock_SelectWindow) == "function" then
            local selection = 0
            hooksecurefunc("FCFDock_SelectWindow", function()
                if not NS.db.enabled then return end
                selection = selection + 1
                local current = selection
                pcall(RecordChatPage, "切页")
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.3, function()
                        if selection == current then pcall(RecordChatPage, "稳定后") end
                    end)
                end
            end)
        end
        PushRingEvent("PLAYER_LOGIN", "taintLog=" .. tostring(NS.GetTaintLogLevel()))
        return
    elseif event == "ADDON_ACTION_BLOCKED" then
        local stack = debugstack and debugstack(2, 20, 10) or ""
        local snap = CaptureQuickSnapshot()
        RecordIncident("BLOCKED", arg1, arg2, stack, snap)
        return
    elseif event == "ADDON_ACTION_FORBIDDEN" then
        local stack = debugstack and debugstack(2, 20, 10) or ""
        local snap = CaptureQuickSnapshot()
        RecordIncident("FORBIDDEN", arg1, arg2, stack, snap)
        return
    elseif event == "LUA_WARNING" then
        local stack = debugstack and debugstack(2, 16, 8) or ""
        local msg = SafeStr(arg2 or arg1)
        local addonGuess = msg:match("Interface[/\\]AddOns[/\\]([^/\\]+)") or SafeStr(arg1 or "LUA_WARNING")
        RecordIncident("WARNING", addonGuess, msg, stack, nil)
        return
    end

    -- Ring buffer context events (with throttling for noisy events)
    local now = GetTime and GetTime() or 0
    if event == "UNIT_AURA" then
        local unit = SafeStr(arg1)
        if unit ~= "player" and unit ~= "target" then
            return
        end
        local key = "UNIT_AURA:" .. unit
        if (now - (lastEventThrottle[key] or 0)) < 0.6 then
            return
        end
        lastEventThrottle[key] = now
        PushRingEvent(event, "unit=" .. unit)
    elseif event == "BAG_UPDATE_DELAYED" or event == "QUEST_LOG_UPDATE" then
        if (now - (lastEventThrottle[event] or 0)) < 0.5 then
            return
        end
        lastEventThrottle[event] = now
        PushRingEvent(event, "")
    else
        PushRingEvent(event, "")
    end
end)

--------------------------------------------------------------------------------
-- Slash Commands
--------------------------------------------------------------------------------
SLASH_FOREVERTAINTWATCH1 = "/ftw"
SLASH_FOREVERTAINTWATCH2 = "/taintwatch"
SlashCmdList["FOREVERTAINTWATCH"] = function(rawMsg)
    if not NS.db then
        NS.InitDB()
    end
    local msg = (rawMsg or ""):match("^%s*(.-)%s*$")
    local cmd, rest = msg:match("^(%S*)%s*(.*)$")
    cmd = (cmd or ""):lower()

    if cmd == "" or cmd == "ui" or cmd == "show" then
        if NS.ToggleMainWindow then
            NS.ToggleMainWindow()
        end
    elseif cmd == "scan" then
        if NS.RunTaintScan then
            local res = NS.RunTaintScan(rest ~= "" and rest or nil)
            NS.Print(string.format("扫描完成：共检测 %d 项，发现 %d 处污染（涉及 %d 个插件）。输入 /ftw 切到「污染扫描」查看明细。",
                res.totalChecked, res.taintedCount, res.addonCount))
            if NS.ShowScannerTab then
                NS.ShowScannerTab(res)
            end
        end
    elseif cmd == "base" or cmd == "baseline" then
        if NS.CaptureBaseline then
            local res = NS.CaptureBaseline()
            NS.Print(string.format("已记录污染基线：当前共 %d 处污染。请操作目标插件后输入 /ftw diff 对比新增污染。", res.taintedCount))
        end
    elseif cmd == "diff" then
        if NS.CompareWithBaseline then
            local diff = NS.CompareWithBaseline()
            if not diff then
                NS.Print("尚未记录基线，请先执行 /ftw base。")
            else
                NS.Print(string.format("基线对比完成：新增 %d 处污染，消除 %d 处污染。", #diff.added, #diff.removed))
                for i = 1, math.min(12, #diff.added) do
                    local it = diff.added[i]
                    NS.Print(string.format("  |cffff6666+新增|r [%s] %s", it.taint, it.path))
                end
                if #diff.added > 12 then
                    NS.Print(string.format("  ... 其余 %d 项请打开 /ftw 面板查看", #diff.added - 12))
                end
                if NS.ShowDiffResult then
                    NS.ShowDiffResult(diff)
                end
            end
        end
    elseif cmd == "pages" then
        NS.Print("最近聊天分页（* 表示显示，- 表示无绑定，? 表示无法读取）")
        for _, line in ipairs(NS.db.chatPages or {}) do NS.Print(line) end
    elseif cmd == "taintlog" then
        if rest == "" then
            NS.Print(string.format("当前暴雪原生 taintLog 级别 = %d（日志文件：_forever_/Logs/taint.log）。可用级别为 0、1、2", NS.GetTaintLogLevel()))
        else
            local lv = tonumber(rest)
            if lv ~= 0 and lv ~= 1 and lv ~= 2 then
                NS.Print("无效级别，请输入 0、1 或 2。")
            elseif NS.SetTaintLogLevel(lv) and NS.GetTaintLogLevel() == lv then
                NS.Print(string.format("已将暴雪原生 taintLog 设为 %d（建议 /reload 后复现；排查完毕后设回 0）。", lv))
                if NS.RefreshUI then
                    NS.RefreshUI()
                end
            else
                NS.Print("未能确认修改，当前 taintLog = " .. NS.GetTaintLogLevel())
            end
        end
    elseif cmd == "clear" then
        NS.ClearLogs()
        NS.Print("已清空所有历史拦截与错误日志。")
    elseif cmd == "minimap" then
        NS.db.showMinimapButton = not (NS.db.showMinimapButton ~= false)
        if NS.UpdateMinimapButtonVisibility then
            NS.UpdateMinimapButtonVisibility()
        end
        if NS.RefreshUI then
            NS.RefreshUI()
        end
        NS.Print(NS.db.showMinimapButton and "已显示小地图图标" or "已隐藏小地图图标")
    elseif cmd == "status" then
        local count = (NS.db and NS.db.logs) and #NS.db.logs or 0
        NS.Print(string.format("v%s | 监控=%s | 已存日志=%d 条 | taintLog=%d",
            NS.VERSION, NS.db.enabled and "开启" or "关闭", count, NS.GetTaintLogLevel()))
    else
        NS.Print("可用命令 (v" .. NS.VERSION .. ")：")
        NS.Print("  /ftw              - 打开 / 关闭诊断面板")
        NS.Print("  /ftw scan [关键词] - 主动扫描暴雪 UI 污染（可选按插件名筛选）")
        NS.Print("  /ftw base         - 记录当前污染基线")
        NS.Print("  /ftw diff         - 对比基线，找出刚刚操作新增的污染")
        NS.Print("  /ftw pages - 查看最近聊天分页及 LB/RB 绑定")
        NS.Print("  /ftw taintlog - 查看当前级别，后加 0 关闭、1 简要、2 详细")
        NS.Print("  /ftw clear        - 清空历史日志")
        NS.Print("  /ftw minimap      - 显示 / 隐藏小地图图标")
        NS.Print("  /ftw status       - 查看监控状态")
    end
end
