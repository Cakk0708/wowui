local ADDON_NAME, NS = ...

NS.ADDON_NAME = ADDON_NAME
NS.VERSION = "1.0.0"

NS.DB_DEFAULTS = {
    schemaVersion = 1,
    nextSetSeq = 0,
    panelCollapsed = false,
    autoResolveDeps = true,
    showMinimapButton = true,
    minimapAngle = 220,
    protectedAddons = {},
    sets = {},
    accountSceneRules = {},
    bannerPos = { point = "TOP", x = 0, y = -110 },
}

NS.CHAR_DB_DEFAULTS = {
    useAccountSceneRules = false,
    scenePromptEnabled = true,
    sceneRules = {},
    lastAppliedSetId = nil,
    lastBeforeSwitch = nil,
}

NS.SCENES = {
    { key = "none",    label = "野外 / 日常", desc = "大世界非副本区域" },
    { key = "party",   label = "5人地下城",   desc = "进入 5 人副本时" },
    { key = "raid",    label = "团队副本",    desc = "进入团队副本时" },
    { key = "pvp",     label = "战场",        desc = "进入战场时" },
    { key = "arena",   label = "竞技场",      desc = "进入竞技场时" },
    { key = "resting", label = "主城休息区",  desc = "位于主城/旅店休息区（未绑定时自动回退至野外/日常）" },
}

function NS.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff44ddff[插件方案]|r " .. tostring(msg))
    elseif print then
        print("|cff44ddff[插件方案]|r " .. tostring(msg))
    end
end

local function ApplyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil then
            if type(v) == "table" then
                local copy = {}
                for tk, tv in pairs(v) do
                    copy[tk] = tv
                end
                target[k] = copy
            else
                target[k] = v
            end
        end
    end
end

function NS.InitDB()
    if type(ForeverAddonSetsDB) ~= "table" then
        ForeverAddonSetsDB = {}
    end
    if type(ForeverAddonSetsCharDB) ~= "table" then
        ForeverAddonSetsCharDB = {}
    end
    ApplyDefaults(ForeverAddonSetsDB, NS.DB_DEFAULTS)
    ApplyDefaults(ForeverAddonSetsCharDB, NS.CHAR_DB_DEFAULTS)

    if type(ForeverAddonSetsDB.sets) ~= "table" then
        ForeverAddonSetsDB.sets = {}
    end
    if type(ForeverAddonSetsDB.protectedAddons) ~= "table" then
        ForeverAddonSetsDB.protectedAddons = {}
    end
    if type(ForeverAddonSetsDB.accountSceneRules) ~= "table" then
        ForeverAddonSetsDB.accountSceneRules = {}
    end
    if type(ForeverAddonSetsCharDB.sceneRules) ~= "table" then
        ForeverAddonSetsCharDB.sceneRules = {}
    end

    NS.db = ForeverAddonSetsDB
    NS.charDB = ForeverAddonSetsCharDB
end

function NS.GetActiveSceneRules()
    if NS.charDB and NS.charDB.useAccountSceneRules then
        NS.db.accountSceneRules = NS.db.accountSceneRules or {}
        return NS.db.accountSceneRules
    end
    NS.charDB.sceneRules = NS.charDB.sceneRules or {}
    return NS.charDB.sceneRules
end

function NS.GetSceneRule(sceneKey)
    local rules = NS.GetActiveSceneRules()
    return rules[sceneKey]
end

function NS.SetSceneRule(sceneKey, setId, action)
    local rules = NS.GetActiveSceneRules()
    if not setId or setId == "" then
        rules[sceneKey] = nil
        return
    end
    rules[sceneKey] = {
        setId = setId,
        action = (action == "add") and "add" or "switch",
    }
end

function NS.NotifyAllUI(statusMsg)
    if NS.RefreshSidePanel then
        NS.RefreshSidePanel(statusMsg)
    end
    if NS.RefreshNativeRowPins then
        NS.RefreshNativeRowPins()
    end
    if NS.RefreshSetEditor then
        NS.RefreshSetEditor()
    end
    if NS.RefreshQuickMenu then
        NS.RefreshQuickMenu()
    end
