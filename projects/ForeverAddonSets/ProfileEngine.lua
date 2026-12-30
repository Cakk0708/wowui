local ADDON_NAME, NS = ...

local Engine = {}
NS.Engine = Engine

local function CopyBoolMap(src)
    local dst = {}
    if type(src) == "table" then
        for k, v in pairs(src) do
            if v and type(k) == "string" and k ~= "" then
                dst[k] = true
            end
        end
    end
    return dst
end

local function CountMap(map)
    local n = 0
    if type(map) == "table" then
        for _, v in pairs(map) do
            if v then
                n = n + 1
            end
        end
    end
    return n
end

local function SortedKeys(map, catalog)
    local arr = {}
    for k, v in pairs(map) do
        if v then
            arr[#arr + 1] = k
        end
    end
    table.sort(arr, function(a, b)
        local ea = catalog and catalog.byName[a]
        local eb = catalog and catalog.byName[b]
        local ta = ea and ea.lowerTitle or a:lower()
        local tb = eb and eb.lowerTitle or b:lower()
        if ta == tb then
            return a:lower() < b:lower()
        end
        return ta < tb
    end)
    return arr
end

Engine.CopyBoolMap = CopyBoolMap
Engine.CountMap = CountMap
Engine.SortedKeys = SortedKeys

--------------------------------------------------------------------------------
-- Protection Helpers
--------------------------------------------------------------------------------
function Engine.GetSelfAddonName()
    return NS.ADDON_NAME or ADDON_NAME or "ForeverAddonSets"
end

function Engine.IsCoreProtected(addonName)
    if type(addonName) ~= "string" then
        return false
    end
    return addonName:lower() == Engine.GetSelfAddonName():lower()
end

function Engine.BuildProtectedMap(db, catalog)
    local protected = {}
    local selfName = Engine.GetSelfAddonName()
    if catalog and catalog.byLower and catalog.byLower[selfName:lower()] then
        selfName = catalog.byLower[selfName:lower()].name
    end
    protected[selfName] = true

    if db and type(db.protectedAddons) == "table" then
        for name, enabled in pairs(db.protectedAddons) do
            if enabled and type(name) == "string" and name ~= "" then
                local entry = catalog and (catalog.byName[name] or catalog.byLower[name:lower()])
                protected[entry and entry.name or name] = true
            end
        end
    end
    return protected
end

function Engine.IsProtected(db, addonName, catalog)
    if Engine.IsCoreProtected(addonName) then
        return true, true -- isProtected, isCore
    end
    if not db or type(db.protectedAddons) ~= "table" then
        return false, false
    end
    if db.protectedAddons[addonName] then
        return true, false
    end
    local lower = type(addonName) == "string" and addonName:lower() or ""
    for k, v in pairs(db.protectedAddons) do
        if v and type(k) == "string" and k:lower() == lower then
            return true, false
        end
    end
    return false, false
end

function Engine.SetProtected(db, addonName, state)
    if not db or type(addonName) ~= "string" or addonName == "" then
        return false, "无效插件名称"
    end
    if Engine.IsCoreProtected(addonName) then
        return false, "核心插件默认受保护，不能取消常驻保护。"
    end
    db.protectedAddons = db.protectedAddons or {}
    local lower = addonName:lower()
    -- Remove any case-variant key first
    for k in pairs(db.protectedAddons) do
        if type(k) == "string" and k:lower() == lower then
            db.protectedAddons[k] = nil
        end
    end
    if state then
        db.protectedAddons[addonName] = true
    end
    return true
end

--------------------------------------------------------------------------------
-- Snapshot Capture
--------------------------------------------------------------------------------
function Engine.CaptureEnabledMap(catalog, opts)
    opts = opts or {}
    local map = {}
    local protected = opts.excludeProtected and Engine.BuildProtectedMap(opts.db, catalog) or nil
    for i = 1, #catalog.list do
        local entry = catalog.list[i]
        if entry.enabled then
            if not (protected and protected[entry.name]) then
                map[entry.name] = true
            end
        end
    end
    return map
end

--------------------------------------------------------------------------------
-- Set CRUD (Account-Wide Ordered List)
--------------------------------------------------------------------------------
function Engine.GenerateSetId(db)
    db.nextSetSeq = (tonumber(db.nextSetSeq) or 0) + 1
    local id = "set_" .. tostring(db.nextSetSeq)
    local exists = true
    while exists do
        exists = false
        for i = 1, #(db.sets or {}) do
            if db.sets[i].id == id then
                exists = true
                db.nextSetSeq = db.nextSetSeq + 1
                id = "set_" .. tostring(db.nextSetSeq)
                break
            end
        end
    end
    return id
end

function Engine.FindSetById(db, setId)
    if not db or type(db.sets) ~= "table" or not setId then
        return nil, nil
    end
    for i = 1, #db.sets do
        if db.sets[i].id == setId then
            return db.sets[i], i
        end
    end
    return nil, nil
end

function Engine.FindSetByName(db, name)
    if not db or type(db.sets) ~= "table" or type(name) ~= "string" then
        return nil, nil
    end
    local target = NS.AddonAPI.Trim(name):lower()
    if target == "" then
        return nil, nil
    end
    for i = 1, #db.sets do
        if type(db.sets[i].name) == "string" and db.sets[i].name:lower() == target then
            return db.sets[i], i
        end
    end
    return nil, nil
end

function Engine.CreateSet(db, name, addonsMap, mode)
    local cleanName = NS.AddonAPI.Trim(name or "")
    if cleanName == "" then
        return nil, "方案名称不能为空。"
    end
    if Engine.FindSetByName(db, cleanName) then
        return nil, "已存在同名方案：" .. cleanName
    end
    db.sets = db.sets or {}
    local normalizedMode = (mode == "pack") and "pack" or "profile"
    local now = time and time() or 0
    local setObj = {
        id = Engine.GenerateSetId(db),
        name = cleanName,
        mode = normalizedMode,
        addons = CopyBoolMap(addonsMap),
        updatedAt = now,
    }
    db.sets[#db.sets + 1] = setObj
    return setObj
end

function Engine.UpdateSet(db, setId, fields)
    local setObj = Engine.FindSetById(db, setId)
    if not setObj then
        return false, "未找到指定方案。"
    end
    if fields.name ~= nil then
        local cleanName = NS.AddonAPI.Trim(fields.name)
        if cleanName == "" then
            return false, "方案名称不能为空。"
        end
        local other = Engine.FindSetByName(db, cleanName)
        if other and other.id ~= setObj.id then
            return false, "已存在同名方案：" .. cleanName
        end
        setObj.name = cleanName
    end
    if fields.mode ~= nil then
        setObj.mode = (fields.mode == "pack") and "pack" or "profile"
    end
    if fields.addons ~= nil then
        setObj.addons = CopyBoolMap(fields.addons)
    end
    setObj.updatedAt = time and time() or 0
    return true, setObj
end

function Engine.DuplicateSet(db, setId)
    local src = Engine.FindSetById(db, setId)
    if not src then
        return nil, "未找到指定方案。"
    end
    local baseName = src.name .. " 副本"
    local name = baseName
    local idx = 2
    while Engine.FindSetByName(db, name) do
        name = baseName .. tostring(idx)
        idx = idx + 1
    end
    return Engine.CreateSet(db, name, src.addons, src.mode)
end

function Engine.DeleteSet(db, charDB, setId)
    local _, idx = Engine.FindSetById(db, setId)
    if not idx then
        return false, "未找到指定方案。"
    end
    table.remove(db.sets, idx)

    -- Clean dangling scene rule bindings in account & current character DB
    local function cleanRules(rules)
        if type(rules) ~= "table" then
            return
        end
        for sceneKey, binding in pairs(rules) do
            if type(binding) == "table" and binding.setId == setId then
                rules[sceneKey] = nil
            end
        end
    end
    cleanRules(db.accountSceneRules)
    if charDB then
        cleanRules(charDB.sceneRules)
        if charDB.lastAppliedSetId == setId then
            charDB.lastAppliedSetId = nil
        end
    end
    return true
end

function Engine.MoveSet(db, setId, delta)
    local _, idx = Engine.FindSetById(db, setId)
    if not idx then
        return false
    end
    local targetIdx = idx + delta
    if targetIdx < 1 or targetIdx > #db.sets then
        return false
    end
    db.sets[idx], db.sets[targetIdx] = db.sets[targetIdx], db.sets[idx]
    return true
end

function Engine.CleanMissingFromSet(db, setId, catalog)
    local setObj = Engine.FindSetById(db, setId)
    if not setObj then
        return 0
    end
    local removed = 0
    for name in pairs(setObj.addons) do
        if not (catalog.byName[name] or catalog.byLower[name:lower()]) then
            setObj.addons[name] = nil
            removed = removed + 1
        end
    end
    if removed > 0 then
        setObj.updatedAt = time and time() or 0
    end
    return removed
end

--------------------------------------------------------------------------------
-- Plan & Diff Computation (switch / add / sub)
--------------------------------------------------------------------------------
-- action:
--   "switch": target = (set ∪ protected) + optional deps
--   "add":    target = (current ∪ set ∪ protected) + optional deps
--   "sub":    target = (current \ (set \ protected)) ∪ protected
function Engine.ComputePlan(setObj, action, catalog, db)
    action = action or "switch"
    local autoResolveDeps = (not db) or (db.autoResolveDeps ~= false)

    local currentEnabled = {}
    for i = 1, #catalog.list do
        local entry = catalog.list[i]
        if entry.enabled then
            currentEnabled[entry.name] = true
        end
    end

    local protectedRaw = Engine.BuildProtectedMap(db, catalog)
    local protectedInstalled = {}
    for name in pairs(protectedRaw) do
        local entry = catalog.byName[name] or catalog.byLower[name:lower()]
        if entry then
            protectedInstalled[entry.name] = true
        end
    end

    local setInstalled = {}
    local missingList = {}
    if setObj and type(setObj.addons) == "table" then
        for name, flag in pairs(setObj.addons) do
            if flag then
                local entry = catalog.byName[name] or catalog.byLower[name:lower()]
                if entry then
                    setInstalled[entry.name] = true
                else
                    missingList[#missingList + 1] = name
                end
            end
        end
    end
    table.sort(missingList)

    local targetBase = {}
    if action == "switch" then
        for name in pairs(setInstalled) do
            targetBase[name] = true
        end
        for name in pairs(protectedInstalled) do
            targetBase[name] = true
        end
    elseif action == "add" then
        for name in pairs(currentEnabled) do
            targetBase[name] = true
        end
        for name in pairs(setInstalled) do
            targetBase[name] = true
        end
        for name in pairs(protectedInstalled) do
            targetBase[name] = true
        end
    elseif action == "sub" then
        for name in pairs(currentEnabled) do
            if not setInstalled[name] or protectedInstalled[name] then
                targetBase[name] = true
            end
        end
        for name in pairs(protectedInstalled) do
            targetBase[name] = true
        end
    end

    local targetFinal = targetBase
    local addedByDeps = {}
    if autoResolveDeps and (action == "switch" or action == "add") then
        targetFinal, addedByDeps = NS.AddonAPI.ResolveDependencies(targetBase, catalog)
    end

    local toEnable = {}
    local toDisable = {}
    local keptProtected = {}
    local depAdditions = {}

    for i = 1, #catalog.list do
        local entry = catalog.list[i]
        local name = entry.name
        local want = targetFinal[name] and true or false
        local has = currentEnabled[name] and true or false

        if want and not has then
            toEnable[#toEnable + 1] = name
            if addedByDeps[name] then
                depAdditions[#depAdditions + 1] = name
            end
        elseif not want and has then
            toDisable[#toDisable + 1] = name
        elseif want and protectedInstalled[name] and not setInstalled[name] and (action == "switch" or action == "sub") then
            keptProtected[#keptProtected + 1] = name
        end
    end

    local function sortByTitle(arr)
        table.sort(arr, function(a, b)
            local ea = catalog.byName[a]
            local eb = catalog.byName[b]
            local ta = ea and ea.lowerTitle or a:lower()
            local tb = eb and eb.lowerTitle or b:lower()
            return ta < tb
        end)
    end
    sortByTitle(toEnable)
    sortByTitle(toDisable)
    sortByTitle(keptProtected)
    sortByTitle(depAdditions)

    return {
        action = action,
        target = targetFinal,
        toEnable = toEnable,
        toDisable = toDisable,
        keptProtected = keptProtected,
        depAdditions = depAdditions,
        missing = missingList,
        enableCount = #toEnable,
        disableCount = #toDisable,
        changeCount = #toEnable + #toDisable,
        isMatched = (#toEnable == 0 and #toDisable == 0),
        setInstalledCount = CountMap(setInstalled),
        missingCount = #missingList,
    }
end

-- Summarize addon names cleanly by grouping children under their parent when present
function Engine.SummarizeAddonNames(names, catalog, maxLines)
    maxLines = maxLines or 12
    local nameSet = {}
    for i = 1, #names do
        nameSet[names[i]] = true
    end

    local groupedChildren = {}
    local roots = {}

    for i = 1, #names do
        local name = names[i]
        local entry = catalog and catalog.byName[name]
        local parent = entry and entry.parentName
        if parent and nameSet[parent] then
            groupedChildren[parent] = (groupedChildren[parent] or 0) + 1
        else
            roots[#roots + 1] = name
        end
    end

    local lines = {}
    local shown = 0
    for i = 1, #roots do
        if shown >= maxLines then
            break
        end
        local name = roots[i]
        local entry = catalog and catalog.byName[name]
        local title = entry and entry.cleanTitle or name
        local childCount = groupedChildren[name] or 0
        if childCount > 0 then
            lines[#lines + 1] = string.format("%s (+%d 子模块)", title, childCount)
        else
            lines[#lines + 1] = title
        end
        shown = shown + 1
    end

    local remaining = #roots - shown
    if remaining > 0 then
        lines[#lines + 1] = string.format("... 以及另外 %d 项", remaining)
    end
    return lines
end

--------------------------------------------------------------------------------
-- Apply Plan & Undo Snapshot
--------------------------------------------------------------------------------
function Engine.ApplyPlan(plan, character, catalog, charDB, setId, opts)
    opts = opts or {}
    if not plan then
        return false, "无效的执行计划。"
    end

    -- Save pre-switch undo snapshot when making actual changes (unless restoring undo itself)
    if not opts.skipUndoSnapshot and charDB and plan.changeCount > 0 then
        charDB.lastBeforeSwitch = {
            timestamp = time and time() or 0,
            character = character,
            addons = Engine.CaptureEnabledMap(catalog, { excludeProtected = false }),
        }
    end

    for i = 1, #plan.toDisable do
        NS.AddonAPI.DisableAddOn(plan.toDisable[i], character)
    end
    for i = 1, #plan.toEnable do
        NS.AddonAPI.EnableAddOn(plan.toEnable[i], character)
    end

    if charDB and setId and plan.action == "switch" then
        charDB.lastAppliedSetId = setId
    end

    if opts.save then
        NS.AddonAPI.SaveAddOns()
    end

    return true
end

function Engine.ComputeUndoPlan(charDB, catalog, db)
    if not charDB or type(charDB.lastBeforeSwitch) ~= "table" or type(charDB.lastBeforeSwitch.addons) ~= "table" then
        return nil, "没有可恢复的切换前记录。"
    end
    local pseudoSet = {
        id = "_undo",
        name = "上次切换前",
        mode = "profile",
        addons = charDB.lastBeforeSwitch.addons,
    }
    return Engine.ComputePlan(pseudoSet, "switch", catalog, db)
end

--------------------------------------------------------------------------------
-- Active Match Detection
--------------------------------------------------------------------------------
function Engine.FindMatchingSet(db, catalog)
    if not db or type(db.sets) ~= "table" then
        return nil
    end
    for i = 1, #db.sets do
        local setObj = db.sets[i]
        local plan = Engine.ComputePlan(setObj, "switch", catalog, db)
        if plan.isMatched then
            return setObj, plan
        end
    end
    return nil
end

function Engine.ComputeLoadedVsDraftDiff(catalog)
    local willLoad = 0
    local willUnload = 0
    for i = 1, #catalog.list do
        local entry = catalog.list[i]
        if entry.enabled and not entry.loaded and not entry.lod then
            willLoad = willLoad + 1
        elseif not entry.enabled and entry.loaded then
            willUnload = willUnload + 1
        end
    end
    return willLoad, willUnload
end
