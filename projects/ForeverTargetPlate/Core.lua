local addon, NS = ...
local events = CreateFrame("Frame")
local db, active, previewUntil, lastPadStatus
local function read(fn, ...)
    if not fn then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) then
        return value
    end
end

local function enabled()
    local state = read(C_GamePad and C_GamePad.IsEnabled)
    if state == nil then state = read(GetCVarBool, "GamePadEnable") end
    return state
end

local function inPadMode()
    if not enabled() then return false end
    if active ~= nil then return active end
    -- Before the first input change, use the native bar if already loaded.
    return GamepadMainActionBarFrame and GamepadMainActionBarFrame:IsShown() or false
end

local tooltips
local function lookup()
    if not tooltips and QuestieLoader then
        tooltips = read(QuestieLoader.ImportModule, QuestieLoader, "QuestieTooltips")
    end
    return tooltips and tooltips.lookupByKey
end

local function objectiveLine(row)
    if not row or (issecrettable and issecrettable(row)) then return end
    local done, needed, finished, text = row.numFulfilled, row.numRequired, row.finished, row.text
    if issecretvalue and (issecretvalue(done) or issecretvalue(needed)
        or issecretvalue(finished) or issecretvalue(text)) then return end
    if finished or type(done) ~= "number" or type(needed) ~= "number"
        or needed <= 0 or done >= needed or type(text) ~= "string" or text == "" then return end
    -- Localized objectives often include the counters already.
    if text:find("%d+%s*/%s*%d+") then return text end
    return text .. "  " .. done .. "/" .. needed
end

local function questRows(id)
    if C_QuestLog.IsOnQuest then
        if not C_QuestLog.IsOnQuest(id) then return end
    elseif (C_QuestLog.GetLogIndexForQuestID(id) or 0) <= 0 then
        return
    end
    if C_QuestLog.IsComplete and C_QuestLog.IsComplete(id) then return end
    return C_QuestLog.GetQuestObjectives(id)
end

local function progress(guid)
    local kind, _, _, _, _, npc = strsplit("-", guid)
    if (kind ~= "Creature" and kind ~= "Vehicle") or not npc then return nil, "非怪物目标" end
    local index = lookup()
    if not index then return nil, "Questie 未就绪" end
    local entries = index["m_" .. npc]
    if not entries then return nil, "无关联任务" end

    local quests, lines = {}, {}
    for _, entry in pairs(entries) do
        local id, obj = entry.questId, entry.objective
        -- Questie also registers quest givers and synthetic source items.
        if id and obj and obj.Index and not obj.IsSourceItem and not obj.IsRequiredSourceItem then
            if quests[id] == nil then
                quests[id] = read(questRows, id) or false
            end
            local line = quests[id] and read(objectiveLine, quests[id][obj.Index])
            if line then lines[#lines + 1] = line end
        end
    end
    if #lines == 0 then return nil, "无可显示的未完成计数" end
    table.sort(lines)
    return table.concat(lines, "\n"), "显示 " .. #lines .. " 项"
end

local function targetPlate()
    local plate = read(C_NamePlate and C_NamePlate.GetNamePlateForUnit, "target")
    if plate and read(plate.IsVisible, plate) then return plate end
end

local cachedGUID, content, status, nextRead
local function refresh()
    if not db then return end
    local now = GetTime()
    if previewUntil and now < previewUntil and not InCombatLockdown() then
        return NS.Show(targetPlate() or UIParent, db.questOffset, "击杀目标  6/10\n收集物品  3/8")
    end
    previewUntil = nil
    if not db.enabled or not inPadMode() then return NS.Hide() end
    local guid = read(UnitGUID, "target")
    if not guid then
        lastPadStatus = "无目标或目标信息受限"
        return NS.Hide()
    end
    local plate = targetPlate()
    if not plate then
        lastPadStatus = "目标姓名板不可见"
        return NS.Hide()
    end
    -- Questie's NPC index can be populated after the quest log event.
    if cachedGUID ~= guid or now >= nextRead then
        local ok, text, reason = pcall(progress, guid)
        cachedGUID, nextRead = guid, now + 1
        content = ok and text or nil
        status = ok and reason or "任务数据读取失败"
    end
    lastPadStatus = status
    if not content then return NS.Hide() end
    NS.Show(plate, db.questOffset, content)
end

for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED",
    "GAME_PAD_ACTIVE_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "QUEST_LOG_UPDATE", "BAG_UPDATE_DELAYED",
}) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(self, event, arg)
    if event == "ADDON_LOADED" then
        if arg ~= addon then return end
        self:UnregisterEvent(event)
        ForeverTargetPlateDB = ForeverTargetPlateDB or {}
        db = ForeverTargetPlateDB
        if db.enabled == nil then db.enabled = true end
        -- Older versions positioned a full unit frame with a much larger gap.
        db.questOffset = tonumber(db.questOffset) or 12
        return
    end
    cachedGUID = nil
    if event == "QUEST_LOG_UPDATE" or event == "BAG_UPDATE_DELAYED" then return end
    if event == "GAME_PAD_ACTIVE_CHANGED" then
        active = arg and true or false
    end
    previewUntil = nil
    refresh()
end)

local elapsed = 0
events:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed >= 0.1 then
        elapsed = 0
        refresh()
    end
end)

SLASH_FOREVERTARGETPLATE1 = "/ftp"
SlashCmdList.FOREVERTARGETPLATE = function(msg)
    local cmd, arg = msg:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "toggle" then
        db.enabled = not db.enabled
        previewUntil = nil
    elseif cmd == "preview" then
        if InCombatLockdown() then return print("请脱战后预览。") end
        previewUntil = GetTime() + 5
    elseif cmd == "offset" and tonumber(arg) then
        db.questOffset = math.max(-120, math.min(200, tonumber(arg)))
    elseif cmd ~= "" and cmd ~= "status" then
        return print("/ftp status | toggle | preview | offset 12")
    end
    refresh()
    print("ForeverTargetPlate v1.3.0", db.enabled and "开启" or "关闭",
        "手柄启用", tostring(enabled()), "手柄模式", tostring(inPadMode()),
        lookup() and "Questie 已加载" or "Questie 未就绪", "偏移", db.questOffset,
        "最近手柄状态", lastPadStatus or "未检测")
end
