local _, NS = ...

-- Strictly read-only issecurevariable() scanner & baseline diff engine.
-- Never writes to any Blizzard table or frame.

local GLOBAL_WATCH_LIST = {
    -- Core UI management functions & offsets
    "HideUIPanel",
    "ShowUIPanel",
    "CloseSpecialWindows",
    "UIParent_ManageFramePositions",
    "StaticPopup_Show",
    "StaticPopup_Hide",
    "CONTAINER_OFFSET_X",
    "CONTAINER_OFFSET_Y",
    "ObjectiveTracker_Update",
    -- Key Blizzard frames (global reference check)
    "ObjectiveTrackerFrame",
    "QuestWatchFrame",
    "WatchFrame",
    "UIParentRightManagedFrameContainer",
    "EditModeManagerFrame",
    "SettingsPanel",
    "GameMenuFrame",
    "GameTooltip",
    "EssentialCooldownViewer",
    "UtilityCooldownViewer",
    "BuffIconCooldownViewer",
    "BuffBarCooldownViewer",
    "CooldownViewerSettings",
    "MainMenuBar",
    "ActionButton1",
    "OverrideActionBar",
    -- Native chat tab selection and gamepad focus handoff
    "GENERAL_CHAT_DOCK",
    "SELECTED_CHAT_FRAME",
    "FCFDock_SelectWindow",
    "FCFDock_UpdateTabs",
    "FCF_CheckShowChatFrame",
    "FCF_Tab_OnClick",
    "FCF_OpenTemporaryWindow",
    -- Forever GamePad & shared callback systems
    "FrameControlsManager",
    "InputBindingManager",
    "BindingSetFactory",
    "GlobalCallbackRegistry",
    "EventRegistry",
    "LootFrame",
}

local TABLE_WATCH_LIST = {
    { name = "UISpecialFrames", maxKeys = 120 },
    { name = "UIPanelWindows", maxKeys = 160 },
}

local FRAME_FIELD_WATCH_LIST = {
    -- Quest tracker & layout
    { name = "ObjectiveTrackerFrame", maxKeys = 240 },
    { name = "QuestWatchFrame", maxKeys = 180 },
    { name = "WatchFrame", maxKeys = 180 },
    { name = "UIParentRightManagedFrameContainer", maxKeys = 160 },
    { name = "EditModeManagerFrame", maxKeys = 160 },
    { name = "GENERAL_CHAT_DOCK", maxKeys = 120 },
    -- Menus & dialogs
    { name = "SettingsPanel", maxKeys = 180 },
    { name = "GameMenuFrame", maxKeys = 120 },
    { name = "StaticPopup1", maxKeys = 120 },
    { name = "StaticPopup2", maxKeys = 120 },
    -- Cooldown Manager (CDM / ForeverAuraWatch related)
    { name = "EssentialCooldownViewer", maxKeys = 200 },
    { name = "UtilityCooldownViewer", maxKeys = 200 },
    { name = "BuffIconCooldownViewer", maxKeys = 200 },
    { name = "BuffBarCooldownViewer", maxKeys = 200 },
    { name = "CooldownViewerSettings", maxKeys = 160 },
    -- Tooltip & Action Bars & Unit Frames
    { name = "GameTooltip", maxKeys = 200 },
    { name = "MainMenuBar", maxKeys = 160 },
    { name = "ActionButton1", maxKeys = 160 },
    { name = "OverrideActionBar", maxKeys = 120 },
    { name = "PlayerFrame", maxKeys = 120 },
    { name = "TargetFrame", maxKeys = 120 },
    { name = "CompactRaidFrameContainer", maxKeys = 120 },
    -- Forever GamePad UI & LootFrame (Blizzard_GamepadSharedUtility)
    { name = "FrameControlsManager", maxKeys = 200 },
    { name = "InputBindingManager", maxKeys = 200 },
    { name = "BindingSetFactory", maxKeys = 160 },
    { name = "GlobalCallbackRegistry", maxKeys = 120 },
    { name = "EventRegistry", maxKeys = 120 },
    { name = "LootFrame", maxKeys = 160 },
}

local lastScanResult = nil
local baselineSnapshot = nil

local function SafeIsSecureGlobal(key)
    if not issecurevariable then
        return true, nil
    end
    local ok, isSec, taint = pcall(issecurevariable, key)
    if not ok then
        return true, nil
    end
    return isSec and true or false, taint
end

local function SafeIsSecureField(tbl, key)
    if not issecurevariable then
        return true, nil
    end
    local ok, isSec, taint = pcall(issecurevariable, tbl, key)
    if not ok then
        return true, nil
    end
    return isSec and true or false, taint
end