end

--------------------------------------------------------------------------------
-- High-Level Operations Shared Across SidePanel, Minimap, Banner & Slash
--------------------------------------------------------------------------------
function NS.ApplySetAction(setObj, action, opts)
    opts = opts or {}
    if not setObj then
        return false, "未指定方案。"
    end
    if opts.reload and InCombatLockdown and InCombatLockdown() then
        local msg = "战斗中无法重载界面，请脱战后再切换。"
        NS.Print(msg)
        NS.NotifyAllUI(msg)
        return false, msg
    end

    local scopeChar, scopeLabel
    if opts.character ~= nil or opts.forcePlayerScope then
        scopeChar, scopeLabel = NS.AddonAPI.GetPlayerScope()
        if opts.character ~= nil then
            scopeChar = opts.character
        end
    else
        scopeChar, scopeLabel = NS.AddonAPI.GetAddonListScope()
    end

    local catalog = NS.AddonAPI.BuildCatalog(scopeChar)
    local plan = NS.Engine.ComputePlan(setObj, action, catalog, NS.db)

    local ok, err = NS.Engine.ApplyPlan(plan, scopeChar, catalog, NS.charDB, setObj.id, {
        save = opts.save or opts.reload or false,
    })
    if not ok then
        NS.NotifyAllUI(err)
        return false, err
    end

    if opts.reload then
        if plan.changeCount == 0 then
            local msg = string.format("当前配置已符合【%s】，无需重载。", setObj.name)
            NS.Print(msg)
            NS.NotifyAllUI(msg)
            return true, msg
        end
        local reloadOk, reloadErr = NS.AddonAPI.ReloadUI()
        if not reloadOk then
            NS.Print(reloadErr)
            NS.NotifyAllUI(reloadErr)
            return false, reloadErr
        end
        return true
    end

    NS.AddonAPI.RefreshNativeAddonList()
    local actionLabel = (action == "add" and "叠加启用") or (action == "sub" and "移除禁用") or "已切换预览"
    local msg
    if plan.changeCount == 0 then
        msg = string.format("【%s】无变更（当前已符合）。", setObj.name)
    else
        msg = string.format("%s【%s】（+%d / -%d，作用域：%s），点击「重载界面」生效。",
            actionLabel, setObj.name, plan.enableCount, plan.disableCount, scopeLabel or "当前角色")
    end
    NS.NotifyAllUI(msg)
    return true, msg, plan
end

function NS.UndoLastSwitch(opts)
    opts = opts or {}
    if opts.reload and InCombatLockdown and InCombatLockdown() then
        local msg = "战斗中无法重载界面。"
        NS.Print(msg)
        NS.NotifyAllUI(msg)
        return false, msg
    end

    local scopeChar = opts.forcePlayerScope and select(1, NS.AddonAPI.GetPlayerScope()) or select(1, NS.AddonAPI.GetAddonListScope())
    local catalog = NS.AddonAPI.BuildCatalog(scopeChar)
    local plan, err = NS.Engine.ComputeUndoPlan(NS.charDB, catalog, NS.db)
    if not plan then
        NS.Print(err)
        NS.NotifyAllUI(err)
        return false, err
    end

    NS.Engine.ApplyPlan(plan, scopeChar, catalog, NS.charDB, nil, {
        skipUndoSnapshot = true,
        save = opts.save or opts.reload or false,
    })

    if opts.reload then
        local reloadOk, reloadErr = NS.AddonAPI.ReloadUI()
        if not reloadOk then
            NS.Print(reloadErr)
            return false, reloadErr
        end
        return true
    end

    NS.AddonAPI.RefreshNativeAddonList()
    local msg = string.format("已恢复切换前状态（+%d / -%d），点击「重载界面」生效。", plan.enableCount, plan.disableCount)
    NS.NotifyAllUI(msg)
    return true, msg
end

