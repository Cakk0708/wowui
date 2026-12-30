local ADDON_NAME, NS = ...

NS.ADDON_NAME = ADDON_NAME
NS.VERSION = "1.0.0"

local AddonAPI = {}
NS.AddonAPI = AddonAPI

local ENABLE_STATE_NONE = (Enum and Enum.AddOnEnableState and Enum.AddOnEnableState.None) or 0
local ENABLE_STATE_SOME = (Enum and Enum.AddOnEnableState and Enum.AddOnEnableState.Some) or 1
local ENABLE_STATE_ALL = (Enum and Enum.AddOnEnableState and Enum.AddOnEnableState.All) or 2

AddonAPI.ENABLE_STATE_NONE = ENABLE_STATE_NONE
AddonAPI.ENABLE_STATE_SOME = ENABLE_STATE_SOME
AddonAPI.ENABLE_STATE_ALL = ENABLE_STATE_ALL

local function StripColorCodes(text)
    if type(text) ~= "string" then
        return ""
    end
    local cleaned = text:gsub("|c%x%x%x%x%x%x%x%x", "")
    cleaned = cleaned:gsub("|r", "")
    cleaned = cleaned:gsub("|T.-|t", "")
    cleaned = cleaned:gsub("|A.-|a", "")
    return cleaned
end
AddonAPI.StripColorCodes = StripColorCodes

function AddonAPI.Trim(s)
    if type(s) ~= "string" then
        return ""
    end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

--------------------------------------------------------------------------------
-- Low-level C_AddOns compatibility wrappers (WoW 11.x / 12.x / Forever 16001)
--------------------------------------------------------------------------------
function AddonAPI.GetNumAddOns()
    if C_AddOns and C_AddOns.GetNumAddOns then
        return C_AddOns.GetNumAddOns() or 0
    end
    if GetNumAddOns then
        return GetNumAddOns() or 0
    end
    return 0
end

function AddonAPI.GetAddOnInfo(indexOrName)
    if C_AddOns and C_AddOns.GetAddOnInfo then
        return C_AddOns.GetAddOnInfo(indexOrName)
    end
    if GetAddOnInfo then
        return GetAddOnInfo(indexOrName)
    end
    return nil
end

function AddonAPI.GetAddOnMetadata(indexOrName, field)
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        local ok, val = pcall(C_AddOns.GetAddOnMetadata, indexOrName, field)
        if ok then
            return val
        end
    end
    if GetAddOnMetadata then
        local ok, val = pcall(GetAddOnMetadata, indexOrName, field)
        if ok then
            return val
        end
    end
    return nil
end

function AddonAPI.IsAddOnLoaded(indexOrName)
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        local loaded, finished = C_AddOns.IsAddOnLoaded(indexOrName)
        return loaded and true or false, finished and true or false
    end
    if IsAddOnLoaded then
        local loaded, finished = IsAddOnLoaded(indexOrName)
        return loaded and true or false, finished and true or false
    end
    return false, false
end

function AddonAPI.IsAddOnLoadOnDemand(indexOrName)
    if C_AddOns and C_AddOns.IsAddOnLoadOnDemand then
        local ok, lod = pcall(C_AddOns.IsAddOnLoadOnDemand, indexOrName)
        if ok then
            return lod and true or false
        end
    end
    if IsAddOnLoadOnDemand then
        local ok, lod = pcall(IsAddOnLoadOnDemand, indexOrName)
        if ok then
            return lod and true or false
        end
    end
    return false
end

function AddonAPI.GetAddOnDependencies(indexOrName)
    if C_AddOns and C_AddOns.GetAddOnDependencies then
        return C_AddOns.GetAddOnDependencies(indexOrName)
    end
    if GetAddOnDependencies then
        return GetAddOnDependencies(indexOrName)
    end
    return nil
end

