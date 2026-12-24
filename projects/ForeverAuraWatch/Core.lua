local ADDON_NAME, NS = ...

-- Default Warlock debuff names (matched by localized spell name across all spell ranks)
NS.DEFAULT_CLASS_SPELLS = {
    WARLOCK = {
        "腐蚀术",
        "痛苦灾祸",
        "痛苦诅咒",
        "献祭",
    },
}

-- Default class self-buffs (monitored on player even without a target)
NS.DEFAULT_CLASS_SELF_BUFFS = {
    WARLOCK = {
        "魔甲术",
    },
    MAGE = {
        "奥术智慧",
    },
    PRIEST = {
        "真言术：韧",
    },
}

-- Fallback spell icons for common long-duration class self-buffs
NS.KNOWN_SPELL_ICONS = {
    ["魔甲术"] = 136185,
    ["恶魔皮肤"] = 136185,
    ["邪甲术"] = 136156,
    ["灵魂链接"] = 136160,
    ["奥术智慧"] = 135932,
    ["冰甲术"] = 135843,
    ["霜甲术"] = 135843,
    ["熔岩护甲"] = 132221,
    ["法师护甲"] = 135991,
    ["真言术：韧"] = 135987,
    ["心灵之火"] = 135926,
    ["野性印记"] = 136078,
    ["荆棘术"] = 136104,
}

local DEFAULTS = {
    enabled = true,
    enableSelfBuffs = true,
    enableDebuffs = true,
    mode = nil, -- "list" (match watchList) or "auto" (all non-self CDM TrackedBuff/TrackedBar entries)
    watchList = nil,
    selfBuffList = nil,
    onlyInCombat = false,
    hideNativeCDM = false,
    autoSyncCDM = true,
    unsyncOnRemove = false,
    filterTargetOnly = true,
    showMinimapButton = true,
    minimapAngle = 220,
    locked = true,
    iconSize = 48,
    iconSpacing = 10,
    point = "CENTER",
    relPoint = "CENTER",
    x = 0,
    y = -130,
    debug = false,
}

-- Runtime state (never mutate Blizzard frames; track hooks in weak-keyed tables)
NS.db = nil
NS.trackedEntries = {} -- Ordered list of target debuffs (kind = "debuff")
NS.trackedSelfBuffs = {} -- Ordered list of player self buffs (kind = "buff")


local hookedViewers = setmetatable({}, { __mode = "k" })
local hookedItems = setmetatable({}, { __mode = "k" })
local nativeAlphaApplied = false

-- Safe helpers for WoW 12.x / Forever 16001 Secret Values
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

local function SafeToString(v)
    if v == nil then
        return "nil"
    end
    if IsSecret(v) then
        return "<SECRET>"
    end
    local ok, s = pcall(tostring, v)
    return ok and s or "<ERR>"
end
NS.SafeToString = SafeToString

function NS.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff44ddff[ForeverAuraWatch]|r " .. tostring(msg))
end

function NS.Debug(msg)
    if NS.db and NS.db.debug then
        DEFAULT_CHAT_FRAME:AddMessage("|cffaa99ff[FAW Debug]|r " .. tostring(msg))
    end
end

function NS.GetSpellNameSafe(spellID)
    if not spellID or IsSecret(spellID) then
        return nil
    end
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        if ok and name and not IsSecret(name) then
            return name
        end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok and name and not IsSecret(name) then
            return name
        end
    end
    return nil
end

local function ValidIcon(icon)
    if IsSecret(icon) then return false end
    return (type(icon) == "number" and icon > 0 and icon ~= 134400)
        or (type(icon) == "string" and icon ~= "" and not icon:lower():find("inv_misc_questionmark", 1, true))
end

function NS.GetSpellTextureSafe(spellID)
    if not spellID or IsSecret(spellID) then
        return 134400
    end
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, tex = pcall(C_Spell.GetSpellTexture, spellID)
        if ok and ValidIcon(tex) then
            return tex
        end
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and type(info) == "table" and ValidIcon(info.iconID) then
            return info.iconID
        end
    end
    if GetSpellTexture then
        local ok, tex = pcall(GetSpellTexture, spellID)
        if ok and ValidIcon(tex) then
            return tex
        end
    end
    if GetSpellInfo then
        local ok, _, _, icon = pcall(GetSpellInfo, spellID)
        if ok and ValidIcon(icon) then return icon end
    end
    if type(spellID) == "string" and NS.KNOWN_SPELL_ICONS[spellID] then
        return NS.KNOWN_SPELL_ICONS[spellID]
    end
    return 134400
end

local function CopyList(src)
    local out = {}
    if src then
        for i, v in ipairs(src) do
            out[i] = v
        end
    end
    return out
end

local function NormalizeTrigger(trigger)
    return (trigger == "present") and "present" or "missing"
end
NS.NormalizeTrigger = NormalizeTrigger

local function NormalizeCombatMode(mode)
    if mode == "combat" then
        return "combat"
    elseif mode == "nocombat" or mode == false then
        return "nocombat"
    end
    return "always"
end
NS.NormalizeCombatMode = NormalizeCombatMode
NS.NormalizeShowInCombat = NormalizeCombatMode

local function ShouldShowBuffForCombatState(combatMode, inCombat)
    local mode = NormalizeCombatMode(combatMode)
    if mode == "combat" then
        return inCombat == true
    elseif mode == "nocombat" then
        return not inCombat
    end
    return true
end
NS.ShouldShowBuffForCombatState = ShouldShowBuffForCombatState

local function GetCombatModeLabel(combatMode)
    local mode = NormalizeCombatMode(combatMode)
    if mode == "combat" then
        return "仅战斗中"
    elseif mode == "nocombat" then
        return "仅非战斗"
    end
    return "都显示"
end
NS.GetCombatModeLabel = GetCombatModeLabel

local function GetNextCombatMode(combatMode)
    local mode = NormalizeCombatMode(combatMode)
    if mode == "always" then
        return "combat"
    elseif mode == "combat" then
        return "nocombat"
    end
    return "always"
end
NS.GetNextCombatMode = GetNextCombatMode

local function ExtractBuffSpec(item)
    if type(item) == "table" then
        local key = tostring(item.key or item[1] or ""):match("^%s*(.-)%s*$")
        local talent = (type(item.talent) == "string" and item.talent ~= "") and item.talent or "all"
        local rawCombat = (item.combatMode ~= nil) and item.combatMode or item.showInCombat
        return key, NormalizeTrigger(item.trigger), talent, NormalizeCombatMode(rawCombat)
    end
    local key = tostring(item or ""):match("^%s*(.-)%s*$")
    return key, "missing", "all", "always"
end
NS.ExtractBuffSpec = ExtractBuffSpec

local function ExtractWatchSpec(item)
    if type(item) == "table" then
        local key = tostring(item.key or item[1] or ""):match("^%s*(.-)%s*$")
        local talent = (type(item.talent) == "string" and item.talent ~= "") and item.talent or "all"
        return key, talent
    end
    local key = tostring(item or ""):match("^%s*(.-)%s*$")
    return key, "all"
end
NS.ExtractWatchSpec = ExtractWatchSpec

local function NormalizeSelfBuffList(list)
    local out = {}
    local seen = {}
    for _, item in ipairs(list or {}) do
        local key, trigger, talent, combatMode = ExtractBuffSpec(item)
        if key ~= "" and not seen[key] then
            seen[key] = true
            table.insert(out, { key = key, trigger = trigger, talent = talent, combatMode = combatMode })
        end
    end
    return out
end

local function NormalizeWatchList(list)
    local out = {}
    local seen = {}
    for _, item in ipairs(list or {}) do
        local key, talent = ExtractWatchSpec(item)
        if key ~= "" and not seen[key] then
            seen[key] = true
            table.insert(out, { key = key, talent = talent })
        end
    end
    return out
end

local function RememberTalentLabel(key, label)
    if NS.db and key and key ~= "" and key ~= "all" and label and label ~= "" then
        NS.db.talentLabels = NS.db.talentLabels or {}
        NS.db.talentLabels[key] = label
    end
end

-- Detect current talent/specialization across 12.x Retail-style specs and Classic-style talent groups
function NS.GetActiveTalentInfo()
    local mode, key, label = "default", "default", "默认天赋"

    -- 1. Retail / 12.x specialization API
    if GetSpecialization and GetSpecializationInfo then
        local okIdx, specIdx = pcall(GetSpecialization)
        if okIdx and type(specIdx) == "number" and specIdx > 0 then
            local okInfo, specID, specName = pcall(GetSpecializationInfo, specIdx)
            if okInfo and specID and not IsSecret(specID) then
                mode = "spec"
                key = "spec:" .. tostring(specID)
                label = (type(specName) == "string" and specName ~= "" and not IsSecret(specName))
                    and specName or ("专精" .. tostring(specIdx))
                RememberTalentLabel(key, label)
                return { mode = mode, key = key, label = label, index = specIdx, specID = specID }
            end
        end
    end

    -- 2. Classic / dual-talent group API
    local activeGroup = nil
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        local ok, g = pcall(C_SpecializationInfo.GetActiveSpecGroup)
        if ok and type(g) == "number" and g > 0 then
            activeGroup = g
        end
    elseif GetActiveTalentGroup then
        local ok, g = pcall(GetActiveTalentGroup)
        if ok and type(g) == "number" and g > 0 then
            activeGroup = g
        end
    end

    if activeGroup then
        mode = "group"
        key = "group:" .. tostring(activeGroup)
        label = "天赋" .. tostring(activeGroup)

        -- Try to enrich label with dominant Classic talent tree name if available
        if GetNumTalentTabs and GetTalentTabInfo then
            local okTabs, numTabs = pcall(GetNumTalentTabs)
            if okTabs and type(numTabs) == "number" and numTabs > 0 then
                local bestName, bestPts = nil, 0
                for t = 1, numTabs do
                    local okTab, a, b, c, d, e = pcall(GetTalentTabInfo, t, false, false, activeGroup)
                    if okTab then
                        -- Classic returns (id, name, desc, icon, pointsSpent) or (name, icon, pointsSpent)
                        local tName = type(b) == "string" and b or (type(a) == "string" and a or nil)
                        local pts = type(e) == "number" and e or (type(c) == "number" and c or 0)
                        if tName and pts > bestPts then
                            bestName, bestPts = tName, pts
                        end
                    end
                end
                if bestName and bestPts > 0 then
                    label = bestName .. "(" .. tostring(activeGroup) .. ")"
                end
            end
        end

        RememberTalentLabel(key, label)
        return { mode = mode, key = key, label = label, index = activeGroup }
    end

    -- 3. Fallback: active trait loadout config if exposed without spec
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local okCfg, cfgID = pcall(C_ClassTalents.GetActiveConfigID)
        if okCfg and type(cfgID) == "number" and cfgID > 0 then
            mode = "loadout"
            key = "loadout:" .. tostring(cfgID)
            label = "方案" .. tostring(cfgID)
            if C_Traits and C_Traits.GetConfigInfo then
                local okInfo, info = pcall(C_Traits.GetConfigInfo, cfgID)
                if okInfo and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
                    label = info.name
                end
            end
            RememberTalentLabel(key, label)
            return { mode = mode, key = key, label = label, configID = cfgID }
        end
    end

    RememberTalentLabel(key, label)
    return { mode = mode, key = key, label = label }
end