function NS.CommitAndReload()
    if InCombatLockdown and InCombatLockdown() then
        local msg = "战斗中无法重载界面，请脱战后重试。"
        NS.Print(msg)
        NS.NotifyAllUI(msg)
        return false, msg
    end
    NS.AddonAPI.SaveAddOns()
    return NS.AddonAPI.ReloadUI()
end

--------------------------------------------------------------------------------
-- Blizzard ESC -> Options -> AddOns Shortcut
--------------------------------------------------------------------------------
local function RegisterBlizzardOptionsShortcut()
    if not Settings or not Settings.RegisterCanvasLayoutCategory then
        return
    end
    local panel = CreateFrame("Frame")
    panel.name = "ForeverAddonSets 插件方案管理"

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("|cff44ddffForeverAddonSets 插件方案管理|r  v" .. NS.VERSION)

    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    desc:SetWidth(540)
    desc:SetJustifyH("LEFT")
    desc:SetText("基于暴雪原生插件列表扩展的插件方案与组合包管理工具。\n支持一键切换方案、增量叠加/卸下组合包、原生列表行常驻保护锁、前置依赖自动补全，以及进出副本/团本自动切换轻提示。\n\n斜杠命令：/fas 或 /addonsets")

    local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBtn:SetSize(200, 28)
    openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -18)
    openBtn:SetText("打开插件列表与方案面板")
    openBtn:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then
            HideUIPanel(SettingsPanel)
        end
        local ok, err = NS.AddonAPI.OpenNativeAddonList()
        if not ok and err then
            NS.Print(err)
        end
    end)

    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, "ForeverAddonSets")
    if ok and category then
        pcall(Settings.RegisterAddOnCategory, category)
    end
end

--------------------------------------------------------------------------------
-- Slash Commands (/fas, /addonsets)
--------------------------------------------------------------------------------
local function PrintHelp()
    NS.Print("插件方案管理 v" .. NS.VERSION .. " 命令帮助：")
    NS.Print("  /fas                  打开或关闭原生插件列表与方案面板")
    NS.Print("  /fas list             列出所有已保存方案及当前匹配状态")
    NS.Print("  /fas use <方案名>     切换为指定方案（预览模式，不自动重载）")
    NS.Print("  /fas reload <方案名>  切换为指定方案并立即保存重载")
    NS.Print("  /fas add <组合名>     叠加启用组合中的插件（+叠加）")
    NS.Print("  /fas sub <组合名>     禁用组合中的非保护插件（-禁用）")
    NS.Print("  /fas save <方案名>    将当前已启用插件保存/覆盖为方案")
    NS.Print("  /fas undo [reload]    恢复上次切换前的插件配置")
    NS.Print("  /fas minimap          显示 / 隐藏小地图快捷按钮")
    NS.Print("  /fas scene            手动检测当前场景是否需要切换提醒")
end