local function MatchFilter(taintName, path, filterLower)
    if not filterLower or filterLower == "" then
        return true
    end
    local tLow = string.lower(NS.SafeStr(taintName))
    local pLow = string.lower(NS.SafeStr(path))
    return (tLow:find(filterLower, 1, true) ~= nil) or (pLow:find(filterLower, 1, true) ~= nil)
end

function NS.RunTaintScan(filterText)
    local filterLower = (type(filterText) == "string" and filterText ~= "") and string.lower(filterText) or nil
    local findings = {}
    local byAddon = {}
    local pathMap = {}
    local totalChecked = 0

    local function AddFinding(path, taint, category)
        local taintStr = NS.SafeStr(taint or "<anonymous>")
        pathMap[path] = taintStr
        if not MatchFilter(taintStr, path, filterLower) then
            return
        end
        local item = {
            path = path,
            taint = taintStr,
            category = category,
        }
        table.insert(findings, item)
        if not byAddon[taintStr] then
            byAddon[taintStr] = {}
        end
        table.insert(byAddon[taintStr], item)
    end

    -- 1. Global variables & functions
    for _, gName in ipairs(GLOBAL_WATCH_LIST) do
        if _G[gName] ~= nil then
            totalChecked = totalChecked + 1
            local isSec, taint = SafeIsSecureGlobal(gName)
            if not isSec then
                AddFinding("_G." .. gName, taint, "global")
            end
        end
    end

    -- 2. Shared Blizzard tables
    for _, spec in ipairs(TABLE_WATCH_LIST) do
        local tbl = _G[spec.name]
        if type(tbl) == "table" then
            local checked = 0
            local ok = pcall(function()
                for k, v in pairs(tbl) do
                    checked = checked + 1
                    totalChecked = totalChecked + 1
                    local isSec, taint = SafeIsSecureField(tbl, k)
                    if not isSec then
                        local keyLabel = NS.SafeStr(k)
                        if spec.name == "UISpecialFrames" and type(v) == "string" then
                            keyLabel = keyLabel .. "=" .. v
                        end
                        AddFinding(spec.name .. "[" .. keyLabel .. "]", taint, "table")
                    end
                    if checked >= (spec.maxKeys or 150) then
                        break
                    end
                end
            end)
            if not ok then
                -- Ignore protected iteration failures safely
            end
        end
    end

    -- 3. Critical Blizzard frame fields
    for _, spec in ipairs(FRAME_FIELD_WATCH_LIST) do
        local frame = _G[spec.name]
        if type(frame) == "table" then
            local checked = 0
            pcall(function()
                for k in pairs(frame) do
                    if k ~= 0 then -- skip userdata widget handle key 0
                        checked = checked + 1
                        totalChecked = totalChecked + 1
                        local isSec, taint = SafeIsSecureField(frame, k)
                        if not isSec then
                            AddFinding(spec.name .. "." .. NS.SafeStr(k), taint, "frame")
                        end
                        if checked >= (spec.maxKeys or 180) then
                            break
                        end
                    end
                end
            end)
        end
    end

    -- Check only navigation fields. Avoid reading messages or edit box contents.
    local dock = GENERAL_CHAT_DOCK
    local frames = dock and dock.DOCKED_CHAT_FRAMES
    if type(frames) == "table" then
        local function checkFields(frame, label, keys)
            if not frame then return end
            for _, key in ipairs(keys) do
                totalChecked = totalChecked + 1
                local secure, owner = SafeIsSecureField(frame, key)
                if not secure then AddFinding(label .. "." .. key, owner, "frame") end
            end
        end
        pcall(function()
            for index, frame in ipairs(frames) do
                local secure, owner = SafeIsSecureField(frames, index)
                totalChecked = totalChecked + 1
                if not secure then
                    AddFinding("GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES[" .. index .. "]", owner, "frame")
                end
                local name = frame:GetName()
                if name then
                    checkFields(frame, name, {"SetGamepadFocus", "isDocked", "dock", "editBox", "ScrollToBottom"})
                    checkFields(_G[name .. "Tab"], name .. "Tab", {"mouseOverAlpha", "noMouseAlpha", "selected"})
                end
            end
        end)
    end

    -- Sort grouped addons by finding count descending
    local groups = {}
    for addonName, list in pairs(byAddon) do
        table.sort(list, function(a, b)
            return a.path < b.path
        end)
        table.insert(groups, {
            addon = addonName,
            count = #list,
            items = list,
        })
    end
    table.sort(groups, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.addon < b.addon
    end)

    local result = {
        timestamp = date and date("%Y-%m-%d %H:%M:%S") or "",
        filter = filterText or "",
        totalChecked = totalChecked,
        taintedCount = #findings,
        addonCount = #groups,
        findings = findings,
        groups = groups,
        pathMap = pathMap,
    }
    lastScanResult = result
    return result
end

function NS.GetLastScanResult()
    return lastScanResult
end