function NS.GetAvailableTalents()
    local list = {}
    local seen = {}
    local function Add(key, label)
        if key and key ~= "" and key ~= "all" and not seen[key] then
            seen[key] = true
            RememberTalentLabel(key, label)
            table.insert(list, { key = key, label = label })
        end
    end

    local active = NS.GetActiveTalentInfo()

    -- Enumerate all class specializations if Retail-style spec API is active
    if active.mode == "spec" and GetNumSpecializations and GetSpecializationInfo then
        local okNum, num = pcall(GetNumSpecializations)
        if okNum and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okInfo, specID, specName = pcall(GetSpecializationInfo, i)
                if okInfo and specID and not IsSecret(specID) then
                    local name = (type(specName) == "string" and specName ~= "" and not IsSecret(specName))
                        and specName or ("专精" .. tostring(i))
                    Add("spec:" .. tostring(specID), name)
                end
            end
        end
    elseif active.mode == "group" then
        local numGroups = 1
        if C_SpecializationInfo and C_SpecializationInfo.GetNumSpecGroups then
            local ok, n = pcall(C_SpecializationInfo.GetNumSpecGroups)
            if ok and type(n) == "number" and n > 0 then numGroups = n end
        elseif GetNumTalentGroups then
            local ok, n = pcall(GetNumTalentGroups)
            if ok and type(n) == "number" and n > 0 then numGroups = n end
        end
        for g = 1, math.max(numGroups, active.index or 1) do
            local gk = "group:" .. tostring(g)
            local cached = NS.db and NS.db.talentLabels and NS.db.talentLabels[gk]
            Add(gk, (g == active.index and active.label) or cached or ("天赋" .. tostring(g)))
        end
    end

    -- Ensure active talent is always present
    Add(active.key, active.label)
    return list, active
end

function NS.GetTalentLabel(talentKey)
    if not talentKey or talentKey == "" or talentKey == "all" then
        return "全天赋"
    end
    local avail, active = NS.GetAvailableTalents()
    if active and active.key == talentKey then
        return active.label
    end
    for _, t in ipairs(avail) do
        if t.key == talentKey then
            return t.label
        end
    end
    if NS.db and NS.db.talentLabels and NS.db.talentLabels[talentKey] then
        return NS.db.talentLabels[talentKey]
    end
    return talentKey
end

function NS.IsTalentMatched(ruleTalent)
    if not ruleTalent or ruleTalent == "" or ruleTalent == "all" then
        return true
    end
    local active = NS.GetActiveTalentInfo()
    return active and active.key == ruleTalent
end