-- Modern C_AddOns.GetAddOnEnableState takes (nameOrIndex, character)
-- Legacy global GetAddOnEnableState took (character, nameOrIndex)
function AddonAPI.GetAddOnEnableState(indexOrName, character)
    if C_AddOns and C_AddOns.GetAddOnEnableState then
        local ok, state = pcall(C_AddOns.GetAddOnEnableState, indexOrName, character)
        if ok and type(state) == "number" then
            return state
        end
    end
    if GetAddOnEnableState then
        local ok, state = pcall(GetAddOnEnableState, character, indexOrName)
        if ok and type(state) == "number" then
            return state
        end
    end
    return ENABLE_STATE_NONE
end

function AddonAPI.IsAddOnEnabled(indexOrName, character)
    local state = AddonAPI.GetAddOnEnableState(indexOrName, character)
    if character == nil then
        -- When viewing "All characters", state == 2 (All) or 1 (Some) means enabled for at least some
        return state == ENABLE_STATE_ALL
    end
    return state > ENABLE_STATE_NONE
end

function AddonAPI.EnableAddOn(indexOrName, character)
    if C_AddOns and C_AddOns.EnableAddOn then
        return pcall(C_AddOns.EnableAddOn, indexOrName, character)
    end
    if EnableAddOn then
        return pcall(EnableAddOn, indexOrName, character)
    end
    return false
end

function AddonAPI.DisableAddOn(indexOrName, character)
    if C_AddOns and C_AddOns.DisableAddOn then
        return pcall(C_AddOns.DisableAddOn, indexOrName, character)
    end
    if DisableAddOn then
        return pcall(DisableAddOn, indexOrName, character)
    end
    return false
end

function AddonAPI.SaveAddOns()
    if C_AddOns and C_AddOns.SaveAddOns then
        return pcall(C_AddOns.SaveAddOns)
    end
    if SaveAddOns then
        return pcall(SaveAddOns)
    end
    return false
end

function AddonAPI.ResetAddOns()
    if C_AddOns and C_AddOns.ResetAddOns then
        return pcall(C_AddOns.ResetAddOns)
    end
    if ResetAddOns then
        return pcall(ResetAddOns)
    end
    return false
end

function AddonAPI.ReloadUI()
    if InCombatLockdown and InCombatLockdown() then
        return false, "战斗中无法重载界面，请脱战后再试。"
    end
    if C_UI and C_UI.Reload then
        C_UI.Reload()
        return true
    end
    if ReloadUI then
        ReloadUI()
        return true
    end
    return false, "当前客户端未提供 Reload 接口。"
end

--------------------------------------------------------------------------------
-- Character Scope Inspection (Read-Only Sync with Blizzard AddonList)
--------------------------------------------------------------------------------
function AddonAPI.GetPlayerScope()
    local name = UnitName and UnitName("player") or nil
    if name and name ~= "" then
        return name, name
    end
    local guid = UnitGUID and UnitGUID("player") or nil
    if guid and guid ~= "" then
        return guid, "当前角色"
    end
    return nil, "全部角色"
end

