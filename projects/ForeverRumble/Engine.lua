local _, NS = ...

local playbackToken = 0
local isPlaying = false
local currentPriority = 0
local lastSceneTrigger = {}

NS.gamePadActive = false
NS.lastPlayback = nil

local function Clamp(val, minVal, maxVal)
    if val < minVal then
        return minVal
    end
    if val > maxVal then
        return maxVal
    end
    return val
end

local function Now()
    if GetTime then
        return GetTime()
    end
    return 0
end

local function DebugLog(msg)
    if NS.db and NS.db.debug and DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff44ddff[ForeverRumble]|r " .. tostring(msg))
    end
end

function NS.IsVibrationSupported()
    return C_GamePad ~= nil and type(C_GamePad.SetVibration) == "function"
end

function NS.IsGamePadEnabled()
    if C_GamePad and type(C_GamePad.IsEnabled) == "function" then
        local ok, enabled = pcall(C_GamePad.IsEnabled)
        if ok then
            return enabled and true or false
        end
    end
    if GetCVarBool then
        local ok, enabled = pcall(GetCVarBool, "GamePadEnable")
        if ok then
            return enabled and true or false
        end
    end
    return false
end

function NS.CanVibrate(forceTest)
    if not NS.IsVibrationSupported() then
        return false, "api_unavailable"
    end
    if forceTest then
        return true, "ok"
    end
    if not NS.db or not NS.db.enabled then
        return false, "addon_disabled"
    end
    if not NS.IsGamePadEnabled() then
        return false, "gamepad_disabled"
    end
    if NS.db.onlyWhenGamePadActive and not NS.gamePadActive then
        return false, "gamepad_inactive"
    end
    return true, "ok"
end

local function SafeStopHardware()
    if C_GamePad and type(C_GamePad.StopVibration) == "function" then
        pcall(C_GamePad.StopVibration)
    elseif C_GamePad and type(C_GamePad.SetVibration) == "function" then
        pcall(C_GamePad.SetVibration, "Low", 0)
        pcall(C_GamePad.SetVibration, "High", 0)
    end
end

local function ResolveApiMotor(semanticMotor)
    -- 实测在无限服（macOS / 原生手柄接口）中：
    --   API "High" 驱动低频重震马达，API "Low" 驱动高频轻震马达。
    -- 若其他平台/手柄马达映射相反，可在设置中开启 swapMotors 反转。
    local swap = NS.db and NS.db.swapMotors
    if semanticMotor == "Low" then
        return swap and "Low" or "High"
    elseif semanticMotor == "High" then
        return swap and "High" or "Low"
    end
    return semanticMotor
end

local function SafeSetMotor(motor, strength)
    if not NS.IsVibrationSupported() then
        return
    end
    local s = Clamp(tonumber(strength) or 0, 0, 1)
    if s <= 0 then
        return
    end
    pcall(C_GamePad.SetVibration, ResolveApiMotor(motor), s)
end

function NS.StopVibration()
    playbackToken = playbackToken + 1
    isPlaying = false
    currentPriority = 0
    SafeStopHardware()
end

local function RunStep(token, steps, index, scale)
    if token ~= playbackToken then
        return
    end

    local step = steps[index]
    if not step then
        isPlaying = false
        currentPriority = 0
        SafeStopHardware()
        return
    end

    if step.wait and step.wait > 0 then
        SafeStopHardware()
        if C_Timer and C_Timer.After then
            C_Timer.After(step.wait, function()
                RunStep(token, steps, index + 1, scale)
            end)
        else
            RunStep(token, steps, index + 1, scale)
        end
        return
    end

    local duration = tonumber(step.duration) or 0.08
    if duration < 0.02 then
        duration = 0.02
    end

    -- 每步开始前先清一次马达，避免上一步的低/高频残留
    SafeStopHardware()

    local motor = step.motor or "Low"
    if motor == "Both" then
        local lowS = Clamp((step.lowStrength or step.strength or 0.5) * scale, 0, 1)
        local highS = Clamp((step.highStrength or step.strength or 0.5) * scale, 0, 1)
        if lowS > 0 then
            SafeSetMotor("Low", lowS)
        end
        if highS > 0 then
            SafeSetMotor("High", highS)
        end
    elseif motor == "Low" or motor == "High" then
        local s = Clamp((step.strength or 0.5) * scale, 0, 1)
        if s > 0 then
            SafeSetMotor(motor, s)
        end
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(duration, function()
            RunStep(token, steps, index + 1, scale)
        end)
    else
        isPlaying = false
        currentPriority = 0
        SafeStopHardware()
    end
end