function NS.GetNextTalentKey(currentKey)
    local avail, active = NS.GetAvailableTalents()
    local cur = (type(currentKey) == "string" and currentKey ~= "") and currentKey or "all"
    local order = { "all" }
    -- Put active talent right after "all" so a single click binds to current talent
    if active and active.key and active.key ~= "all" then
        table.insert(order, active.key)
    end
    for _, t in ipairs(avail) do
        if t.key ~= (active and active.key) then
            table.insert(order, t.key)
        end
    end
    for i, k in ipairs(order) do
        if k == cur then
            return order[(i % #order) + 1]
        end
    end
    return "all"
end

local function InitDB()
    if type(ForeverAuraWatchDB) ~= "table" then
        ForeverAuraWatchDB = {}
    end
    NS.db = ForeverAuraWatchDB
    NS.db.buffIcons = NS.db.buffIcons or {}
    NS.db.talentLabels = NS.db.talentLabels or {}

    for k, v in pairs(DEFAULTS) do
        if NS.db[k] == nil then
            NS.db[k] = v
        end
    end

    -- Keep the original layout for target debuffs.
    if not NS.db.buffBar then
        local offset = NS.db.iconSize + 36
        if NS.db.relPoint:find("TOP") or (not NS.db.relPoint:find("BOTTOM") and NS.db.y > 0) then
            offset = -offset
        end
        NS.db.buffBar = {
            iconSize = NS.db.iconSize, iconSpacing = NS.db.iconSpacing,
            point = NS.db.point, relPoint = NS.db.relPoint,
            x = NS.db.x, y = NS.db.y + offset,
        }
    end

    if NS.db.buffBar.locked == nil then NS.db.buffBar.locked = NS.db.locked end
    local _, classToken = UnitClass("player")
    if NS.db.watchList == nil then
        NS.db.watchList = NormalizeWatchList(NS.DEFAULT_CLASS_SPELLS[classToken] or {})
    else
        NS.db.watchList = NormalizeWatchList(NS.db.watchList)
    end
    if NS.db.selfBuffList == nil then
        NS.db.selfBuffList = NormalizeSelfBuffList(NS.DEFAULT_CLASS_SELF_BUFFS[classToken] or {})
    else
        NS.db.selfBuffList = NormalizeSelfBuffList(NS.db.selfBuffList)
    end
    if NS.db.mode == nil then
        NS.db.mode = (#NS.db.watchList > 0) and "list" or "auto"
    end
end

-- Check whether current target should trigger missing-debuff reminders
function NS.ShouldCheckTarget()
    if not NS.db or not NS.db.enabled or not NS.db.enableDebuffs then
        return false
    end
    if NS.db.onlyInCombat and not UnitAffectingCombat("player") then
        return false
    end
    if not UnitExists("target") then
        return false
    end
    if UnitIsDeadOrGhost("target") then
        return false
    end
    if not UnitCanAttack("player", "target") then
        return false
    end
    return true
end

-- Check whether player self-buffs should be evaluated (no target required)
function NS.ShouldCheckSelfBuffs()
    if not NS.db or not NS.db.enabled or NS.db.enableSelfBuffs == false then
        return false
    end
    if UnitIsDeadOrGhost("player") then
        return false
    end
    if UnitOnTaxi and UnitOnTaxi("player") then
        return false
    end
    if UnitInVehicle and UnitInVehicle("player") then
        return false
    end
    return true
end

-- Get all Blizzard CooldownViewer global frames we care about
local function GetAuraViewers()
    local viewers = {}
    if BuffIconCooldownViewer then
        table.insert(viewers, { name = "BuffIconCooldownViewer", frame = BuffIconCooldownViewer })
    end
    if BuffBarCooldownViewer then
        table.insert(viewers, { name = "BuffBarCooldownViewer", frame = BuffBarCooldownViewer })
    end
    return viewers
end

local function GetAllViewers()
    local viewers = {}
    local names = {
        "EssentialCooldownViewer",
        "UtilityCooldownViewer",
        "BuffIconCooldownViewer",
        "BuffBarCooldownViewer",
    }
    for _, name in ipairs(names) do
        local f = _G[name]
        if f then
            table.insert(viewers, { name = name, frame = f })
        end
    end
    return viewers
end

-- Safely enumerate all item frames belonging to a CooldownViewer using pure C GetChildren()
-- (never invoke Blizzard Lua methods like GetItemFrames/EnumerateActive, which may lazily taint caches)
local function CollectViewerItems(viewer)
    local items = {}
    local seen = {}

    local function AddItem(frame)
        if frame and type(frame) == "table" and not seen[frame] then
            seen[frame] = true
            table.insert(items, frame)
        end
    end

    local okChildren, children = pcall(function()
        return { viewer:GetChildren() }
    end)
    if okChildren and children then
        for _, child in ipairs(children) do
            AddItem(child)
            -- Some grid layouts nest items inside a child container frame
            local okSub, subChildren = pcall(function()
                return { child:GetChildren() }
            end)
            if okSub and subChildren and #subChildren > 0 then
                for _, sub in ipairs(subChildren) do
                    AddItem(sub)
                end
            end
        end
    end

    return items
end

-- Safely read cooldownID & spellID from raw item fields only (zero Blizzard Lua method calls)
local function GetItemCooldownID(item)
    if not item then
        return nil
    end

    local ok, id = pcall(function()
        if item.cooldownID ~= nil then
            return item.cooldownID
        end
        if item.cooldownInfo and item.cooldownInfo.cooldownID ~= nil then
            return item.cooldownInfo.cooldownID
        end
        return nil
    end)
    if ok and id ~= nil and not IsSecret(id) then
        return id
    end
    return nil
end

local function GetItemSpellID(item)
    if not item then
        return nil
    end
    local ok, sid = pcall(function()
        if item.spellID ~= nil then
            return item.spellID
        end
        if item.cooldownInfo then
            return item.cooldownInfo.overrideSpellID or item.cooldownInfo.spellID
        end
        return nil
    end)
    if ok and sid ~= nil and not IsSecret(sid) then
        return sid
    end
    return nil
end

local function GetCooldownInfoSafe(cooldownID)
    if not cooldownID or IsSecret(cooldownID) then
        return nil
    end
    if not (C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCooldownInfo) then
        return nil
    end
    local ok, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, cooldownID)
    if ok and type(info) == "table" then
        return info
    end
    return nil
end

-- Pure read-only scan of live BuffIcon/BuffBar viewer frames to discover currently tracked cooldownIDs
local function CollectLiveViewerCooldownIDs()
    local liveSet = {}
    local hasAny = false
    for _, v in ipairs(GetAuraViewers()) do
        local items = CollectViewerItems(v.frame)
        for _, item in ipairs(items) do
            local cdID = GetItemCooldownID(item)
            if cdID then
                liveSet[cdID] = v.name
                hasAny = true
            end
        end
    end
    return liveSet, hasAny
end

-- Determine if a watchList entry matches a CDM cooldown info entry
local function MatchesWatchList(entry, watchList, matchedKeys)
    if not watchList or #watchList == 0 then
        return false
    end

    local candidateIDs = {}
    local candidateNames = {}

    local function AddSpell(sid)
        if sid and not IsSecret(sid) then
            candidateIDs[sid] = true
            local name = NS.GetSpellNameSafe(sid)
            if name and name ~= "" then
                candidateNames[name] = true
            end
        end
    end

    AddSpell(entry.spellID)
    AddSpell(entry.overrideSpellID)
    if entry.linkedSpellIDs then
        for _, lsid in ipairs(entry.linkedSpellIDs) do
            AddSpell(lsid)
        end
    end
    if entry.name then
        candidateNames[entry.name] = true
    end

    local matched = false
    for _, rawTarget in ipairs(watchList) do
        local target = type(rawTarget) == "table" and (rawTarget.key or rawTarget[1]) or rawTarget
        local asNum = tonumber(target)
        if (asNum and candidateIDs[asNum]) or candidateNames[target] then
            if not matchedKeys then return true end
            matchedKeys[tostring(target)] = true
            matched = true
        end
    end
    return matched
end

-- Discover configured CDM entries from TrackedBuff / TrackedBar categories
local isRebuilding = false
function NS.RebuildTrackedEntries()
    if isRebuilding then
        return
    end
    isRebuilding = true

    local entries = {}
    local selfBuffEntries = {}
    local allDiscovered = {}
    for _, entry in ipairs(NS.GetAllCatalogAuras(true)) do
        if entry.isTracked or entry.runtimeFallback then
            entry.kind = "debuff"
            entry.sourceType = "cdm"
            table.insert(allDiscovered, entry)
        end
    end

    -- 1. Build target debuff list according to mode ("list" vs "auto")
    if NS.db.mode == "list" then
        -- Preserve user watchList ordering (only include rules active for current talent)
        local matchedByOrder = {}
        local usedCD = {}
        for _, watchItem in ipairs(NS.db.watchList) do
            local key, talent = ExtractWatchSpec(watchItem)
            if key ~= "" and NS.IsTalentMatched(talent) then
                for _, entry in ipairs(allDiscovered) do
                    if entry.selfAura ~= true and not usedCD[entry.cooldownID] and MatchesWatchList(entry, { key }) then
                        usedCD[entry.cooldownID] = true
                        entry.talent = talent
                        table.insert(matchedByOrder, entry)
                        break
                    end
                end
            end
        end
        entries = matchedByOrder
    else
        -- Never fall back to known player buffs when the target list is empty.
        local unknown = {}
        for _, entry in ipairs(allDiscovered) do
            if entry.selfAura == false then
                table.insert(entries, entry)
            elseif entry.selfAura == nil and not NS.IsSelfBuffWatched(entry) then
                table.insert(unknown, entry)
            end
        end
        if #entries == 0 then entries = unknown end
    end

    -- 2. Build player self-buff list; direct aura checks work without a configured CDM entry.
    local selfBuffList = (NS.db and NS.db.selfBuffList) or {}
    for _, raw in ipairs(selfBuffList) do
        local key, trigger, talent, combatMode = ExtractBuffSpec(raw)
        if key ~= "" and NS.IsTalentMatched(talent) then
            local matchedCDM = nil
            for _, entry in ipairs(allDiscovered) do
                if entry.selfAura ~= false and MatchesWatchList(entry, { key }) then
                    matchedCDM = entry
                    break
                end
            end

            if matchedCDM then
                table.insert(selfBuffEntries, {
                    kind = "buff",
                    trigger = trigger,
                    talent = talent,
                    combatMode = combatMode,
                    sourceType = "cdm",
                    rawKey = key,
                    cooldownID = matchedCDM.cooldownID,
                    spellID = matchedCDM.spellID,
                    overrideSpellID = matchedCDM.overrideSpellID,
                    linkedSpellIDs = matchedCDM.linkedSpellIDs,
                    selfAura = matchedCDM.selfAura,
                    category = matchedCDM.category,
                    name = matchedCDM.name,
                    icon = matchedCDM.icon,
                })
            else
                local asNum = tonumber(key)
                local spellName = (asNum and NS.GetSpellNameSafe(asNum)) or key
                local iconTex = NS.GetSpellTextureSafe(asNum or spellName)
                table.insert(selfBuffEntries, {
                    kind = "buff",
                    trigger = trigger,
                    talent = talent,
                    combatMode = combatMode,
                    sourceType = "direct",
                    rawKey = key,
                    cooldownID = nil,
                    spellID = asNum,
                    overrideSpellID = nil,
                    linkedSpellIDs = nil,
                    selfAura = true,
                    category = "DirectAura",
                    name = spellName,
                    icon = iconTex,
                })
            end
        end
    end

    for _, buff in ipairs(selfBuffEntries) do
        local cached = NS.db.buffIcons[buff.rawKey]
        if ValidIcon(cached) then
            buff.icon = cached
        elseif not ValidIcon(buff.icon) then
            buff.icon = NS.GetSpellTextureSafe(buff.name)
        end
    end

    NS.trackedEntries = entries
    NS.trackedSelfBuffs = selfBuffEntries
    NS.Debug(string.format(
        "Rebuilt tracked: debuffs=%d, selfBuffs=%d (CDM discovered=%d)",
        #entries, #selfBuffEntries, #allDiscovered
    ))

    isRebuilding = false
    NS.UpdateActiveStates()
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow()
    end
end

-- Safely ensure Blizzard_CooldownViewer & CooldownViewerSettings objects are loaded
function NS.EnsureCooldownSettingsLoaded(skipProviders)
    if not CooldownViewerSettings then
        if C_AddOns and C_AddOns.LoadAddOn then
            pcall(C_AddOns.LoadAddOn, "Blizzard_CooldownViewer")
        elseif UIParentLoadAddOn then
            pcall(UIParentLoadAddOn, "Blizzard_CooldownViewer")
        end
    end

    local settings = CooldownViewerSettings
    local dp = nil
    local lm = nil
    if settings and not skipProviders then
        if settings.GetDataProvider then
            local ok, res = pcall(settings.GetDataProvider, settings)
            if ok then
                dp = res
            end
        end
        if settings.GetLayoutManager then
            local ok, res = pcall(settings.GetLayoutManager, settings)
            if ok then
                lm = res
            end
        end
    end
    return settings, dp, lm
end

-- Open Blizzard's native Cooldown Manager settings panel (out of combat)
function NS.OpenBlizzardCooldownSettings()
    if InCombatLockdown and InCombatLockdown() then
        NS.Print("战斗中无法打开暴雪原生冷却设置，请脱战后再试。")
        return false
    end
    local settings = NS.EnsureCooldownSettingsLoaded(true)
    if settings and settings.SetShown then
        local ok = pcall(settings.SetShown, settings, true)
        if ok then
            return true
        end
    elseif settings and settings.Show then
        local ok = pcall(settings.Show, settings)
        if ok then
            return true
        end
    end
    NS.Print("未能直接打开暴雪冷却设置面板，请按 ESC → 选项 → 冷却管理器 手动打开。")
    return false
end

-- The raw category sets describe defaults, not the player's current layout.
local function CategoryIDs(dp, category, includeUnknown)
    if dp and dp.GetOrderedCooldownIDsForCategory then
        local ok, ids = pcall(dp.GetOrderedCooldownIDsForCategory, dp, category, includeUnknown)
        if ok and type(ids) == "table" then return ids, true end
    end
    if C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCategorySet then
        local ok, ids = pcall(C_CooldownViewer.GetCooldownViewerCategorySet, category, includeUnknown)
        if ok and type(ids) == "table" then return ids, false end
    end
    return {}, false
end

-- Taint-safe catalog discovery:
-- By default (useDataProvider ~= true), NEVER touches CooldownViewerSettings or its shared DataProvider
-- (which would taint Blizzard_CooldownViewer in combat). Instead combines pure C APIs
-- (C_CooldownViewer.GetCooldownViewerCategorySet / GetCooldownViewerCooldownInfo) with read-only
-- live viewer frame cooldownIDs.
function NS.GetAllCatalogAuras(runtime, useDataProvider)
    local dp
    if useDataProvider then
        local _, provider = NS.EnsureCooldownSettingsLoaded()
        dp = provider
    end
    local liveTracked, hasLiveFrames = CollectLiveViewerCooldownIDs()
    local catEnum = Enum and Enum.CooldownViewerCategory

    local categories = {
        { id = (catEnum and catEnum.TrackedBuff) or 2, key = "TrackedBuff", isTracked = true },
        { id = (catEnum and catEnum.TrackedBar) or 3, key = "TrackedBar", isTracked = true },
        { id = (catEnum and (catEnum.HiddenAura or catEnum.HiddenPassive)) or -2, key = "HiddenAura", isTracked = false },
    }

    local catalog = {}
    local seenCD = {}

    local function AppendEntry(cooldownID, catKey, catID, isTrackedFlag, runtimeFallbackFlag, unknownFlag, verifiedFlag, info)
        if not info then
            return
        end
        local primarySpellID = info.overrideSpellID or info.spellID
        local spellName = NS.GetSpellNameSafe(primarySpellID) or NS.GetSpellNameSafe(info.spellID)
        local iconTex = NS.GetSpellTextureSafe(primarySpellID or info.spellID)
        table.insert(catalog, {
            cooldownID = cooldownID,
            spellID = info.spellID,
            overrideSpellID = info.overrideSpellID,
            linkedSpellIDs = info.linkedSpellIDs,
            selfAura = info.selfAura,
            hasAura = info.hasAura,
            category = catKey,
            categoryID = catID,
            isTracked = isTrackedFlag,
            runtimeFallback = runtimeFallbackFlag,
            unknown = unknownFlag,
            verified = verifiedFlag,
            name = spellName or ("Spell#" .. tostring(primarySpellID or cooldownID)),
            icon = iconTex,
        })
    end

    for _, cat in ipairs(categories) do
        local ids, verified = CategoryIDs(dp, cat.id, false)
        local known = {}
        for _, id in ipairs(ids) do known[id] = true end
        if not runtime then
            local full, valid = CategoryIDs(dp, cat.id, true)
            if valid or (not dp and type(full) == "table" and #full > 0) then
                ids = full
            end
        end
        for _, cooldownID in ipairs(ids) do
            if not seenCD[cooldownID] then
                seenCD[cooldownID] = true
                local info
                if verified and dp and dp.GetCooldownInfoForID then
                    local ok, data = pcall(dp.GetCooldownInfoForID, dp, cooldownID)
                    if ok then info = data end
                end
                info = info or GetCooldownInfoSafe(cooldownID)
                local inLive = liveTracked[cooldownID] ~= nil
                local isTracked
                local runtimeFallback
                local effectiveCatKey = cat.key
                if verified then
                    isTracked = (cat.isTracked and known[cooldownID] == true) or inLive
                    runtimeFallback = false
                elseif hasLiveFrames then
                    isTracked = inLive
                    runtimeFallback = false
                    if inLive and not cat.isTracked then
                        effectiveCatKey = (liveTracked[cooldownID] == "BuffBarCooldownViewer") and "TrackedBar" or "TrackedBuff"
                    end
                else
                    isTracked = false
                    runtimeFallback = cat.isTracked and known[cooldownID] == true
                end
                local isUnknown = (not inLive) and (not known[cooldownID])
                AppendEntry(cooldownID, effectiveCatKey, cat.id, isTracked, runtimeFallback, isUnknown, verified or hasLiveFrames, info)
            end
        end
    end

    -- Include any custom-layout cooldownIDs mounted in live BuffIcon/BuffBar viewers not returned by default sets
    for cooldownID, viewerName in pairs(liveTracked) do
        if not seenCD[cooldownID] then
            seenCD[cooldownID] = true
            local info = GetCooldownInfoSafe(cooldownID)
            local catKey = (viewerName == "BuffBarCooldownViewer") and "TrackedBar" or "TrackedBuff"
            local catID = (viewerName == "BuffBarCooldownViewer")
                and ((catEnum and catEnum.TrackedBar) or 3)
                or ((catEnum and catEnum.TrackedBuff) or 2)
            AppendEntry(cooldownID, catKey, catID, true, false, false, true, info)
        end
    end

    return catalog
end

-- Check if a catalog aura entry matches our current watchList
function NS.IsEntryWatched(entry, matchedKeys)
    if not NS.db or not NS.db.watchList then
        return false
    end
    return MatchesWatchList(entry, NS.db.watchList, matchedKeys)
end

-- Add/Remove/Talent helpers for watchList (shared by Options dialog and slash commands)
function NS.AddWatchSpell(nameOrID, skipSync, talent)
    if not NS.db or not nameOrID then
        return false
    end
    local val = tostring(nameOrID):match("^%s*(.-)%s*$")
    if val == "" then
        return false
    end
    local ruleTalent = (type(talent) == "string" and talent ~= "") and talent or "all"

    for _, existing in ipairs(NS.db.watchList) do
        local existingKey = ExtractWatchSpec(existing)
        if existingKey == val then
            return false
        end
    end

    local syncResult
    table.insert(NS.db.watchList, { key = val, talent = ruleTalent })
    NS.db.mode = "list"

    if not skipSync and NS.db.autoSyncCDM and NS.IsTalentMatched(ruleTalent) and not (InCombatLockdown and InCombatLockdown()) then
        syncResult = NS.SyncWatchListToCDM(true, nil, { key = val, isBuff = false })
    else
        NS.RebuildTrackedEntries()
        NS.ApplyNativeCDMVisibility()
    end
    return true, syncResult
end

function NS.GetWatchSpellTalent(entryOrKey)
    if not NS.db or not NS.db.watchList or not entryOrKey then
        return "all"
    end
    local isEntry = type(entryOrKey) == "table"
    local val = (not isEntry) and tostring(entryOrKey):match("^%s*(.-)%s*$") or nil
    for _, item in ipairs(NS.db.watchList) do
        local key, talent = ExtractWatchSpec(item)
        if (isEntry and MatchesWatchList(entryOrKey, { key })) or (not isEntry and key == val) then
            return talent
        end
    end
    return "all"
end

function NS.SetWatchSpellTalent(entryOrKey, talent)
    if not NS.db or not NS.db.watchList or not entryOrKey then
        return false
    end
    local ruleTalent = (type(talent) == "string" and talent ~= "") and talent or "all"
    local isEntry = type(entryOrKey) == "table"
    local val = (not isEntry) and tostring(entryOrKey):match("^%s*(.-)%s*$") or nil
    local updated = false
    for i, item in ipairs(NS.db.watchList) do
        local key = ExtractWatchSpec(item)
        if (isEntry and MatchesWatchList(entryOrKey, { key })) or (not isEntry and key == val) then
            NS.db.watchList[i] = { key = key, talent = ruleTalent }
            updated = true
        end
    end
    if updated then
        NS.RebuildTrackedEntries()
        NS.ApplyNativeCDMVisibility()
        return true, ruleTalent
    end
    return false
end

function NS.CycleWatchSpellTalent(entryOrKey)
    local cur = NS.GetWatchSpellTalent(entryOrKey)
    local nextKey = NS.GetNextTalentKey(cur)
    return NS.SetWatchSpellTalent(entryOrKey, nextKey)
end

function NS.RemoveWatchSpell(nameOrID, skipSync)
    if not NS.db or not nameOrID then
        return false
    end
    local val = tostring(nameOrID):match("^%s*(.-)%s*$")
    local removed = false

    -- Match either exact watchList string or linked spell names/IDs
    for i = #NS.db.watchList, 1, -1 do
        local existingKey = ExtractWatchSpec(NS.db.watchList[i])
        if existingKey == val then
            table.remove(NS.db.watchList, i)
            removed = true
        end
    end

    if removed then
        if not skipSync and NS.db.autoSyncCDM and NS.db.unsyncOnRemove and not (InCombatLockdown and InCombatLockdown()) then
            NS.SyncWatchListToCDM(true)
        else
            NS.RebuildTrackedEntries()
            NS.ApplyNativeCDMVisibility()
        end
    end
    return removed
end

-- Remove any watchList entry that matches a given catalog aura entry (handles ID vs name)
function NS.RemoveWatchEntry(entry, skipSync)
    if not NS.db or not NS.db.watchList or not entry then
        return false
    end
    local removed = false
    for i = #NS.db.watchList, 1, -1 do
        if MatchesWatchList(entry, { NS.db.watchList[i] }) then
            table.remove(NS.db.watchList, i)
            removed = true
        end
    end
    if removed then
        if not skipSync and NS.db.autoSyncCDM and NS.db.unsyncOnRemove and not (InCombatLockdown and InCombatLockdown()) then
            NS.SyncWatchListToCDM(true)
        else
            NS.RebuildTrackedEntries()
            NS.ApplyNativeCDMVisibility()
        end
    end
    return removed
end

-- Check if a catalog aura entry matches our current selfBuffList
function NS.IsSelfBuffWatched(entry)
    if not NS.db or not NS.db.selfBuffList then
        return false
    end
    return MatchesWatchList(entry, NS.db.selfBuffList)
end

-- Add/Remove/Toggle/Talent/Combat helpers for player selfBuffList
function NS.AddSelfBuff(nameOrID, skipSync, trigger, talent, combatMode)
    if not NS.db or not nameOrID then
        return false
    end
    local val = tostring(nameOrID):match("^%s*(.-)%s*$")
    if val == "" then
        return false
    end
    local trig = NormalizeTrigger(trigger)
    local ruleTalent = (type(talent) == "string" and talent ~= "") and talent or "all"
    local cMode = NormalizeCombatMode(combatMode)

    for _, existing in ipairs(NS.db.selfBuffList) do
        local existingKey = ExtractBuffSpec(existing)
        if existingKey == val then
            return false
        end
    end

    table.insert(NS.db.selfBuffList, { key = val, trigger = trig, talent = ruleTalent, combatMode = cMode })

    if not skipSync and NS.db.autoSyncCDM and NS.IsTalentMatched(ruleTalent) and not (InCombatLockdown and InCombatLockdown()) then
        NS.SyncWatchListToCDM(true, nil, { key = val, isBuff = true })
    else
        NS.RebuildTrackedEntries()
        NS.ApplyNativeCDMVisibility()
    end
    return true
end

function NS.SetSelfBuffTrigger(nameOrID, trigger)
    if not NS.db or not NS.db.selfBuffList or not nameOrID then
        return false
    end
    local val = tostring(nameOrID):match("^%s*(.-)%s*$")
    local trig = NormalizeTrigger(trigger)
    for i, item in ipairs(NS.db.selfBuffList) do
        local key, _, talent, combatMode = ExtractBuffSpec(item)
        if key == val then
            NS.db.selfBuffList[i] = { key = key, trigger = trig, talent = talent, combatMode = combatMode }
            NS.RebuildTrackedEntries()
            return true, trig
        end
    end
    return false
end

function NS.ToggleSelfBuffTrigger(nameOrID)
    if not NS.db or not NS.db.selfBuffList or not nameOrID then
        return false
    end
    local val = tostring(nameOrID):match("^%s*(.-)%s*$")
    for i, item in ipairs(NS.db.selfBuffList) do
        local key, curTrigger, talent, combatMode = ExtractBuffSpec(item)
        if key == val then
            local nextTrigger = (curTrigger == "present") and "missing" or "present"
            NS.db.selfBuffList[i] = { key = key, trigger = nextTrigger, talent = talent, combatMode = combatMode }
            NS.RebuildTrackedEntries()
            return true, nextTrigger
        end
    end
    return false
end

function NS.GetSelfBuffCombatMode(entryOrKey)
    if not NS.db or not NS.db.selfBuffList or not entryOrKey then
        return "always"
    end
    local isEntry = type(entryOrKey) == "table"
    local val = (not isEntry) and tostring(entryOrKey):match("^%s*(.-)%s*$") or nil
    for _, item in ipairs(NS.db.selfBuffList) do
        local key, _, _, combatMode = ExtractBuffSpec(item)
        if (isEntry and MatchesWatchList(entryOrKey, { key })) or (not isEntry and key == val) then
            return combatMode
        end
    end
    return "always"
end
NS.GetSelfBuffShowInCombat = NS.GetSelfBuffCombatMode

function NS.SetSelfBuffCombatMode(entryOrKey, combatMode)
    if not NS.db or not NS.db.selfBuffList or not entryOrKey then
        return false
    end
    local cMode = NormalizeCombatMode(combatMode)
    local isEntry = type(entryOrKey) == "table"
    local val = (not isEntry) and tostring(entryOrKey):match("^%s*(.-)%s*$") or nil
    local updated = false
    for i, item in ipairs(NS.db.selfBuffList) do
        local key, curTrigger, curTalent = ExtractBuffSpec(item)
        if (isEntry and MatchesWatchList(entryOrKey, { key })) or (not isEntry and key == val) then
            NS.db.selfBuffList[i] = { key = key, trigger = curTrigger, talent = curTalent, combatMode = cMode }
            updated = true
        end
    end
    if updated then
        NS.RebuildTrackedEntries()
        return true, cMode
    end
    return false
end
NS.SetSelfBuffShowInCombat = NS.SetSelfBuffCombatMode

function NS.CycleSelfBuffCombatMode(entryOrKey)
    local cur = NS.GetSelfBuffCombatMode(entryOrKey)
    return NS.SetSelfBuffCombatMode(entryOrKey, GetNextCombatMode(cur))
end
NS.ToggleSelfBuffShowInCombat = NS.CycleSelfBuffCombatMode

function NS.GetSelfBuffTalent(entryOrKey)
    if not NS.db or not NS.db.selfBuffList or not entryOrKey then
        return "all"
    end
    local isEntry = type(entryOrKey) == "table"
    local val = (not isEntry) and tostring(entryOrKey):match("^%s*(.-)%s*$") or nil
    for _, item in ipairs(NS.db.selfBuffList) do
        local key, _, talent = ExtractBuffSpec(item)
        if (isEntry and MatchesWatchList(entryOrKey, { key })) or (not isEntry and key == val) then
            return talent
        end
    end
    return "all"
end

function NS.SetSelfBuffTalent(entryOrKey, talent)
    if not NS.db or not NS.db.selfBuffList or not entryOrKey then
        return false
    end
    local ruleTalent = (type(talent) == "string" and talent ~= "") and talent or "all"
    local isEntry = type(entryOrKey) == "table"
    local val = (not isEntry) and tostring(entryOrKey):match("^%s*(.-)%s*$") or nil
    local updated = false
    for i, item in ipairs(NS.db.selfBuffList) do
        local key, curTrigger, _, combatMode = ExtractBuffSpec(item)
        if (isEntry and MatchesWatchList(entryOrKey, { key })) or (not isEntry and key == val) then
            NS.db.selfBuffList[i] = { key = key, trigger = curTrigger, talent = ruleTalent, combatMode = combatMode }
            updated = true
        end
    end
    if updated then
        NS.RebuildTrackedEntries()
        NS.ApplyNativeCDMVisibility()
        return true, ruleTalent
    end
    return false
end

function NS.CycleSelfBuffTalent(entryOrKey)
    local cur = NS.GetSelfBuffTalent(entryOrKey)
    local nextKey = NS.GetNextTalentKey(cur)
    return NS.SetSelfBuffTalent(entryOrKey, nextKey)
end

function NS.RemoveSelfBuff(nameOrID, skipSync)
    if not NS.db or not nameOrID then
        return false
    end
    local val = tostring(nameOrID):match("^%s*(.-)%s*$")
    local removed = false

    for i = #NS.db.selfBuffList, 1, -1 do
        local existingKey = ExtractBuffSpec(NS.db.selfBuffList[i])
        if existingKey == val then
            table.remove(NS.db.selfBuffList, i)
            removed = true
        end
    end

    if removed then
        if not skipSync and NS.db.autoSyncCDM and NS.db.unsyncOnRemove and not (InCombatLockdown and InCombatLockdown()) then
            NS.SyncWatchListToCDM(true)
        else
            NS.RebuildTrackedEntries()
            NS.ApplyNativeCDMVisibility()
        end
    end
    return removed
end

function NS.RemoveSelfBuffEntry(entry, skipSync)
    if not NS.db or not NS.db.selfBuffList or not entry then
        return false
    end
    local removed = false
    for i = #NS.db.selfBuffList, 1, -1 do
        if MatchesWatchList(entry, { NS.db.selfBuffList[i] }) then
            table.remove(NS.db.selfBuffList, i)
            removed = true
        end
    end
    if removed then
        if not skipSync and NS.db.autoSyncCDM and NS.db.unsyncOnRemove and not (InCombatLockdown and InCombatLockdown()) then
            NS.SyncWatchListToCDM(true)
        else
            NS.RebuildTrackedEntries()
            NS.ApplyNativeCDMVisibility()
        end
    end
    return removed
end

-- Helper to move a cooldownID into a target CDM category safely
local function SetCooldownCategorySafe(settings, dp, lm, cooldownID, targetCat)
    local attempts = {
        { obj = dp, fn = "SetCooldownToCategory" },
        { obj = settings, fn = "SetCooldownToCategory" },
        { obj = lm, fn = "SetCooldownToCategory" },
        { obj = dp, fn = "SetCategory" },
    }
    for _, att in ipairs(attempts) do
        if att.obj and type(att.obj[att.fn]) == "function" then
            local ok, res = pcall(att.obj[att.fn], att.obj, cooldownID, targetCat)
            if ok then
                local status = Enum and Enum.CooldownLayoutStatus
                if res == false or (type(res) == "number" and status and res ~= status.Success) then
                    return false, att.fn, res
                end
                return true, att.fn, res
            end
        end
    end
    return false, "no_setter", nil
end

-- Helper to commit/save CDM layout changes cleanly.
-- IMPORTANT: Never call BuffIconCooldownViewer:RefreshLayout() or BuffBarCooldownViewer:RefreshLayout()
-- directly from addon code — doing so taints Blizzard's CooldownViewer item frames and causes
-- secret-value boolean test errors in CooldownViewerItemData.lua during combat!
local function CommitCDMLayoutChanges(settings, dp, lm)
    if dp and type(dp.MarkDirty) == "function" then
        pcall(dp.MarkDirty, dp)
    end
    if settings and type(settings.SaveCurrentLayout) == "function" then
        pcall(settings.SaveCurrentLayout, settings)
    elseif lm and type(lm.SaveLayouts) == "function" then
        pcall(lm.SaveLayouts, lm)
    elseif lm and type(lm.SaveCurrentLayout) == "function" then
        pcall(lm.SaveCurrentLayout, lm)
    end
end

-- Automatically synchronize FAW's watchList into Blizzard's Cooldown Manager (out of combat)
function NS.SyncWatchListToCDM(silent, retryID, addedRule)
    local result = {
        ok = false,
        synced = {},
        unsynced = {},
        alreadySynced = {},
        missingFromCDM = {},
        failed = {},
        message = "",
    }

    if InCombatLockdown and InCombatLockdown() then
        result.message = "战斗中无法修改暴雪冷却设置，请脱战后再同步。"
        if not silent then
            NS.Print(result.message)
        end
        return result
    end

    -- Ensure Blizzard Cooldown Manager CVar is enabled
    if C_CVar and C_CVar.GetCVarBool and C_CVar.SetCVar then
        local okGet, enabled = pcall(C_CVar.GetCVarBool, "cooldownViewerEnabled")
        if okGet and not enabled then
            pcall(C_CVar.SetCVar, "cooldownViewerEnabled", "1")
            NS.Debug("Enabled CVar cooldownViewerEnabled=1")
        end
    elseif GetCVar and SetCVar then
        if GetCVar("cooldownViewerEnabled") == "0" then
            pcall(SetCVar, "cooldownViewerEnabled", "1")
        end
    end

    local settings, dp, lm = NS.EnsureCooldownSettingsLoaded()
    if not settings and not dp then
        NS.RebuildTrackedEntries()
        NS.ApplyNativeCDMVisibility()
        result.message = "未能加载暴雪冷却设置界面（CooldownViewerSettings）。"
        if not silent then
            NS.Print(result.message)
        end
        return result
    end

    local catEnum = Enum and Enum.CooldownViewerCategory
    local trackedBuffCat = (catEnum and catEnum.TrackedBuff) or 2
    local hiddenAuraCat = (catEnum and (catEnum.HiddenAura or catEnum.HiddenPassive)) or -2

    local catalog = NS.GetAllCatalogAuras(false, true)
    local watchList = (NS.db and NS.db.watchList) or {}
    local selfBuffList = (NS.db and NS.db.selfBuffList) or {}
    local anyChanged = false
    local directSelfBuffs = {}

    local pending = {}
    local function SyncEntry(match, raw, isBuff)
        if not match or (isBuff and match.unknown) then
            table.insert(isBuff and directSelfBuffs or result.missingFromCDM, tostring(raw))
        elseif match.unknown then
            table.insert(result.failed, tostring(raw) .. "（当前不可用）")
        elseif match.isTracked then
            table.insert(result.alreadySynced, match.name)
        elseif not pending[match.cooldownID] then
            local ok, method, status = SetCooldownCategorySafe(settings, dp, lm, match.cooldownID, trackedBuffCat)
            if ok then
                pending[match.cooldownID] = match.name
                anyChanged = true
            else
                table.insert(result.failed, match.name .. "（" .. tostring(status or method) .. "）")
            end
        end
    end
    local function SyncSpell(raw, isBuff)
        local match, best = nil, -1
        for _, entry in ipairs(catalog) do
            if (entry.selfAura == nil or entry.selfAura == isBuff) and MatchesWatchList(entry, {raw}) then
                local exact = entry.name == raw or tonumber(raw) == entry.spellID and entry.spellID ~= nil
                local score = (entry.unknown and 0 or 8) + (exact and 4 or 0)
                    + (entry.selfAura == isBuff and 2 or 0) + (entry.isTracked and 1 or 0)
                if score > best then match, best = entry, score end
            end
        end
        SyncEntry(match, raw, isBuff)
    end
    if addedRule then
        SyncSpell(addedRule.key, addedRule.isBuff)
    elseif retryID then
        local found = false
        for _, entry in ipairs(catalog) do
            if entry.cooldownID == retryID and entry.selfAura ~= true and NS.IsEntryWatched(entry) then
                found = true
                SyncEntry(entry, entry.name, false)
                break
            end
        end
        if not found then table.insert(result.failed, "未找到该监控项") end
    else
        for _, raw in ipairs(watchList) do
            local key, talent = ExtractWatchSpec(raw)
            if key ~= "" and NS.IsTalentMatched(talent) then
                SyncSpell(key, false)
            end
        end
        for _, raw in ipairs(selfBuffList) do
            local key, _, talent = ExtractBuffSpec(raw)
            if key ~= "" and NS.IsTalentMatched(talent) then
                SyncSpell(key, true)
            end
        end
    end

    -- 2. Optional two-way unsync: move unchecked auras out of TrackedBuff -> HiddenAura
    if not addedRule and not retryID and NS.db and NS.db.unsyncOnRemove and NS.db.mode == "list" then
        for _, entry in ipairs(catalog) do
            if entry.isTracked and entry.category == "TrackedBuff"
                and not MatchesWatchList(entry, watchList)
                and not MatchesWatchList(entry, selfBuffList) then
                local okUnset = SetCooldownCategorySafe(settings, dp, lm, entry.cooldownID, hiddenAuraCat)
                if okUnset then
                    anyChanged = true
                    table.insert(result.unsynced, entry.name)
                end
            end
        end
    end

    if anyChanged then
        CommitCDMLayoutChanges(settings, dp, lm)
    end

    -- Re-scan and verify
    NS.HookCooldownViewers()
    NS.RebuildTrackedEntries()
    NS.ApplyNativeCDMVisibility()

    if next(pending) then
        local tracked = {}
        for _, entry in ipairs(NS.GetAllCatalogAuras(true, true)) do
            if entry.isTracked then tracked[entry.cooldownID] = true end
        end
        for id, name in pairs(pending) do
            if tracked[id] then
                table.insert(result.synced, name)
            else
                table.insert(result.failed, name .. "（未在当前布局确认）")
            end
        end
    end
    result.ok = #result.failed == 0 and #result.missingFromCDM == 0

    -- Compose human-friendly status summary
    local parts = {}
    if #result.synced > 0 then
        table.insert(parts, "已自动同步到冷却设置: " .. table.concat(result.synced, "、"))
    end
    if #result.unsynced > 0 then
        table.insert(parts, "已从冷却设置移出: " .. table.concat(result.unsynced, "、"))
    end
    if anyChanged then
        NS.cdmSyncNeedsReload = true
        table.insert(parts, "为避免战斗中暴雪冷却管理器污染报错，建议 /reload 重载界面")
    end
    if #result.synced == 0 and #result.unsynced == 0 and #result.alreadySynced > 0 and #result.failed == 0 then
        table.insert(parts, string.format("全部 %d 项冷却管理器技能已启用", #result.alreadySynced))
    end
    if #directSelfBuffs > 0 then
        table.insert(parts, "自身增益直接检测生效: " .. table.concat(directSelfBuffs, "、"))
    end
    if #result.missingFromCDM > 0 then
        table.insert(parts, "冷却管理器库中未找到减益: " .. table.concat(result.missingFromCDM, "、"))
    end
    if #result.failed > 0 then
        table.insert(parts, "未能自动写入（请手动拖入或发 /faw diag 排查）: " .. table.concat(result.failed, "、"))
    end
    if #parts == 0 then
        table.insert(parts, "同步完成（当前监控列表为空）")
    end

    result.message = table.concat(parts, "；")
    if not silent then
        NS.Print(result.message)
    end
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow(result.message)
    end
    return result
end

-- Determine active state of a single Blizzard CDM item frame.
-- Returns: activeValue (bool or secret bool), isSecret (bool), source (string)
function NS.ReadItemActiveState(item)
    if not item then
        return false, false, "nil_item"
    end

    -- 1. Direct raw isActive field check (never call Blizzard Lua method item:IsActive())
    local okActive, isActiveVal = pcall(function()
        return item.isActive
    end)
    if okActive and isActiveVal ~= nil then
        if IsSecret(isActiveVal) then
            return isActiveVal, true, "IsActive(secret)"
        end
        return isActiveVal == true, false, "IsActive"
    end

    -- 2. Check IsShown()
    local okShown, shown = pcall(item.IsShown, item)
    if not okShown then
        return false, false, "IsShown_err"
    end
    if IsSecret(shown) then
        return shown, true, "IsShown(secret)"
    end
    if not shown then
        return false, false, "hidden"
    end

    -- 3. Check item's own local alpha (unaffected by parent viewer SetAlpha(0))
    local okAlpha, alpha = pcall(item.GetAlpha, item)
    if okAlpha and alpha ~= nil then
        if not IsSecret(alpha) and type(alpha) == "number" and alpha <= 0.05 then
            return false, false, "alpha0"
        end
    end

    -- 4. Check auraInstanceID (non-nil means active, even if the ID itself is a secret value)
    local okAuraID, auraID = pcall(function()
        return item.auraInstanceID
    end)
    if okAuraID and auraID ~= nil then
        return true, false, IsSecret(auraID) and "auraID(secret_nonnil)" or "auraID"
    end

    -- 5. Check icon desaturation (when Blizzard "Hide When Inactive" is unchecked, inactive icons are desaturated)
    local okDesat, isDesat = pcall(function()
        local tex = item.Icon or item.icon
        if tex and tex.IsDesaturated then
            return tex:IsDesaturated()
        end
        return nil
    end)
    if okDesat and isDesat ~= nil and not IsSecret(isDesat) then
        if isDesat == true then
            return false, false, "desaturated"
        end
    end

    -- 6. Frame is shown and visible with no inactive markers
    return true, false, "shown"
end

-- Hook item frame scripts/methods safely without modifying Blizzard objects
local function HookItemFrame(item)
    if not item or hookedItems[item] then
        return
    end
    hookedItems[item] = true

    local function OnItemChanged()
        NS.UpdateActiveStates()
    end

    pcall(function()
        item:HookScript("OnShow", OnItemChanged)
        item:HookScript("OnHide", OnItemChanged)
    end)

    local methodNames = {
        "OnActiveStateChanged",
        "RefreshActive",
        "RefreshData",
        "SetIsActive",
        "ClearAura",
    }
    for _, methodName in ipairs(methodNames) do
        if type(item[methodName]) == "function" then
            pcall(hooksecurefunc, item, methodName, OnItemChanged)
        end
    end
end

-- Hook viewer frames safely (defer layout rebuilds to next frame to stay out of Blizzard's execution stack)
local rebuildScheduled = false
local function ScheduleRebuildTrackedEntries()
    if rebuildScheduled then
        return
    end
    if C_Timer and C_Timer.After then
        rebuildScheduled = true
        C_Timer.After(0, function()
            rebuildScheduled = false
            NS.RebuildTrackedEntries()
            NS.ApplyNativeCDMVisibility()
        end)
    else
        NS.RebuildTrackedEntries()
        NS.ApplyNativeCDMVisibility()
    end
end

function NS.HookCooldownViewers()
    for _, v in ipairs(GetAuraViewers()) do
        local viewer = v.frame
        if viewer and not hookedViewers[viewer] then
            hookedViewers[viewer] = true

            local function OnViewerUpdated()
                NS.UpdateActiveStates()
            end

            local function OnViewerLayoutUpdated()
                ScheduleRebuildTrackedEntries()
            end

            if type(viewer.RefreshLayout) == "function" then
                pcall(hooksecurefunc, viewer, "RefreshLayout", OnViewerLayoutUpdated)
            end
            if type(viewer.RefreshData) == "function" then
                pcall(hooksecurefunc, viewer, "RefreshData", OnViewerUpdated)
            end
            if type(viewer.UpdateLayout) == "function" then
                pcall(hooksecurefunc, viewer, "UpdateLayout", OnViewerLayoutUpdated)
            end
        end
    end
end

-- Optionally hide Blizzard's native BuffIcon/BuffBar viewers visually (alpha=0, never Hide())
function NS.ApplyNativeCDMVisibility()
    if not NS.db then
        return
    end
    local hasAnyCDM = (#NS.trackedEntries > 0)
    if not hasAnyCDM then
        for _, sb in ipairs(NS.trackedSelfBuffs) do
            if sb.sourceType == "cdm" then
                hasAnyCDM = true
                break
            end
        end
    end
    local shouldHide = NS.db.enabled and NS.db.hideNativeCDM and hasAnyCDM
    for _, v in ipairs(GetAuraViewers()) do
        local viewer = v.frame
        if viewer then
            if shouldHide then
                pcall(viewer.SetAlpha, viewer, 0)
                nativeAlphaApplied = true
            elseif nativeAlphaApplied then
                pcall(viewer.SetAlpha, viewer, 1)
            end
        end
    end
    if not shouldHide then
        nativeAlphaApplied = false
    end
end

-- Keep the observed texture after the aura expires and across reloads.
local function RememberBuffIcon(entry, icon, id)
    if not entry.rawKey then return end
    local cache = NS.db.buffIcons
    if not ValidIcon(icon) and not cache[entry.rawKey] and not IsSecret(id) and id then
        icon = NS.GetSpellTextureSafe(id)
    end
    if not ValidIcon(icon) or type(icon) ~= "number" then return end
    cache[entry.rawKey] = icon
    if entry.icon ~= icon then
        entry.icon = icon
        if NS.RefreshConfigWindow then NS.RefreshConfigWindow() end
    end
end

-- Check a player self-buff directly via C_UnitAuras (secret-value safe for 12.x / Forever 16001).
-- Returns: isActive (bool), isSecret (bool), source (string)
function NS.CheckPlayerBuffDirect(entry)
    if not entry then
        return true, false, "nil_entry"
    end

    local inCombat = UnitAffectingCombat("player") or (InCombatLockdown and InCombatLockdown())

    local directCheckAvailable = false
    local scanFailed = false

    local candidateSpellIDs = {}
    -- Nightfall grants Shadow Trance, which can have a different ID from the CDM spell.
    if entry.rawKey == "暗影冥思" or entry.name == "暗影冥思" or entry.rawKey == "17941" then
        candidateSpellIDs[17941] = true
    end
    if entry.spellID then candidateSpellIDs[entry.spellID] = true end
    if entry.overrideSpellID then candidateSpellIDs[entry.overrideSpellID] = true end
    if type(entry.linkedSpellIDs) == "table" then
        for _, lsid in ipairs(entry.linkedSpellIDs) do
            if lsid and not IsSecret(lsid) then
                candidateSpellIDs[lsid] = true
            end
        end
    end

    -- 1. Try direct by-name / by-spellID lookup first
    if C_UnitAuras then
        if entry.name and C_UnitAuras.GetAuraDataBySpellName then
            directCheckAvailable = true
            local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", entry.name, "HELPFUL")
            if ok and not IsSecret(aura) and type(aura) == "table" then
                RememberBuffIcon(entry, aura.icon, aura.spellId)
                return true, false, "direct_name"
            end
        end
        if C_UnitAuras.GetPlayerAuraBySpellID then
            for sid in pairs(candidateSpellIDs) do
                directCheckAvailable = true
                local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, sid)
                if ok and not IsSecret(aura) and type(aura) == "table" then
                    RememberBuffIcon(entry, aura.icon, aura.spellId)
                    return true, false, "direct_id"
                end
            end
        end
    end

    -- 2. Scan player helpful auras by index (handles rank/name variants & detects secret-value lockdown)
    local sawSecret = false
    local sawReadable = false
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        directCheckAvailable = true
        for idx = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", idx, "HELPFUL")
            if not ok then
                sawSecret = true
                scanFailed = true
                break
            end
            if IsSecret(aura) then
                sawSecret = true
            elseif aura == nil then
                break
            else
                local aName = aura.name
                local aSpellID = aura.spellId
                if IsSecret(aName) or IsSecret(aSpellID) then
                    sawSecret = true
                else
                    sawReadable = true
                    if aSpellID and candidateSpellIDs[aSpellID] then
                        RememberBuffIcon(entry, aura.icon, aSpellID)
                        return true, false, "direct_scan_id"
                    end
                    if entry.name and aName == entry.name then
                        RememberBuffIcon(entry, aura.icon, aSpellID)
                        return true, false, "direct_scan_name"
                    end
                end
            end
        end
    elseif AuraUtil and AuraUtil.FindAuraByName and entry.name then
        directCheckAvailable = true
        local ok, auraName, icon = pcall(AuraUtil.FindAuraByName, entry.name, "player", "HELPFUL")
        if ok and not IsSecret(auraName) and auraName ~= nil then
            RememberBuffIcon(entry, icon)
            return true, false, "direct_legacy"
        elseif not ok then
            scanFailed = true
        end
    end

    -- 3. If Blizzard obfuscates/blocks player auras (in combat or out of combat), never report direct_missing
    if inCombat and (sawSecret or not sawReadable) then
        return true, false, "direct_combat_paused"
    end

    if sawSecret or not directCheckAvailable or scanFailed then
        return false, false, "direct_unavailable"
    end

    return false, false, "direct_missing"
end

-- Scan live viewer item frames and player buffs, then push unified active/missing states to UI
function NS.UpdateActiveStates()
    if not NS.UpdateUIStates then
        return
    end

    local checkSelf = NS.ShouldCheckSelfBuffs() and (#NS.trackedSelfBuffs > 0)
    local checkTarget = NS.ShouldCheckTarget() and (#NS.trackedEntries > 0)

    if not checkSelf and not checkTarget then
        NS.UpdateUIStates(nil, nil, false)
        return
    end

    -- Collect live CDM item frames if any CDM-backed self-buff or target debuff needs evaluation
    local inCombat = UnitAffectingCombat("player") and true or false
    local needCDM = checkTarget
    if not needCDM and checkSelf then
        for _, sb in ipairs(NS.trackedSelfBuffs) do
            if sb.sourceType == "cdm" and ShouldShowBuffForCombatState(sb.combatMode, inCombat) then
                needCDM = true
                break
            end
        end
    end

    local itemsByCooldownID = {}
    local itemsBySpellID = {}

    local function AddMappedItem(map, key, item)
        if not key then return end
        local list = map[key]
        if not list then
            list = {}
            map[key] = list
        end
        for _, existing in ipairs(list) do
            if existing == item then
                return
            end
        end
        table.insert(list, item)
    end

    if needCDM then
        for _, v in ipairs(GetAuraViewers()) do
            local items = CollectViewerItems(v.frame)
            for _, item in ipairs(items) do
                local cdID = GetItemCooldownID(item)
                local spID = GetItemSpellID(item)
                if cdID or spID then
                    HookItemFrame(item)
                    if cdID then
                        AddMappedItem(itemsByCooldownID, cdID, item)
                    end
                    if spID then
                        AddMappedItem(itemsBySpellID, spID, item)
                    end
                end
            end
        end
    end

    local displayEntries = {}
    local states = {}

    local function EvaluateCDMEntry(entry)
        local candidates = {}
        local seen = {}
        local function CollectFrom(list)
            if not list then return end
            for _, item in ipairs(list) do
                if not seen[item] then
                    seen[item] = true
                    table.insert(candidates, item)
                end
            end
        end

        if entry.cooldownID then
            CollectFrom(itemsByCooldownID[entry.cooldownID])
        end
        if entry.overrideSpellID then
            CollectFrom(itemsBySpellID[entry.overrideSpellID])
        end
        if entry.spellID then
            CollectFrom(itemsBySpellID[entry.spellID])
        end
        if type(entry.linkedSpellIDs) == "table" then
            for _, lsid in ipairs(entry.linkedSpellIDs) do
                if lsid and not IsSecret(lsid) then
                    CollectFrom(itemsBySpellID[lsid])
                end
            end
        end

        local bestSecret = nil
        local firstInactive = nil
        for _, item in ipairs(candidates) do
            local activeVal, isSecret, source = NS.ReadItemActiveState(item)
            if not isSecret and activeVal == true then
                return {
                    active = true,
                    isSecret = false,
                    source = source,
                    hasFrame = true,
                }
            elseif isSecret and not bestSecret then
                bestSecret = {
                    active = activeVal,
                    isSecret = true,
                    source = source,
                    hasFrame = true,
                }
            elseif not firstInactive then
                firstInactive = {
                    active = false,
                    isSecret = false,
                    source = source,
                    hasFrame = true,
                }
            end
        end

        if bestSecret then
            return bestSecret
        end
        if firstInactive then
            return firstInactive
        end
        return {
            active = false,
            isSecret = false,
            source = "no_frame",
            hasFrame = false,
        }
    end

    -- 1. Evaluate player self-buffs first (cyan glow when missing, emerald glow when present)
    if checkSelf then
        for _, entry in ipairs(NS.trackedSelfBuffs) do
            if ShouldShowBuffForCombatState(entry.combatMode, inCombat) then
                table.insert(displayEntries, entry)
                local activeVal, isSecret, source = NS.CheckPlayerBuffDirect(entry)
                local hasFrame = false
                local suppressed = false
                if (source == "direct_unavailable" or source == "direct_combat_paused")
                    and entry.sourceType == "cdm" then
                    local cdmState = EvaluateCDMEntry(entry)
                    if cdmState.hasFrame then
                        activeVal = cdmState.active
                        isSecret = cdmState.isSecret
                        source = cdmState.source
                        hasFrame = true
                    else
                        -- Avoid false alarms for both missing-mode and present-mode when check cannot run.
                        suppressed = true
                        if source == "direct_unavailable" then
                            source = "check_unavailable"
                        end
                    end
                elseif source == "direct_unavailable" or source == "direct_combat_paused" then
                    suppressed = true
                    if source == "direct_unavailable" then
                        source = "check_unavailable"
                    end
                end
                table.insert(states, {
                    active = activeVal,
                    isSecret = isSecret,
                    source = source,
                    hasFrame = hasFrame,
                    suppressed = suppressed,
                })
            end
        end
    end

    -- 2. Evaluate target debuffs (golden glow when missing)
    if checkTarget then
        for _, entry in ipairs(NS.trackedEntries) do
            table.insert(displayEntries, entry)
            table.insert(states, EvaluateCDMEntry(entry))
        end
    end

    NS.UpdateUIStates(displayEntries, states, false)
end

-- Comprehensive diagnostic report (/faw diag)
function NS.PrintDiagnostics()
    NS.Print("=== ForeverAuraWatch 诊断报告 ===")
    local _, classToken = UnitClass("player")
    NS.Print(string.format(
        "职业=%s | 启用=%s | 模式=%s | 仅战斗=%s | 隐藏原生CDM=%s | 锁定(减益/增益)=%s/%s | 战斗中=%s",
        tostring(classToken),
        tostring(NS.db.enabled),
        tostring(NS.db.mode),
        tostring(NS.db.onlyInCombat),
        tostring(NS.db.hideNativeCDM),
        tostring(NS.db.locked),
        tostring(NS.db.buffBar and NS.db.buffBar.locked),
        tostring(UnitAffectingCombat("player"))
    ))
    NS.Print(string.format(
        "目标存在=%s | 可攻击=%s | 存活=%s | 触发条件满足=%s",
        tostring(UnitExists("target")),
        tostring(UnitExists("target") and UnitCanAttack("player", "target") or false),
        tostring(UnitExists("target") and not UnitIsDeadOrGhost("target") or false),
        tostring(NS.ShouldCheckTarget())
    ))

    local cdmEnabled = GetCVar and GetCVar("cooldownViewerEnabled")
    NS.Print("CVar cooldownViewerEnabled = " .. SafeToString(cdmEnabled))

    -- 1. Dump C_CooldownViewer category sets
    if C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCategorySet then
        local catEnum = Enum and Enum.CooldownViewerCategory
        local cats = {
            { id = (catEnum and catEnum.Essential) or 0, name = "Essential(0)" },
            { id = (catEnum and catEnum.Utility) or 1, name = "Utility(1)" },
            { id = (catEnum and catEnum.TrackedBuff) or 2, name = "TrackedBuff(2)" },
            { id = (catEnum and catEnum.TrackedBar) or 3, name = "TrackedBar(3)" },
        }
        for _, cat in ipairs(cats) do
            local ok, ids = pcall(C_CooldownViewer.GetCooldownViewerCategorySet, cat.id)
            if ok and type(ids) == "table" then
                NS.Print(string.format("[CDM分类 %s] 共 %d 项:", cat.name, #ids))
                for idx, cdID in ipairs(ids) do
                    local info = GetCooldownInfoSafe(cdID)
                    if info then
                        local sid = info.overrideSpellID or info.spellID
                        local sname = NS.GetSpellNameSafe(sid) or "?"
                        NS.Print(string.format(
                            "  #%d cdID=%s spellID=%s(%s) selfAura=%s hasAura=%s",
                            idx,
                            SafeToString(cdID),
                            SafeToString(sid),
                            SafeToString(sname),
                            SafeToString(info.selfAura),
                            SafeToString(info.hasAura)
                        ))
                    else
                        NS.Print(string.format("  #%d cdID=%s (info=nil)", idx, SafeToString(cdID)))
                    end
                end
            else
                NS.Print(string.format("[CDM分类 %s] 查询失败或为空", cat.name))
            end
        end
    else
        NS.Print("C_CooldownViewer.GetCooldownViewerCategorySet 不可用")
    end

    -- 2. Dump live child/pooled frames across all 4 viewers
    for _, v in ipairs(GetAllViewers()) do
        local viewer = v.frame
        local items = CollectViewerItems(viewer)
        local validCount = 0
        NS.Print(string.format(
            "[框体 %s] shown=%s alpha=%s 扫描子帧=%d",
            v.name,
            SafeToString(viewer:IsShown()),
            SafeToString(viewer:GetAlpha()),
            #items
        ))
        for _, item in ipairs(items) do
            local cdID = GetItemCooldownID(item)
            local spID = GetItemSpellID(item)
            if cdID or spID then
                validCount = validCount + 1
                local info = cdID and GetCooldownInfoSafe(cdID)
                local sid = spID or (info and (info.overrideSpellID or info.spellID))
                local sname = NS.GetSpellNameSafe(sid) or "?"
                local activeVal, isSecret, source = NS.ReadItemActiveState(item)
                local okShown, shown = pcall(item.IsShown, item)
                local okAlpha, alpha = pcall(item.GetAlpha, item)
                local okAura, auraID = pcall(function() return item.auraInstanceID end)
                local okDesat, desat = pcall(function()
                    local tex = item.Icon or item.icon
                    return tex and tex.IsDesaturated and tex:IsDesaturated()
                end)
                NS.Print(string.format(
                    "  item cdID=%s spell=%s(%s) shown=%s alpha=%s auraID=%s desat=%s => active=%s(%s)",
                    SafeToString(cdID),
                    SafeToString(sid),
                    SafeToString(sname),
                    okShown and SafeToString(shown) or "err",
                    okAlpha and SafeToString(alpha) or "err",
                    okAura and SafeToString(auraID) or "err",
                    okDesat and SafeToString(desat) or "err",
                    SafeToString(activeVal),
                    tostring(source)
                ))
            end
        end
        if validCount == 0 and #items > 0 then
            -- Print sample keys of first child so we know exact mixin structure if field names differ
            local first = items[1]
            local keys = {}
            for k in pairs(first) do
                if type(k) == "string" and (
                    k:lower():find("cool") or k:lower():find("aura") or
                    k:lower():find("spell") or k:lower():find("active") or
                    k:lower():find("info") or k:lower():find("icon")
                ) then
                    table.insert(keys, k)
                end
            end
            table.sort(keys)
            NS.Print("  (未识别到 cdID/spellID；首个子帧相关字段: " .. (#keys > 0 and table.concat(keys, ", ") or "无") .. ")")
        end
    end

    -- 3. Dump current talent & matched trackedEntries & selfBuffs
    local availTalents, activeTalent = NS.GetAvailableTalents()
    local availSummary = {}
    for _, t in ipairs(availTalents) do
        table.insert(availSummary, t.label .. "(" .. t.key .. ")")
    end
    NS.Print(string.format("[当前天赋识别] mode=%s | key=%s | 名称=%s | 可用=%s",
        tostring(activeTalent.mode), tostring(activeTalent.key), tostring(activeTalent.label),
        #availSummary > 0 and table.concat(availSummary, ", ") or "(无)"))

    local watchListSummary = {}
    for _, raw in ipairs(NS.db.watchList or {}) do
        local key, talent = ExtractWatchSpec(raw)
        if key ~= "" then
            table.insert(watchListSummary, key .. "[" .. NS.GetTalentLabel(talent) .. "]")
        end
    end
    NS.Print(string.format("[当前目标减益追踪] 共 %d 项 (watchList=%s):", #NS.trackedEntries, table.concat(watchListSummary, ", ")))
    for i, e in ipairs(NS.trackedEntries) do
        NS.Print(string.format("  %d. %s (cdID=%s spellID=%s cat=%s)", i, e.name, tostring(e.cooldownID), tostring(e.spellID), e.category))
    end

    local buffListSummary = {}
    for _, raw in ipairs(NS.db.selfBuffList or {}) do
        local key, trig, talent, combatMode = ExtractBuffSpec(raw)
        if key ~= "" then
            table.insert(buffListSummary, key .. "(" .. (trig == "present" and "存在时" or "缺少时") .. "/" .. GetCombatModeLabel(combatMode) .. "/" .. NS.GetTalentLabel(talent) .. ")")
        end
    end
    NS.Print(string.format("[当前自身增益追踪] 启用=%s | 触发=%s | 共 %d 项 (selfBuffList=%s):",
        tostring(NS.db.enableSelfBuffs ~= false), tostring(NS.ShouldCheckSelfBuffs()), #NS.trackedSelfBuffs, table.concat(buffListSummary, ", ")))
    for i, sb in ipairs(NS.trackedSelfBuffs) do
        local activeVal, _, src = NS.CheckPlayerBuffDirect(sb)
        NS.Print(string.format("  %d. %s (trigger=%s combat=%s type=%s cdID=%s active=%s src=%s)",
            i, sb.name, tostring(sb.trigger or "missing"), GetCombatModeLabel(sb.combatMode), tostring(sb.sourceType), tostring(sb.cooldownID), SafeToString(activeVal), tostring(src)))
    end

    -- 4. Dump CooldownViewerSettings / catalog summary without invoking GetDataProvider (taint-safe)
    local settings = CooldownViewerSettings
    local liveSet, hasLive = CollectLiveViewerCooldownIDs()
    local liveCount = 0
    for _ in pairs(liveSet) do liveCount = liveCount + 1 end
    local catalog = NS.GetAllCatalogAuras()
    local hiddenCount = 0
    for _, e in ipairs(catalog) do
        if not e.isTracked then
            hiddenCount = hiddenCount + 1
        end
    end
    NS.Print(string.format("[冷却设置诊断] SettingsLoaded=%s | 实时框体项=%d(hasLive=%s) | 光环库总数=%d(未追踪=%d) | 需重载=%s",
        tostring(settings ~= nil), liveCount, tostring(hasLive), #catalog, hiddenCount, tostring(NS.cdmSyncNeedsReload == true)))
end

-- Event driver + lightweight combat/target polling safety net
local eventFrame = CreateFrame("Frame")
local elapsedAccum = 0

eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("PLAYER_ALIVE")
eventFrame:RegisterEvent("PLAYER_DEAD")
eventFrame:RegisterEvent("PLAYER_UNGHOST")
eventFrame:RegisterEvent("UNIT_AURA")
eventFrame:RegisterEvent("UNIT_HEALTH")
eventFrame:RegisterEvent("SPELLS_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_CONTROL_GAINED")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_CONTROL_LOST")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_SPECIALIZATION_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "ACTIVE_TALENT_GROUP_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_TALENT_UPDATE")
pcall(eventFrame.RegisterEvent, eventFrame, "TRAIT_CONFIG_UPDATED")
pcall(eventFrame.RegisterEvent, eventFrame, "COOLDOWN_VIEWER_DATA_LOADED")
pcall(eventFrame.RegisterEvent, eventFrame, "COOLDOWN_VIEWER_TABLE_HOTFIXED")
pcall(eventFrame.RegisterEvent, eventFrame, "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED")

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            InitDB()
            if NS.InitUI then
                NS.InitUI()
            end
            NS.HookCooldownViewers()
            NS.RebuildTrackedEntries()
            NS.ApplyNativeCDMVisibility()
        elseif arg1 == "Blizzard_CooldownViewer" then
            NS.HookCooldownViewers()
            NS.RebuildTrackedEntries()
            NS.ApplyNativeCDMVisibility()
        end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "SPELLS_CHANGED"
        or event == "PLAYER_SPECIALIZATION_CHANGED"
        or event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED"
        or event == "ACTIVE_TALENT_GROUP_CHANGED"
        or event == "PLAYER_TALENT_UPDATE"
        or event == "TRAIT_CONFIG_UPDATED"
        or event == "COOLDOWN_VIEWER_DATA_LOADED"
        or event == "COOLDOWN_VIEWER_TABLE_HOTFIXED"
        or event == "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" then
        NS.HookCooldownViewers()
        NS.RebuildTrackedEntries()
        NS.ApplyNativeCDMVisibility()
        -- Retry shortly after login or talent change in case Blizzard_CooldownViewer updates lazily
        if (event == "PLAYER_ENTERING_WORLD"
            or event == "PLAYER_SPECIALIZATION_CHANGED"
            or event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED"
            or event == "ACTIVE_TALENT_GROUP_CHANGED")
            and C_Timer and C_Timer.After then
            local delay = (event == "PLAYER_ENTERING_WORLD") and 1.0 or 0.4
            C_Timer.After(delay, function()
                NS.HookCooldownViewers()
                NS.RebuildTrackedEntries()
                NS.ApplyNativeCDMVisibility()
            end)
        end
    elseif event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED"
        or event == "PLAYER_ALIVE" or event == "PLAYER_DEAD" or event == "PLAYER_UNGHOST"
        or event == "PLAYER_CONTROL_GAINED" or event == "PLAYER_CONTROL_LOST" then
        NS.UpdateActiveStates()
    elseif event == "UNIT_AURA" or event == "UNIT_HEALTH" then
        if arg1 == "target" or arg1 == "player" then
            NS.UpdateActiveStates()
        end
    end
end)

-- Lightweight 0.15s safety ticker while a valid target or active self-buff watch needs evaluation
eventFrame:SetScript("OnUpdate", function(self, elapsed)
    local shouldTick = NS.ShouldCheckTarget() or (NS.ShouldCheckSelfBuffs() and #NS.trackedSelfBuffs > 0)
    if not shouldTick then
        elapsedAccum = 0
        return
    end
    elapsedAccum = elapsedAccum + elapsed
    if elapsedAccum >= 0.15 then
        elapsedAccum = 0
        NS.UpdateActiveStates()
    end
end)

-- Slash commands: /faw (compatible with /fmd)
SLASH_FOREVERAURAWATCH1 = "/faw"
SLASH_FOREVERAURAWATCH2 = "/fmd"
SlashCmdList["FOREVERAURAWATCH"] = function(msg)
    msg = (msg or ""):match("^%s*(.-)%s*$")
    local cmd, rest = msg:match("^(%S+)%s*(.-)$")
    cmd = (cmd or ""):lower()
    rest = rest or ""

    if cmd == "" or cmd == "config" or cmd == "ui" or cmd == "options" then
        if NS.ToggleConfigWindow then
            NS.ToggleConfigWindow()
        else
            NS.Print("配置界面未加载，请输入 /faw help 查看命令。")
        end
        return
    end

    if cmd == "help" then
        NS.Print("命令列表（/faw 与 /fmd 均可使用）:")
        NS.Print("  /faw - 打开/关闭可视化配置弹窗")
        NS.Print("  /faw sync - 将当前监控列表一键同步到暴雪冷却管理器")
        NS.Print("  /faw diag - 打印冷却管理器与光环状态完整诊断")
        NS.Print("  /faw preview - 预览 6 秒发光图标效果")
        NS.Print("  /faw unlock / lock - 解锁/锁定拖动位置")
        NS.Print("  /faw list - 查看目标减益与自身增益监控列表")
        NS.Print("  /faw add <技能名或ID> - 添加监控目标减益（自动同步到冷却设置）")
        NS.Print("  /faw remove <技能名或ID> - 移除目标减益")
        NS.Print("  /faw addbuff [missing|present] <技能名或ID> - 添加自身增益提醒（默认缺少时，可加 present/存在）")
        NS.Print("  /faw addpresent <技能名或ID> - 添加自身增益“存在时提醒”（如 /faw addpresent 暗影冥思）")
        NS.Print("  /faw removebuff <技能名或ID> - 移除自身增益提醒")
        NS.Print("  /faw buffcombat <技能名或ID> [always|combat|nocombat] - 设置单个自身增益展示时机（都显示/仅战斗中/仅非战斗）")
        NS.Print("  /faw talent <技能名或ID> [all|current] - 切换规则生效天赋（全天赋/仅当前天赋）")
        NS.Print("  /faw selfbuff - 开启/关闭自身增益提醒")
        NS.Print("  /faw mode list|auto - 切换模式（list=按勾选列表，auto=自动追踪CDM全部目标减益）")
        NS.Print("  /faw combat - 切换“目标减益仅战斗中提醒”")
        NS.Print("  /faw hidecdm - 切换隐藏/显示暴雪原生CDM增益框体（仅透明，不影响数据）")
        NS.Print("  /faw size 或 /faw buffsize <像素> - 调整减益栏或增益栏图标尺寸")
        NS.Print("  /faw minimap - 显示/隐藏小地图快捷按钮")
        NS.Print("  /faw toggle - 总开关")
        return
    end

    if cmd == "sync" then
        NS.SyncWatchListToCDM(false)
    elseif cmd == "diag" or cmd == "status" then
        NS.HookCooldownViewers()
        NS.RebuildTrackedEntries()
        NS.PrintDiagnostics()
    elseif cmd == "preview" then
        if NS.StartPreview then
            NS.StartPreview(6)
        end
    elseif cmd == "unlock" then
        NS.db.locked, NS.db.buffBar.locked = false, false
        if NS.UpdateLockState then
            NS.UpdateLockState()
        end
        if NS.RefreshConfigWindow then
            NS.RefreshConfigWindow()
        end
        NS.Print("已解锁，按住图标区域拖动调整位置；完成后输入 /faw lock 锁定。")
    elseif cmd == "lock" then
        NS.db.locked, NS.db.buffBar.locked = true, true
        if NS.UpdateLockState then
            NS.UpdateLockState()
        end
        if NS.RefreshConfigWindow then
            NS.RefreshConfigWindow()
        end
        NS.Print("已锁定位置。")
    elseif cmd == "list" then
        NS.RebuildTrackedEntries()
        local activeTalent = NS.GetActiveTalentInfo()
        NS.Print("当前天赋: " .. tostring(activeTalent.label) .. " (" .. tostring(activeTalent.key) .. ")")
        local watchDesc = {}
        for _, raw in ipairs(NS.db.watchList or {}) do
            local key, talent = ExtractWatchSpec(raw)
            if key ~= "" then
                table.insert(watchDesc, key .. "[" .. NS.GetTalentLabel(talent) .. "]")
            end
        end
        NS.Print("目标减益模式: " .. tostring(NS.db.mode) .. " | 配置列表: " .. (#watchDesc > 0 and table.concat(watchDesc, "、") or "(空)"))
        if #NS.trackedEntries == 0 then
            NS.Print("  当前天赋未匹配到任何官方CDM目标减益。输入 /faw 打开设置界面勾选技能并同步，或输入 /faw sync。")
        else
            for i, e in ipairs(NS.trackedEntries) do
                NS.Print(string.format("  %d. %s (spellID=%s, cat=%s)", i, e.name, tostring(e.spellID), e.category))
            end
        end
        NS.Print("自身增益监控（当前天赋生效 " .. #NS.trackedSelfBuffs .. " / 共 " .. #(NS.db.selfBuffList or {}) .. " 项）:")
        if #(NS.db.selfBuffList or {}) == 0 then
            NS.Print("  (空)")
        else
            for i, raw in ipairs(NS.db.selfBuffList) do
                local key, trig, talent, combatMode = ExtractBuffSpec(raw)
                local trigLabel = (trig == "present") and "存在时提醒" or "缺少时提醒"
                local combatLabel = GetCombatModeLabel(combatMode)
                local stateTag = NS.IsTalentMatched(talent) and "生效" or "非当前天赋"
                NS.Print(string.format("  %d. %s [%s / %s / %s · %s]", i, key, trigLabel, combatLabel, NS.GetTalentLabel(talent), stateTag))
            end
        end
    elseif cmd == "talent" then
        local first, second = rest:match("^(%S+)%s*(.-)$")
        local spellKey = (first or ""):match("^%s*(.-)%s*$")
        local modeArg = (second or ""):match("^%s*(.-)%s*$"):lower()
        if spellKey == "" then
            local activeTalent = NS.GetActiveTalentInfo()
            NS.Print("当前天赋: " .. tostring(activeTalent.label) .. " (" .. tostring(activeTalent.key) .. ")")
            NS.Print("用法: /faw talent <技能名或ID> [all|current]（省略后缀则循环切换）")
            return
        end
        local targetTalent = nil
        if modeArg == "all" or modeArg == "全天赋" then
            targetTalent = "all"
        elseif modeArg == "current" or modeArg == "cur" or modeArg == "当前" then
            targetTalent = NS.GetActiveTalentInfo().key
        end
        local updated, finalKey
        if targetTalent then
            updated, finalKey = NS.SetSelfBuffTalent(spellKey, targetTalent)
            if not updated then
                updated, finalKey = NS.SetWatchSpellTalent(spellKey, targetTalent)
            end
        else
            updated, finalKey = NS.CycleSelfBuffTalent(spellKey)
            if not updated then
                updated, finalKey = NS.CycleWatchSpellTalent(spellKey)
            end
        end
        if updated then
            NS.Print("已将「" .. spellKey .. "」生效天赋设为: " .. NS.GetTalentLabel(finalKey))
        else
            NS.Print("未在目标减益或自身增益列表中找到: " .. spellKey)
        end
    elseif cmd == "add" then
        if rest == "" then
            NS.Print("用法: /faw add <技能名或SpellID>，例如: /faw add 腐蚀术")
            return
        end
        local added, sync = NS.AddWatchSpell(rest)
        if added then
            if sync then NS.Print(sync.message) end
            NS.Print("已添加: " .. rest .. "（当前已匹配 " .. #NS.trackedEntries .. " 项）")
        else
            NS.Print("列表中已存在: " .. rest)
        end
    elseif cmd == "remove" or cmd == "del" then
        if rest == "" then
            NS.Print("用法: /faw remove <技能名或SpellID>")
            return
        end
        if NS.RemoveWatchSpell(rest) then
            NS.Print("已移除: " .. rest)
        else
            NS.Print("未在列表中找到: " .. rest)
        end
    elseif cmd == "addbuff" or cmd == "addpresent" then
        local trigger = (cmd == "addpresent") and "present" or "missing"
        local targetSpell = rest
        if cmd == "addbuff" then
            local first, tail = rest:match("^(%S+)%s+(.+)$")
            if first and tail then
                local fl = first:lower()
                if fl == "present" or first == "存在" or first == "存在时" then
                    trigger = "present"
                    targetSpell = tail
                elseif fl == "missing" or first == "缺少" or first == "缺少时" then
                    trigger = "missing"
                    targetSpell = tail
                end
            end
        end
        targetSpell = (targetSpell or ""):match("^%s*(.-)%s*$")
        if targetSpell == "" then
            if cmd == "addpresent" then
                NS.Print("用法: /faw addpresent <技能名或SpellID>，例如: /faw addpresent 暗影冥思")
            else
                NS.Print("用法: /faw addbuff [missing|present] <技能名或SpellID>，例如: /faw addbuff 魔甲术")
            end
            return
        end
        if NS.AddSelfBuff(targetSpell, false, trigger) then
            local trigLabel = (trigger == "present") and "存在时" or "缺少时"
            NS.Print("已添加自身增益提醒（" .. trigLabel .. "）: " .. targetSpell)
        else
            NS.Print("自身增益列表中已存在: " .. targetSpell)
        end
    elseif cmd == "removebuff" or cmd == "delbuff" then
        if rest == "" then
            NS.Print("用法: /faw removebuff <技能名或SpellID>")
            return
        end
        if NS.RemoveSelfBuff(rest) then
            NS.Print("已移除自身增益: " .. rest)
        else
            NS.Print("未在自身增益列表中找到: " .. rest)
        end
    elseif cmd == "buffcombat" then
        local first, second = rest:match("^(%S+)%s*(.-)$")
        local spellKey = (first or ""):match("^%s*(.-)%s*$")
        local modeArg = (second or ""):match("^%s*(.-)%s*$"):lower()
        if spellKey == "" then
            NS.Print("用法: /faw buffcombat <技能名或ID> [always|combat|nocombat]（省略后缀则循环切换：都显示 → 仅战斗中 → 仅非战斗）")
            return
        end
        local updated, finalMode
        if modeArg == "always" or modeArg == "all" or modeArg == "both" or modeArg == "on" or modeArg == "show" or modeArg == "都显示" or modeArg == "全部" then
            updated, finalMode = NS.SetSelfBuffCombatMode(spellKey, "always")
        elseif modeArg == "combat" or modeArg == "in" or modeArg == "战斗" or modeArg == "仅战斗中" or modeArg == "战斗中" then
            updated, finalMode = NS.SetSelfBuffCombatMode(spellKey, "combat")
        elseif modeArg == "nocombat" or modeArg == "out" or modeArg == "off" or modeArg == "hide" or modeArg == "非战斗" or modeArg == "仅非战斗" or modeArg == "脱战" then
            updated, finalMode = NS.SetSelfBuffCombatMode(spellKey, "nocombat")
        else
            updated, finalMode = NS.CycleSelfBuffCombatMode(spellKey)
        end
        if updated then
            NS.Print("已将「" .. spellKey .. "」设为：" .. GetCombatModeLabel(finalMode))
        else
            NS.Print("未在自身增益列表中找到: " .. spellKey)
        end
    elseif cmd == "selfbuff" then
        NS.db.enableSelfBuffs = not (NS.db.enableSelfBuffs ~= false)
        NS.UpdateActiveStates()
        if NS.RefreshConfigWindow then
            NS.RefreshConfigWindow()
        end
        NS.Print("自身增益提醒: " .. (NS.db.enableSelfBuffs and "开启" or "关闭"))
    elseif cmd == "mode" then
        if rest == "auto" or rest == "list" then
            NS.db.mode = rest
            NS.RebuildTrackedEntries()
            NS.ApplyNativeCDMVisibility()
            NS.Print("模式已切换为: " .. rest .. "（匹配 " .. #NS.trackedEntries .. " 项）")
        else
            NS.Print("用法: /faw mode list 或 /faw mode auto")
        end
    elseif cmd == "combat" then
        NS.db.onlyInCombat = not NS.db.onlyInCombat
        NS.UpdateActiveStates()
        if NS.RefreshConfigWindow then
            NS.RefreshConfigWindow()
        end
        NS.Print("目标减益仅战斗中提醒: " .. (NS.db.onlyInCombat and "开启" or "关闭（选中可攻击目标即提醒）"))
    elseif cmd == "hidecdm" then
        NS.db.hideNativeCDM = not NS.db.hideNativeCDM
        NS.ApplyNativeCDMVisibility()
        if NS.RefreshConfigWindow then
            NS.RefreshConfigWindow()
        end
        NS.Print("隐藏暴雪原生CDM增益框体: " .. (NS.db.hideNativeCDM and "开启" or "关闭"))
    elseif cmd == "size" or cmd == "buffsize" then
        local sz = tonumber(rest)
        if not sz or sz < 24 or sz > 128 then
            NS.Print("用法: /faw " .. cmd .. " <24-128>，例如 /faw size 52")
            return
        end
        local layout = cmd == "buffsize" and NS.db.buffBar or NS.db
        layout.iconSize = math.floor(sz)
        NS.UpdateActiveStates()
        if NS.RefreshConfigWindow then
            NS.RefreshConfigWindow()
        end
        NS.Print((cmd == "buffsize" and "自身增益" or "目标减益") .. "图标尺寸已设为 " .. layout.iconSize)
    elseif cmd == "minimap" then
        NS.db.showMinimapButton = not NS.db.showMinimapButton
        if NS.UpdateMinimapButtonVisibility then
            NS.UpdateMinimapButtonVisibility()
        end
        if NS.RefreshConfigWindow then
            NS.RefreshConfigWindow()
        end
        NS.Print("小地图快捷按钮: " .. (NS.db.showMinimapButton and "显示" or "隐藏"))
    elseif cmd == "toggle" then
        NS.db.enabled = not NS.db.enabled
        NS.ApplyNativeCDMVisibility()
        NS.UpdateActiveStates()
        if NS.RefreshConfigWindow then
            NS.RefreshConfigWindow()
        end
        NS.Print("插件已" .. (NS.db.enabled and "开启" or "关闭"))
    elseif cmd == "debug" then
        NS.db.debug = not NS.db.debug
        NS.Print("调试日志: " .. (NS.db.debug and "开启" or "关闭"))
    else
        NS.Print("未知命令，输入 /faw 打开设置弹窗，或 /faw help 查看全部命令。")
    end
end