function AddonAPI.GetAddonListScope()
    local playerChar, playerLabel = AddonAPI.GetPlayerScope()

    -- Inspect Blizzard AddonList dropdown/character state read-only
    if AddonList and AddonList:IsShown() then
        -- Modern 11.x/12.x AddonList may expose GetCharacterGuid or selectedCharacter / character
        if type(AddonList.GetCharacterGuid) == "function" then
            local ok, val = pcall(AddonList.GetCharacterGuid, AddonList)
            if ok then
                if val == nil or val == "" or val == true or val == "ALL" then
                    return nil, "全部角色"
                end
                if type(val) == "string" then
                    local playerGuid = UnitGUID and UnitGUID("player")
                    if playerGuid and val == playerGuid then
                        return val, playerLabel
                    end
                    return val, val
                end
            end
        end

        local sel = AddonList.selectedCharacter
        if sel == nil then
            sel = AddonList.character
        end
        if sel ~= nil then
            if sel == true or sel == "" or sel == "ALL" then
                return nil, "全部角色"
            end
            if type(sel) == "string" then
                local playerGuid = UnitGUID and UnitGUID("player")
                if playerGuid and sel == playerGuid then
                    return sel, playerLabel
                end
                return sel, sel
            end
        end

        -- Legacy dropdown check
        if AddonCharacterDropDown and UIDropDownMenu_GetSelectedValue then
            local ok, val = pcall(UIDropDownMenu_GetSelectedValue, AddonCharacterDropDown)
            if ok then
                if val == true or val == nil or val == "" then
                    return nil, "全部角色"
                end
                if type(val) == "string" then
                    return val, val
                end
            end
        end

        -- Fallback: check Dropdown button text if available
        if AddonList.Dropdown and AddonList.Dropdown.Text and AddonList.Dropdown.Text.GetText then
            local ok, txt = pcall(AddonList.Dropdown.Text.GetText, AddonList.Dropdown.Text)
            if ok and type(txt) == "string" and txt ~= "" then
                if txt == ALL or txt == "全部" or txt == "All" then
                    return nil, "全部角色"
                end
                if txt == playerLabel then
                    return playerChar, playerLabel
                end
                return txt, txt
            end
        end
    end

    return playerChar, playerLabel
end

function AddonAPI.HasPendingAddonListChanges()
    if AddonList_HasAnyChanged then
        local ok, changed = pcall(AddonList_HasAnyChanged)
        if ok then
            return changed and true or false
        end
    end
    return false
end

function AddonAPI.RefreshNativeAddonList()
    if AddonList and AddonList:IsShown() then
        if type(AddonList_Update) == "function" then
            pcall(AddonList_Update)
        elseif type(AddonList.Update) == "function" then
            pcall(AddonList.Update, AddonList)
        end
    end
end

function AddonAPI.OpenNativeAddonList()
    if InCombatLockdown and InCombatLockdown() then
        return false, "战斗中无法打开原生插件列表，请脱战后再试。"
    end
    if not AddonList then
        if C_AddOns and C_AddOns.LoadAddOn then
            pcall(C_AddOns.LoadAddOn, "Blizzard_AddOnList")
        end
    end
    if not AddonList then
        return false, "无法加载原生插件列表窗口。"
    end
    if ShowUIPanel then
        ShowUIPanel(AddonList)
    else
        AddonList:Show()
    end
    return true
end

function AddonAPI.ToggleNativeAddonList()
    if AddonList and AddonList:IsShown() then
        if InCombatLockdown and InCombatLockdown() then
            return false, "战斗中无法关闭原生插件列表。"
        end
        if HideUIPanel then
            HideUIPanel(AddonList)
        else
            AddonList:Hide()
        end
        return true
    end
    return AddonAPI.OpenNativeAddonList()
end