-- Fast snapshot attached to ADDON_ACTION_BLOCKED incidents (capped at 25 lines)
function NS.RunQuickTaintSnapshot()
    local res = NS.RunTaintScan(nil)
    local lines = {}
    for _, g in ipairs(res.groups) do
        for _, item in ipairs(g.items) do
            table.insert(lines, string.format("[%s] %s", g.addon, item.path))
            if #lines >= 25 then
                table.insert(lines, string.format("...（共 %d 处污染，已截断）", res.taintedCount))
                return lines
            end
        end
    end
    return lines
end

--------------------------------------------------------------------------------
-- Baseline & Diff
--------------------------------------------------------------------------------
function NS.CaptureBaseline()
    local res = NS.RunTaintScan(nil)
    baselineSnapshot = {
        timestamp = res.timestamp,
        taintedCount = res.taintedCount,
        pathMap = res.pathMap,
    }
    return res
end

function NS.HasBaseline()
    return baselineSnapshot ~= nil
end

function NS.GetBaselineTimestamp()
    return baselineSnapshot and baselineSnapshot.timestamp or nil
end

function NS.CompareWithBaseline()
    if not baselineSnapshot then
        return nil
    end
    local current = NS.RunTaintScan(nil)
    local added = {}
    local removed = {}

    for path, curTaint in pairs(current.pathMap) do
        local oldTaint = baselineSnapshot.pathMap[path]
        if not oldTaint or oldTaint ~= curTaint then
            table.insert(added, {
                path = path,
                taint = curTaint,
                prevTaint = oldTaint,
            })
        end
    end

    for path, oldTaint in pairs(baselineSnapshot.pathMap) do
        if not current.pathMap[path] then
            table.insert(removed, {
                path = path,
                taint = oldTaint,
            })
        end
    end

    table.sort(added, function(a, b)
        if a.taint ~= b.taint then
            return a.taint < b.taint
        end
        return a.path < b.path
    end)
    table.sort(removed, function(a, b)
        if a.taint ~= b.taint then
            return a.taint < b.taint
        end
        return a.path < b.path
    end)

    return {
        baselineTime = baselineSnapshot.timestamp,
        currentTime = current.timestamp,
        added = added,
        removed = removed,
        currentTotal = current.taintedCount,
    }
end

--------------------------------------------------------------------------------
-- Text Formatters
--------------------------------------------------------------------------------
function NS.FormatScanReport(res)
    if not res then
        return "尚未执行污染扫描。点击「立即扫描」或输入 /ftw scan。"
    end
    local lines = {
        "=== ForeverTaintWatch 主动污染扫描报告 ===",
        string.format("时间: %s | 检测项: %d | 发现污染: %d 处 | 涉及插件: %d 个%s",
            res.timestamp,
            res.totalChecked,
            res.taintedCount,
            res.addonCount,
            (res.filter and res.filter ~= "") and (" | 筛选: " .. res.filter) or ""
        ),
    }
    if res.taintedCount == 0 then
        table.insert(lines, "")
        table.insert(lines, "未在监控的暴雪关键全局/框体中检测到污染。")
        return table.concat(lines, "\n")
    end

    for _, g in ipairs(res.groups) do
        table.insert(lines, "")
        table.insert(lines, string.format("[%s] (%d 处)", g.addon, g.count))
        for _, item in ipairs(g.items) do
            table.insert(lines, "  - " .. item.path)
        end
    end
    return table.concat(lines, "\n")
end

function NS.FormatDiffReport(diff)
    if not diff then
        return "尚未记录基线。请先点击「记录基线」（或 /ftw base），操作目标插件后再点「对比新增污染」。"
    end
    local lines = {
        "=== ForeverTaintWatch 基线对比报告 (Baseline Diff) ===",
        string.format("基线时间: %s -> 当前时间: %s", diff.baselineTime, diff.currentTime),
        string.format("新增污染: %d 处 | 消除污染: %d 处 | 当前总计: %d 处",
            #diff.added, #diff.removed, diff.currentTotal),
    }
    if #diff.added > 0 then
        table.insert(lines, "")
        table.insert(lines, "--- 新增污染 ---")
        for _, it in ipairs(diff.added) do
            local extra = it.prevTaint and (" (原: " .. it.prevTaint .. ")") or ""
            table.insert(lines, string.format("  + [%s] %s%s", it.taint, it.path, extra))
        end
    else
        table.insert(lines, "")
        table.insert(lines, "本次操作未新增监控范围内的 UI 污染。")
    end

    if #diff.removed > 0 then
        table.insert(lines, "")
        table.insert(lines, "--- 已消除污染 ---")
        for _, it in ipairs(diff.removed) do
            table.insert(lines, string.format("  - [%s] %s", it.taint, it.path))
        end
    end

    return table.concat(lines, "\n")
end
