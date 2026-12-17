local ADDON_NAME, NS = ...

NS.DEFAULTS = {
    enabled = true,
    masterIntensity = 75,
    onlyWhenGamePadActive = true,
    lowHealthThreshold = 30,
    swapMotors = false,
    debug = false,
    showMinimapButton = true,
    minimapAngle = 220,
    scenes = {},
}

local lowHealthArmed = true

local function Print(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff44ddff[ForeverRumble]|r " .. tostring(msg))
    end
end
NS.Print = Print

local function IsSecret(val)
    if issecretvalue then
        local ok, res = pcall(issecretvalue, val)
        if ok and res then
            return true
        end
    end
    return false
end

local function InitSceneDefaults(targetScenes, overwrite)
    for _, scene in ipairs(NS.SCENES) do
        local cur = targetScenes[scene.id]
        if overwrite or type(cur) ~= "table" then
            targetScenes[scene.id] = {
                enabled = scene.defaultEnabled and true or false,
                intensity = scene.defaultIntensity or 100,
            }
        else
            if cur.enabled == nil then
                cur.enabled = scene.defaultEnabled and true or false
            end
            if type(cur.intensity) ~= "number" then
                cur.intensity = scene.defaultIntensity or 100
            end
        end
    end
end

function NS.InitDB()
    if type(ForeverRumbleDB) ~= "table" then
        ForeverRumbleDB = {}
    end
    for k, v in pairs(NS.DEFAULTS) do
        if k ~= "scenes" and ForeverRumbleDB[k] == nil then
            ForeverRumbleDB[k] = v
        end
    end
    if type(ForeverRumbleDB.scenes) ~= "table" then
        ForeverRumbleDB.scenes = {}
    end
    InitSceneDefaults(ForeverRumbleDB.scenes, false)
    NS.db = ForeverRumbleDB
end

function NS.ResetDB()
    if type(ForeverRumbleDB) ~= "table" then
        ForeverRumbleDB = {}
    end
    for k, v in pairs(NS.DEFAULTS) do
        if k ~= "scenes" then
            ForeverRumbleDB[k] = v
        end
    end
    ForeverRumbleDB.scenes = {}
    InitSceneDefaults(ForeverRumbleDB.scenes, true)
    NS.db = ForeverRumbleDB
    NS.ResetCooldowns()
    if NS.UpdateMinimapButtonVisibility then
        NS.UpdateMinimapButtonVisibility()
    end
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow("已恢复所有默认设置。")
    end
end

function NS.ToggleEnabled()
    if not NS.db then
        return
    end
    NS.db.enabled = not NS.db.enabled
    if not NS.db.enabled then
        NS.StopVibration()
    end
    Print("手柄震动已" .. (NS.db.enabled and "|cff44ff44开启|r" or "|cffff5555关闭|r"))
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow()
    end
end

local function CheckLowHealth()
    if not UnitHealth or not UnitHealthMax then
        return
    end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then
        lowHealthArmed = false
        return
    end
    local okHp, hp = pcall(UnitHealth, "player")
    local okMax, maxHp = pcall(UnitHealthMax, "player")
    if not okHp or not okMax or IsSecret(hp) or IsSecret(maxHp) then
        return
    end
    if type(hp) ~= "number" or type(maxHp) ~= "number" or maxHp <= 0 then
        return
    end

    local pct = (hp / maxHp) * 100
    local threshold = (NS.db and tonumber(NS.db.lowHealthThreshold)) or 30
    if pct <= threshold then
        if lowHealthArmed then
            lowHealthArmed = false
            NS.TriggerScene("low_health")
        end
    elseif pct >= (threshold + 10) then
        lowHealthArmed = true
    end
end

local function CheckRareLoot(msg)
    if type(msg) ~= "string" or IsSecret(msg) then
        return
    end
    -- 仅响应当前玩家拾取（避免团队/小队他人拾取误触发）
    -- 精良蓝(0070dd) / 史诗紫(a335ee) / 传说橙(ff8000)
    local lower = string.lower(msg)
    local isRareColor = string.find(lower, "|cff0070dd", 1, true)
        or string.find(lower, "|cffa335ee", 1, true)
        or string.find(lower, "|cffff8000", 1, true)
    if not isRareColor then
        return
    end

    -- 过滤明显属于他人的拾取消息（如 "XXX获得了物品"）
    local isSelf = string.find(msg, "你获得了", 1, true)
        or string.find(msg, "你得到了", 1, true)
        or string.find(msg, "You receive loot", 1, true)
        or string.find(msg, "You receive item", 1, true)
    if isSelf then
        NS.TriggerScene("rare_loot")
    end
end

local function CheckBattlefieldConfirm()
    if not GetMaxBattlefieldID or not GetBattlefieldStatus then
        return
    end
    local okMax, maxId = pcall(GetMaxBattlefieldID)
    if not okMax or type(maxId) ~= "number" then
        return
    end
    for i = 1, maxId do
        local okSt, status = pcall(GetBattlefieldStatus, i)
        if okSt and status == "confirm" then
            NS.TriggerScene("ready_check")
            return
        end
    end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_LEAVING_WORLD")
eventFrame:RegisterEvent("PLAYER_LOGOUT")
eventFrame:RegisterEvent("GAME_PAD_ACTIVE_CHANGED")
eventFrame:RegisterEvent("GAME_PAD_DISCONNECTED")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
eventFrame:RegisterEvent("UNIT_SPELLCAST_FAILED")
eventFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
eventFrame:RegisterEvent("UNIT_HEALTH")
eventFrame:RegisterEvent("UNIT_COMBAT")
eventFrame:RegisterEvent("PLAYER_DEAD")
eventFrame:RegisterEvent("LOOT_OPENED")
eventFrame:RegisterEvent("CHAT_MSG_LOOT")
eventFrame:RegisterEvent("QUEST_TURNED_IN")
eventFrame:RegisterEvent("PLAYER_LEVEL_UP")
eventFrame:RegisterEvent("READY_CHECK")
eventFrame:RegisterEvent("LFG_PROPOSAL_SHOW")
eventFrame:RegisterEvent("UPDATE_BATTLEFIELD_STATUS")
eventFrame:RegisterEvent("RESURRECT_REQUEST")

eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            NS.InitDB()
        end
        return
    end

    if event == "PLAYER_LOGIN" then
        if not NS.db then
            NS.InitDB()
        end
        NS.gamePadActive = NS.IsGamePadEnabled()
        if NS.InitMinimapButton then
            NS.InitMinimapButton()
        end
        if NS.RegisterBlizzardOptions then
            NS.RegisterBlizzardOptions()
        end
        return
    end

    if event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" or event == "GAME_PAD_DISCONNECTED" then
        NS.StopVibration()
        if event == "GAME_PAD_DISCONNECTED" then
            NS.gamePadActive = false
        end
        return
    end

    if event == "GAME_PAD_ACTIVE_CHANGED" then
        NS.gamePadActive = arg1 and true or false
        if not NS.gamePadActive then
            NS.StopVibration()
        end
        if NS.RefreshConfigWindow then
            NS.RefreshConfigWindow()
        end
        return
    end

    if not NS.db then
        return
    end

    if event == "PLAYER_REGEN_DISABLED" then
        lowHealthArmed = true
        NS.TriggerScene("combat_enter")
    elseif event == "PLAYER_REGEN_ENABLED" then
        lowHealthArmed = true
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
        if arg1 == "player" then
            NS.TriggerScene("spell_interrupted")
        end
    elseif event == "UNIT_SPELLCAST_FAILED" then
        if arg1 == "player" then
            NS.TriggerScene("spell_failed")
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if arg1 == "player" then
            NS.TriggerScene("spell_cast_succeeded")
        end
    elseif event == "UNIT_HEALTH" then
        if arg1 == "player" then
            CheckLowHealth()
        end
    elseif event == "UNIT_COMBAT" then
        if arg1 == "player" and not IsSecret(arg2) and arg2 == "WOUND" then
            NS.TriggerScene("player_combat_hit")
        end
    elseif event == "PLAYER_DEAD" then
        lowHealthArmed = false
        NS.TriggerScene("player_dead")
    elseif event == "LOOT_OPENED" then
        NS.TriggerScene("loot_opened")
    elseif event == "CHAT_MSG_LOOT" then
        pcall(CheckRareLoot, arg1)
    elseif event == "QUEST_TURNED_IN" then
        NS.TriggerScene("quest_complete")
    elseif event == "PLAYER_LEVEL_UP" then
        NS.TriggerScene("level_up")
    elseif event == "READY_CHECK" or event == "LFG_PROPOSAL_SHOW" then
        NS.TriggerScene("ready_check")
    elseif event == "UPDATE_BATTLEFIELD_STATUS" then
        CheckBattlefieldConfirm()
    elseif event == "RESURRECT_REQUEST" then
        NS.TriggerScene("resurrect_request")
    end
end)