function NS.HandleSlashCommand(msg)
    local raw = NS.AddonAPI.Trim(msg or "")
    if raw == "" then
        local ok, err = NS.AddonAPI.ToggleNativeAddonList()
        if not ok and err then
            NS.Print(err)
        end
        return
    end

    local cmd, rest = raw:match("^(%S+)%s*(.-)$")
    cmd = (cmd or ""):lower()
    rest = NS.AddonAPI.Trim(rest or "")

    if cmd == "help" or cmd == "?" then
        PrintHelp()
        return
    elseif cmd == "list" then
        local scopeChar = select(1, NS.AddonAPI.GetPlayerScope())
        local catalog = NS.AddonAPI.BuildCatalog(scopeChar)
        if #NS.db.sets == 0 then
            NS.Print("尚未保存任何插件方案。打开插件列表 (/fas) 在右侧面板创建。")
            return
        end
        NS.Print("已保存方案列表（共 " .. tostring(#NS.db.sets) .. " 个）：")
        for i = 1, #NS.db.sets do
            local s = NS.db.sets[i]
            local plan = NS.Engine.ComputePlan(s, "switch", catalog, NS.db)
            local tag = (s.mode == "pack") and "[组合包]" or "[方案]"
            local status = plan.isMatched and "|cff44ff88[当前匹配]|r" or string.format("|cffffcc44(+%d / -%d)|r", plan.enableCount, plan.disableCount)
            NS.Print(string.format("  %d. %s %s (%d个插件) %s", i, tag, s.name, NS.Engine.CountMap(s.addons), status))
        end
        return
    elseif cmd == "use" or cmd == "switch" or cmd == "reload" or cmd == "add" or cmd == "sub" then
        if rest == "" then
            NS.Print("请指定方案名称，例如：/fas " .. cmd .. " 副本方案")
            return
        end
        local setObj = NS.Engine.FindSetByName(NS.db, rest)
        if not setObj then
            NS.Print("未找到方案：" .. rest)
            return
        end
        local action = "switch"
        local doReload = (cmd == "reload")
        if cmd == "add" then
            action = "add"
        elseif cmd == "sub" then
            action = "sub"
        end
        local _, statusMsg = NS.ApplySetAction(setObj, action, {
            reload = doReload,
            save = doReload,
            forcePlayerScope = true,
        })
        if statusMsg and not doReload then
            NS.Print(statusMsg)
        end
        return
    elseif cmd == "save" then
        if rest == "" then
            NS.Print("请指定要保存的方案名称，例如：/fas save 日常精简")
            return
        end
        local scopeChar = select(1, NS.AddonAPI.GetPlayerScope())
        local catalog = NS.AddonAPI.BuildCatalog(scopeChar)
        local snapshot = NS.Engine.CaptureEnabledMap(catalog, { excludeProtected = false })
        local existing = NS.Engine.FindSetByName(NS.db, rest)
        if existing then
            NS.Engine.UpdateSet(NS.db, existing.id, { addons = snapshot })
            NS.Print(string.format("已覆盖更新方案【%s】（共 %d 个插件）。", existing.name, NS.Engine.CountMap(snapshot)))
        else
            local created, err = NS.Engine.CreateSet(NS.db, rest, snapshot, "profile")
            if created then
                NS.Print(string.format("已保存新方案【%s】（共 %d 个插件）。", created.name, NS.Engine.CountMap(snapshot)))
            else
                NS.Print(err or "保存失败。")
            end
        end
        NS.NotifyAllUI()
        return
    elseif cmd == "undo" then
        local doReload = (rest:lower() == "reload")
        local _, statusMsg = NS.UndoLastSwitch({ reload = doReload, forcePlayerScope = true })
        if statusMsg and not doReload then
            NS.Print(statusMsg)
        end
        return
    elseif cmd == "minimap" then
        NS.db.showMinimapButton = not (NS.db.showMinimapButton ~= false)
        if NS.UpdateMinimapButtonVisibility then
            NS.UpdateMinimapButtonVisibility()
        end
        NS.Print(NS.db.showMinimapButton and "已显示小地图快捷按钮。" or "已隐藏小地图快捷按钮。")
        NS.NotifyAllUI()
        return
    elseif cmd == "scene" then
        if NS.CheckSceneNow then
            NS.CheckSceneNow(true)
        end
        return
    end

    NS.Print("未知命令：" .. cmd .. "，输入 /fas help 查看帮助。")
end

--------------------------------------------------------------------------------
-- Lifecycle Bootstrap
--------------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            NS.InitDB()

            SLASH_FOREVERADDONSETS1 = "/fas"
            SLASH_FOREVERADDONSETS2 = "/addonsets"
            SlashCmdList["FOREVERADDONSETS"] = NS.HandleSlashCommand
        elseif arg1 == "Blizzard_AddOnList" then
            if NS.AttachToAddonList then
                NS.AttachToAddonList()
            end
        end
    elseif event == "PLAYER_LOGIN" then
        NS.InitDB()
        RegisterBlizzardOptionsShortcut()
        if NS.AttachToAddonList then
            NS.AttachToAddonList()
        end
        if NS.InitMinimapButton then
            NS.InitMinimapButton()
        end
        if NS.InitSceneWatcher then
            NS.InitSceneWatcher()
        end
    end
end)
