-- 离线单元测试（不依赖 WoW 客户端，可使用 lua 5.1+ / luajit 运行）
-- 用法：lua projects/ForeverRumble/tests/rumble.lua

local now = 100.0
local scheduled = {}
local motorCalls = {}
local stopCount = 0
local chatLog = {}

function GetTime()
    return now
end

function issecretvalue(v)
    return type(v) == "table" and v.__secret == true
end

DEFAULT_CHAT_FRAME = {
    AddMessage = function(_, msg)
        table.insert(chatLog, msg)
    end,
}

C_Timer = {
    After = function(delay, fn)
        table.insert(scheduled, { at = now + delay, fn = fn })
    end,
}

local function FlushTimers(dt)
    local target = now + dt
    while true do
        local bestIdx = nil
        local bestAt = target + 1
        for i, item in ipairs(scheduled) do
            if item.at <= target and item.at < bestAt then
                bestAt = item.at
                bestIdx = i
            end
        end
        if not bestIdx then
            break
        end
        local item = table.remove(scheduled, bestIdx)
        now = item.at
        item.fn()
    end
    now = target
end

C_GamePad = {
    _enabled = true,
    IsEnabled = function()
        return C_GamePad._enabled
    end,
    SetVibration = function(motor, strength)
        table.insert(motorCalls, { motor = motor, strength = strength, t = now })
    end,
    StopVibration = function()
        stopCount = stopCount + 1
    end,
}

local registeredFrames = {}
function CreateFrame(frameType, name, parent, template)
    local scripts = {}
    local events = {}
    local f = {
        frameType = frameType,
        name = name,
        _shown = true,
        RegisterEvent = function(_, ev)
            events[ev] = true
        end,
        SetScript = function(_, k, fn)
            scripts[k] = fn
        end,
        GetScript = function(_, k)
            return scripts[k]
        end,
        FireEvent = function(self, ev, ...)
            if events[ev] and scripts.OnEvent then
                scripts.OnEvent(self, ev, ...)
            end
        end,
    }
    table.insert(registeredFrames, f)
    return f
end

SlashCmdList = {}

local NS = {}
local base = "projects/ForeverRumble/"
assert(loadfile(base .. "Patterns.lua"))("ForeverRumble", NS)
assert(loadfile(base .. "Engine.lua"))("ForeverRumble", NS)
assert(loadfile(base .. "Core.lua"))("ForeverRumble", NS)

local coreFrame = registeredFrames[1]
coreFrame:FireEvent("ADDON_LOADED", "ForeverRumble")
coreFrame:FireEvent("PLAYER_LOGIN")

assert(NS.db ~= nil, "DB should initialize")
assert(NS.db.masterIntensity == 75, "Default masterIntensity should be 75")
assert(NS.gamePadActive == true, "gamePadActive should initialize true when C_GamePad.IsEnabled()")

-- 1. 测试进入战斗震动（语义 Low 默认映射到底层 API "High" 低频重震马达）
motorCalls = {}
stopCount = 0
coreFrame:FireEvent("PLAYER_REGEN_DISABLED")
assert(#motorCalls == 1, "combat_enter should fire 1 motor call")
assert(motorCalls[1].motor == "High", "combat_enter semantic Low should map to API High by default")
FlushTimers(0.20)
assert(stopCount >= 2, "StopVibration should run before step and after completion")

-- 2. 测试冷却防粘连
motorCalls = {}
coreFrame:FireEvent("PLAYER_REGEN_DISABLED")
assert(#motorCalls == 0, "combat_enter should respect cooldown")

-- 3. 测试低优先级不能打断高优先级，高优先级可以打断低优先级
FlushTimers(5.0)
motorCalls = {}
local okHigh = NS.PlayPattern("level_up", { priority = 10, source = "test" })
assert(okHigh, "high priority pattern should start")
local okLow, reason = NS.PlayPattern("spell_failed", { priority = 2, source = "test" })
assert(not okLow and reason == "lower_priority", "low priority should be blocked")
FlushTimers(2.0)

-- 4. 测试切换为键鼠后不触发震动
coreFrame:FireEvent("GAME_PAD_ACTIVE_CHANGED", false)
motorCalls = {}
local okInactive, inactiveReason = NS.TriggerScene("quest_complete")
assert(not okInactive and inactiveReason == "gamepad_inactive", "should skip when gamepad inactive")

-- 5. 测试强制试震在手柄待机时仍可执行
local okForce = NS.TriggerScene("quest_complete", { force = true })
assert(okForce, "forced preview should work even when gamepad inactive")
FlushTimers(1.0)

-- 6. 测试外部公共 API
coreFrame:FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
assert(ForeverRumble:IsAvailable() == true, "public API IsAvailable should be true")
local okApi = ForeverRumble:Play("alert_proc")
assert(okApi == true, "public API Play should succeed")
FlushTimers(1.0)

print("All ForeverRumble offline tests passed!")