local function PrintStatus()
    local apiOk = NS.IsVibrationSupported()
    local gpEnabled = NS.IsGamePadEnabled()
    local enabledCount = 0
    for _, scene in ipairs(NS.SCENES) do
        local cfg = NS.db and NS.db.scenes and NS.db.scenes[scene.id]
        if cfg and cfg.enabled then
            enabledCount = enabledCount + 1
        end
    end
    Print(string.format(
        "v%s | 总开关：%s | 原生API：%s | 手柄模式：%s | 手柄活跃：%s",
        NS.VERSION,
        (NS.db and NS.db.enabled) and "开" or "关",
        apiOk and "可用" or "不可用",
        gpEnabled and "已开启" or "未开启",
        NS.gamePadActive and "是" or "否"
    ))
    Print(string.format(
        "全局强度：%d%% | 低血量阈值：%d%% | 已启用场景：%d/%d",
        (NS.db and NS.db.masterIntensity) or 75,
        (NS.db and NS.db.lowHealthThreshold) or 30,
        enabledCount,
        #NS.SCENES
    ))
    if NS.lastPlayback then
        Print(string.format(
            "上次震动：%s (来源：%s，强度系数：%.0f%%)",
            tostring(NS.lastPlayback.pattern),
            tostring(NS.lastPlayback.source),
            (NS.lastPlayback.scale or 0) * 100
        ))
    end
