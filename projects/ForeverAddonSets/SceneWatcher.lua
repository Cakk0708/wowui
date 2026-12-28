local _, NS = ...

-- Scene detection state machine for dungeon / raid / pvp / arena / open world / resting
local watcherFrame = nil
local debounceToken = 0
local pendingCombatCheck = false
local ignoredSignature = nil
local activePromptSignature = nil

local SCENE_LABELS = {}
for i = 1, #NS.SCENES do
    SCENE_LABELS[NS.SCENES[i].key] = NS.SCENES[i].label
end

function NS.GetSceneLabel(sceneKey)
    return SCENE_LABELS[sceneKey] or sceneKey or "未知场景"
end

function NS.DetectCurrentScene()
    local instanceName, instanceType, _, _, _, _, _, instanceMapID
    if GetInstanceInfo then
        instanceName, instanceType, _, _, _, _, _, instanceMapID = GetInstanceInfo()
    end

    local sceneKey = "none"
    if instanceType == "party" then
        sceneKey = "party"
    elseif instanceType == "raid" then
        sceneKey = "raid"
    elseif instanceType == "pvp" then
        sceneKey = "pvp"
    elseif instanceType == "arena" then
        sceneKey = "arena"
    else
        -- Open world / non-instance: use "resting" only if the user explicitly bound a resting rule
        if IsResting and IsResting() and NS.GetSceneRule and NS.GetSceneRule("resting") then
            sceneKey = "resting"
        else
            sceneKey = "none"
        end
    end

    return {
        key = sceneKey,
        label = NS.GetSceneLabel(sceneKey),
        instanceName = instanceName or "",
        instanceType = instanceType or "none",
        instanceMapID = instanceMapID or 0,
    }
end

function NS.IgnoreCurrentScenePrompt()
    if activePromptSignature then
        ignoredSignature = activePromptSignature
    end
    if NS.HideSceneBanner then
        NS.HideSceneBanner()
    end
end

function NS.CheckSceneNow(isManual)
    if not NS.db or not NS.charDB then
        return
    end
    if not isManual and NS.charDB.scenePromptEnabled == false then
        if NS.HideSceneBanner then
            NS.HideSceneBanner()
        end
        return
    end

    if InCombatLockdown and InCombatLockdown() then
        if isManual then
            NS.Print("战斗中无法检测并弹出场景切换提示，脱战后将自动检测。")
        end
        pendingCombatCheck = true
        return
    end

    local scene = NS.DetectCurrentScene()
    local rule = NS.GetSceneRule(scene.key)
    if not rule or not rule.setId then
        activePromptSignature = nil
        if NS.HideSceneBanner then
            NS.HideSceneBanner()
        end
        if isManual then
            NS.Print(string.format("当前场景【%s】未绑定插件方案，可在插件列表右侧「场景切换」页签设置。", scene.label))
        end
        return
    end

    local setObj = NS.Engine.FindSetById(NS.db, rule.setId)
    if not setObj then
        activePromptSignature = nil
        if NS.HideSceneBanner then
            NS.HideSceneBanner()
        end
        return
    end

    local action = (rule.action == "add") and "add" or "switch"
    local scopeChar = select(1, NS.AddonAPI.GetPlayerScope())
    local catalog = NS.AddonAPI.BuildCatalog(scopeChar)
    local plan = NS.Engine.ComputePlan(setObj, action, catalog, NS.db)

    if plan.changeCount == 0 then
        activePromptSignature = nil
        if NS.HideSceneBanner then
            NS.HideSceneBanner()
        end
        if isManual then
            NS.Print(string.format("当前场景【%s】已符合绑定方案【%s】，无需切换。", scene.label, setObj.name))
        end
        return
    end

    local sig = string.format("%s:%s:%s:%s",
        scene.key, tostring(scene.instanceMapID), tostring(setObj.id), action)

    if not isManual and ignoredSignature == sig then
        return
    end

    activePromptSignature = sig
    if NS.ShowSceneBanner then
        NS.ShowSceneBanner({
            scene = scene,
            setObj = setObj,
            action = action,
            plan = plan,
            catalog = catalog,
            signature = sig,
        })
    end
end

local function ScheduleSceneCheck(delaySeconds)
    debounceToken = debounceToken + 1
    local myToken = debounceToken
    if C_Timer and C_Timer.After then
        C_Timer.After(delaySeconds or 0.8, function()
            if myToken ~= debounceToken then
                return
            end
            NS.CheckSceneNow(false)
        end)
    else
        NS.CheckSceneNow(false)
    end
end

function NS.InitSceneWatcher()
    if watcherFrame then
        return
    end

    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    f:RegisterEvent("PLAYER_UPDATE_RESTING")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")

    f:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" then
            if pendingCombatCheck then
                pendingCombatCheck = false
                ScheduleSceneCheck(0.4)
            end
            return
        end
        ScheduleSceneCheck(0.8)
    end)

    watcherFrame = f
    -- Initial check slightly after login settles
    ScheduleSceneCheck(1.5)
end