function NS.PlayPattern(patternOrId, opts)
    opts = opts or {}
    local ok, reason = NS.CanVibrate(opts.force)
    if not ok then
        DebugLog("跳过震动（" .. tostring(reason) .. "）：" .. tostring(patternOrId))
        return false, reason
    end

    local steps = patternOrId
    local patternName = "custom"
    if type(patternOrId) == "string" then
        patternName = patternOrId
        steps = NS.PATTERNS[patternOrId]
    end
    if type(steps) ~= "table" or #steps == 0 then
        return false, "invalid_pattern"
    end

    local priority = tonumber(opts.priority) or 5
    if isPlaying and (not opts.force) and priority < currentPriority then
        DebugLog("低优先级跳过：" .. patternName .. " (" .. priority .. " < " .. currentPriority .. ")")
        return false, "lower_priority"
    end

    local masterPct = (NS.db and tonumber(NS.db.masterIntensity)) or 75
    local masterScale = Clamp(masterPct / 100, 0, 1)
    local extraScale = Clamp(tonumber(opts.intensityScale) or 1.0, 0, 1.5)
    local finalScale = Clamp(masterScale * extraScale, 0, 1)

    if finalScale <= 0 then
        if opts.force then
            -- 强制试震时如果全局强度被拉到 0%，给一个保底提示或直接返回
            return false, "zero_intensity"
        end
        return false, "zero_intensity"
    end

    playbackToken = playbackToken + 1
    local token = playbackToken
    isPlaying = true
    currentPriority = priority

    NS.lastPlayback = {
        pattern = patternName,
        source = opts.source or "direct",
        scale = finalScale,
        time = Now(),
    }

    DebugLog(string.format("播放波形 %s (source=%s, scale=%.2f, prio=%d)", patternName, tostring(opts.source or "direct"), finalScale, priority))
    RunStep(token, steps, 1, finalScale)
    return true, "ok"
end

function NS.TriggerScene(sceneId, opts)
    opts = opts or {}
    local scene = NS.SCENE_BY_ID[sceneId]
    if not scene then
        return false, "unknown_scene"
    end

    local sceneCfg = NS.db and NS.db.scenes and NS.db.scenes[sceneId]
    if not opts.force then
        if not sceneCfg or not sceneCfg.enabled then
            return false, "scene_disabled"
        end
        local now = Now()
        local last = lastSceneTrigger[sceneId] or 0
        local cd = tonumber(scene.cooldown) or 0
        if cd > 0 and (now - last) < cd then
            return false, "cooldown"
        end
        lastSceneTrigger[sceneId] = now
    end

    local scenePct = (sceneCfg and tonumber(sceneCfg.intensity)) or scene.defaultIntensity or 100
    local scale = Clamp(scenePct / 100, 0, 1)

    return NS.PlayPattern(scene.patternId, {
        intensityScale = scale,
        priority = scene.priority,
        force = opts.force,
        source = opts.source or ("scene:" .. sceneId),
    })
end

function NS.TestMotor(motor, strength, durationMs)
    if not NS.IsVibrationSupported() then
        return false, "api_unavailable"
    end
    local m = string.lower(tostring(motor or "low"))
    local motorName = "Low"
    if m == "high" or m == "h" then
        motorName = "High"
    elseif m == "both" or m == "b" then
        motorName = "Both"
    end
    local s = Clamp(tonumber(strength) or 0.6, 0.05, 1.0)
    local durSec = Clamp((tonumber(durationMs) or 250) / 1000, 0.03, 3.0)

    local steps
    if motorName == "Both" then
        steps = { { motor = "Both", lowStrength = s, highStrength = s, duration = durSec } }
    else
        steps = { { motor = motorName, strength = s, duration = durSec } }
    end

    -- TestMotor 不乘全局倍率，直接按用户传入强度测试硬件
    playbackToken = playbackToken + 1
    local token = playbackToken
    isPlaying = true
    currentPriority = 100
    NS.lastPlayback = {
        pattern = "test:" .. motorName,
        source = "manual_test",
        scale = s,
        time = Now(),
    }
    RunStep(token, steps, 1, 1.0)
    return true, motorName, s, durSec
end

function NS.ResetCooldowns()
    lastSceneTrigger = {}
end

-- 对外公开轻量接口，供其他 Forever* 插件联动调用
ForeverRumble = ForeverRumble or {}
ForeverRumble.version = NS.VERSION

function ForeverRumble:IsAvailable()
    return NS.IsVibrationSupported() and NS.IsGamePadEnabled()
end

function ForeverRumble:Play(patternOrId, opts)
    return NS.PlayPattern(patternOrId, opts)
end

function ForeverRumble:Trigger(sceneId, opts)
    return NS.TriggerScene(sceneId, opts)
end

function ForeverRumble:Stop()
    NS.StopVibration()
end