end

local function PrintHelp()
    Print("命令帮助：")
    Print("  /frumble 或 /frumble config — 打开/关闭配置窗口")
    Print("  /frumble status — 查看手柄震动状态与统计")
    Print("  /frumble toggle — 开启/关闭手柄震动总开关")
    Print("  /frumble test [low|high|both] [强度0~1] [毫秒] — 手动测试马达（默认 low 0.6 250）")
    Print("  /frumble play <波形名> — 强制播放内置波形（如 level_up / ready_check / alert_proc）")
    Print("  /frumble stop — 立即停止当前震动")
    Print("  /frumble minimap — 显示/隐藏小地图图标")
    Print("  /frumble debug — 开启/关闭调试日志")
    Print("  /frumble reset — 恢复所有默认设置")
end

SLASH_FOREVERRUMBLE1 = "/frumble"
SLASH_FOREVERRUMBLE2 = "/fr"
SlashCmdList["FOREVERRUMBLE"] = function(msg)
    local raw = tostring(msg or "")
    local args = {}
    for token in string.gmatch(raw, "%S+") do
        table.insert(args, token)
    end
    local cmd = string.lower(args[1] or "")

    if cmd == "" or cmd == "config" or cmd == "options" then
        if NS.ToggleConfigWindow then
            NS.ToggleConfigWindow()
        else
            PrintStatus()
        end
    elseif cmd == "status" then
        PrintStatus()
    elseif cmd == "toggle" then
        NS.ToggleEnabled()
    elseif cmd == "stop" then
        NS.StopVibration()
        Print("已停止手柄震动。")
    elseif cmd == "test" then
        local ok, motorOrErr, s, durSec = NS.TestMotor(args[2], args[3], args[4])
        if ok then
            Print(string.format("测试震动：%s 马达，强度 %.0f%%，时长 %dms", motorOrErr, s * 100, math.floor(durSec * 1000 + 0.5)))
        else
            Print("测试失败：" .. tostring(motorOrErr))
        end
    elseif cmd == "play" then
        local patternId = args[2] or "ready_check"
        local ok, reason = NS.PlayPattern(patternId, { force = true, source = "slash_play" })
        if ok then
            Print("播放波形：" .. tostring(patternId))
        else
            Print("播放失败（" .. tostring(reason) .. "）：" .. tostring(patternId))
        end
    elseif cmd == "minimap" then
        if NS.db then
            NS.db.showMinimapButton = not NS.db.showMinimapButton
            if NS.UpdateMinimapButtonVisibility then
                NS.UpdateMinimapButtonVisibility()
            end
            if NS.RefreshConfigWindow then
                NS.RefreshConfigWindow()
            end
            Print("小地图图标已" .. (NS.db.showMinimapButton and "显示" or "隐藏"))
        end
    elseif cmd == "debug" then
        if NS.db then
            NS.db.debug = not NS.db.debug
            if NS.RefreshConfigWindow then
                NS.RefreshConfigWindow()
            end
            Print("调试日志已" .. (NS.db.debug and "开启" or "关闭"))
        end
    elseif cmd == "reset" then
        NS.ResetDB()
        Print("已恢复所有默认设置。")
    else
        PrintHelp()
    end
end