--------------------------------------------------------------------------------
-- Addon Catalog & Dependency / Group Graph
--------------------------------------------------------------------------------
function AddonAPI.BuildCatalog(character)
    local num = AddonAPI.GetNumAddOns()
    local list = {}
    local byName = {}
    local byLower = {}

    for i = 1, num do
        local name, title, notes, loadable, reason, security = AddonAPI.GetAddOnInfo(i)
        if type(name) == "string" and name ~= "" then
            local cleanTitle = StripColorCodes(title or name)
            if cleanTitle == "" then
                cleanTitle = name
            end
            local depsRaw = { AddonAPI.GetAddOnDependencies(i) }
            local deps = {}
            for d = 1, #depsRaw do
                local depName = AddonAPI.Trim(depsRaw[d])
                if depName ~= "" then
                    deps[#deps + 1] = depName
                end
            end

            local groupMeta = AddonAPI.Trim(AddonAPI.GetAddOnMetadata(i, "Group") or "")
            if groupMeta == "" then
                groupMeta = AddonAPI.Trim(AddonAPI.GetAddOnMetadata(i, "X-Part-Of") or "")
            end

            local enableState = AddonAPI.GetAddOnEnableState(i, character)
            local enabled = (character == nil) and (enableState == ENABLE_STATE_ALL) or (enableState > ENABLE_STATE_NONE)
            local loaded = AddonAPI.IsAddOnLoaded(i)
            local lod = AddonAPI.IsAddOnLoadOnDemand(i)

            local entry = {
                index = i,
                name = name,
                lowerName = name:lower(),
                title = title or name,
                cleanTitle = cleanTitle,
                lowerTitle = cleanTitle:lower(),
                notes = notes or "",
                loadable = loadable and true or false,
                reason = reason,
                security = security,
                enableState = enableState,
                enabled = enabled,
                loaded = loaded,
                lod = lod,
                deps = deps,
                groupMeta = groupMeta ~= "" and groupMeta or nil,
                parentName = nil,
                children = {},
            }
            list[#list + 1] = entry
            byName[name] = entry
            byLower[entry.lowerName] = entry
        end
    end

    -- Normalize dependency names to canonical folder case and determine visual parent
    for i = 1, #list do
        local entry = list[i]
        local canonicalDeps = {}
        local seenDep = {}
        for d = 1, #entry.deps do
            local depKey = entry.deps[d]:lower()
            local depEntry = byLower[depKey]
            local canonical = depEntry and depEntry.name or entry.deps[d]
            if canonical ~= entry.name and not seenDep[canonical] then
                seenDep[canonical] = true
                canonicalDeps[#canonicalDeps + 1] = canonical
            end
        end
        entry.deps = canonicalDeps

        -- Determine parent grouping: Group metadata -> primary required dependency
        local parentEntry = nil
        if entry.groupMeta then
            local g = byLower[entry.groupMeta:lower()]
            if g and g.name ~= entry.name then
                parentEntry = g
            end
        end
        if not parentEntry and #entry.deps > 0 then
            local primaryDep = byName[entry.deps[1]]
            if primaryDep and primaryDep.name ~= entry.name then
                parentEntry = primaryDep
            end
        end
        if parentEntry then
            entry.parentName = parentEntry.name
            parentEntry.children[#parentEntry.children + 1] = entry.name
        end
    end

    -- Break any 2-node/N-node parent cycles just in case malformed TOCs exist
    for i = 1, #list do
        local entry = list[i]
        if entry.parentName then
            local visited = { [entry.name] = true }
            local cur = entry.parentName
            local cycle = false
            while cur do
                if visited[cur] then
                    cycle = true
                    break
                end
                visited[cur] = true
                local p = byName[cur]
                cur = p and p.parentName or nil
            end
            if cycle then
                local p = byName[entry.parentName]
                if p then
                    for c = #p.children, 1, -1 do
                        if p.children[c] == entry.name then
                            table.remove(p.children, c)
                        end
                    end
                end
                entry.parentName = nil
            end
        end
    end

    return {
        character = character,
        list = list,
        byName = byName,
        byLower = byLower,
    }
end

-- Recursively collect all installed required dependencies for a set of addon names
function AddonAPI.ResolveDependencies(addonMap, catalog)
    local resolved = {}
    local addedByDeps = {}
    local visited = {}

    local function visit(name, isDirect)
        local canonical = name
        local entry = catalog.byName[name] or catalog.byLower[tostring(name):lower()]
        if entry then
            canonical = entry.name
        end

        if isDirect then
            resolved[canonical] = true
            addedByDeps[canonical] = nil
        elseif not resolved[canonical] then
            resolved[canonical] = true
            addedByDeps[canonical] = true
        end

        if visited[canonical] then
            return
        end
        visited[canonical] = true

        if entry and entry.deps then
            for i = 1, #entry.deps do
                local depName = entry.deps[i]
                if catalog.byName[depName] then
                    visit(depName, false)
                end
            end
        end
    end

    for name, flag in pairs(addonMap) do
        if flag then
            visit(name, true)
        end
    end

    return resolved, addedByDeps
end
