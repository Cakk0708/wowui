-- Offline unit tests for ForeverAddonSets
-- Run with: lua projects/ForeverAddonSets/tests/engine.lua

local function assertEq(actual, expected, label)
    if actual ~= expected then
        error(string.format("[FAIL] %s\n  expected: %s\n  actual:   %s",
            tostring(label), tostring(expected), tostring(actual)), 2)
    end
end

local function assertTrue(cond, label)
    if not cond then
        error("[FAIL] " .. tostring(label), 2)
    end
end

local function assertFalse(cond, label)
    if cond then
        error("[FAIL] expected false: " .. tostring(label), 2)
    end
end

-- Determine addon root directory relative to this script
local scriptPath = (arg and arg[0]) or "projects/ForeverAddonSets/tests/engine.lua"
local addonDir = scriptPath:gsub("[/\\][^/\\]+[/\\][^/\\]+$", "")
if addonDir == scriptPath then
    addonDir = "."
end

---------------------------------------------------------------------------
-- Minimal WoW API & Frame Simulator (Interface 16001 / C_AddOns)
---------------------------------------------------------------------------
local mockAddons = {}
local mockEnableState = {} -- [charOrAll][addonName] = 0|1|2
local mockSaved = 0
local mockReloaded = 0
local mockInCombat = false
local mockInstanceType = "none"
local mockInstanceMapID = 0
local mockResting = false
local printed = {}
local registeredEvents = {}
local hookedFns = {}

local function ResetMockAddons()
    mockAddons = {
        { name = "ForeverAddonSets", title = "ForeverAddonSets - 插件方案管理", loaded = true, lod = false, deps = {}, group = nil },
        { name = "Addon1", title = "插件 1 (日常)", loaded = true, lod = false, deps = {}, group = nil },
        { name = "Addon2", title = "插件 2 (共享基础)", loaded = true, lod = false, deps = {}, group = nil },
        { name = "Addon3", title = "插件 3 (共享界面)", loaded = true, lod = false, deps = {}, group = nil },
        { name = "Addon4", title = "插件 4 (常驻背包)", loaded = true, lod = false, deps = {}, group = nil },
        { name = "Addon5", title = "插件 5 (伤害统计)", loaded = false, lod = false, deps = {}, group = nil },
        { name = "Addon6", title = "插件 6 (副本指南)", loaded = false, lod = false, deps = {}, group = nil },
        { name = "ZPerl", title = "Z-Perl 核心", loaded = true, lod = false, deps = {}, group = nil },
        { name = "ZPerl_RaidFrames", title = "Z-Perl 团队窗", loaded = false, lod = false, deps = { "ZPerl" }, group = "ZPerl" },
        { name = "ZPerl_Options", title = "Z-Perl 选项 (LoadOnDemand)", loaded = false, lod = true, deps = { "ZPerl" }, group = "ZPerl" },
        { name = "CycleA", title = "循环依赖 A", loaded = false, lod = false, deps = { "CycleB" }, group = nil },
        { name = "CycleB", title = "循环依赖 B", loaded = false, lod = false, deps = { "CycleA" }, group = nil },
    }
    mockEnableState = {
        ["Shu Fan"] = {
            ForeverAddonSets = 2,
            Addon1 = 2,
            Addon2 = 2,
            Addon3 = 2,
            Addon4 = 2,
            Addon5 = 0,
            Addon6 = 0,
            ZPerl = 2,
            ZPerl_RaidFrames = 0,
            ZPerl_Options = 2, -- enabled LoD addon (not loaded)
            CycleA = 0,
            CycleB = 0,
        },
        ALL = {},
    }
    mockSaved = 0
    mockReloaded = 0
end

local function FindMockAddon(indexOrName)
    if type(indexOrName) == "number" then
        return mockAddons[indexOrName]
    end
    local lower = tostring(indexOrName):lower()
    for i = 1, #mockAddons do
        if mockAddons[i].name:lower() == lower then
            return mockAddons[i]
        end
    end
    return nil
end

_G.Enum = {
    AddOnEnableState = { None = 0, Some = 1, All = 2 },
}

_G.C_AddOns = {
    GetNumAddOns = function() return #mockAddons end,
    GetAddOnInfo = function(indexOrName)
        local a = FindMockAddon(indexOrName)
        if not a then return nil end
        return a.name, a.title, "", true, nil, "INSECURE"
    end,
    GetAddOnMetadata = function(indexOrName, field)
        local a = FindMockAddon(indexOrName)
        if not a then return nil end
        if field == "Group" then return a.group end
        return nil
    end,
    IsAddOnLoaded = function(indexOrName)
        local a = FindMockAddon(indexOrName)
        return a and a.loaded or false, a and a.loaded or false
    end,
    IsAddOnLoadOnDemand = function(indexOrName)
        local a = FindMockAddon(indexOrName)
        return a and a.lod or false
    end,
    GetAddOnDependencies = function(indexOrName)
        local a = FindMockAddon(indexOrName)
        if not a or not a.deps then return end
        return unpack(a.deps)
    end,
    -- Modern order: (nameOrIndex, character)
    GetAddOnEnableState = function(indexOrName, character)
        local a = FindMockAddon(indexOrName)
        if not a then return 0 end
        local key = character or "ALL"
        local bucket = mockEnableState[key]
        return (bucket and bucket[a.name]) or 0
    end,
    EnableAddOn = function(indexOrName, character)
        local a = FindMockAddon(indexOrName)
        if not a then return end
        local key = character or "ALL"
        mockEnableState[key] = mockEnableState[key] or {}
        mockEnableState[key][a.name] = 2
    end,
    DisableAddOn = function(indexOrName, character)
        local a = FindMockAddon(indexOrName)
        if not a then return end
        local key = character or "ALL"
        mockEnableState[key] = mockEnableState[key] or {}
        mockEnableState[key][a.name] = 0
    end,
    SaveAddOns = function() mockSaved = mockSaved + 1 end,
    ResetAddOns = function() end,
    LoadAddOn = function() return true end,
}

_G.C_UI = {
    Reload = function() mockReloaded = mockReloaded + 1 end,
}

_G.C_Timer = {
    After = function(_, fn) fn() end,
}

_G.UnitName = function() return "Shu Fan" end
_G.UnitGUID = function() return "Player-0001-00000001" end
_G.InCombatLockdown = function() return mockInCombat end
_G.GetInstanceInfo = function() return "测试区域", mockInstanceType, 1, "普通", 5, false, false, mockInstanceMapID end
_G.IsResting = function() return mockResting end
_G.IsShiftKeyDown = function() return false end
_G.UISpecialFrames = {}
_G.SlashCmdList = {}
_G.DEFAULT_CHAT_FRAME = {
    AddMessage = function(_, msg) printed[#printed + 1] = msg end,
}

_G.hooksecurefunc = function(tbl, key, fn)
    if type(tbl) == "string" then
        fn = key
        key = tbl
        tbl = _G
    end
    local orig = tbl[key]
    assertTrue(type(orig) == "function", "hooksecurefunc expects function: " .. tostring(key))
    tbl[key] = function(...)
        local a, b, c = orig(...)
        fn(...)
        return a, b, c
    end
    hookedFns[#hookedFns + 1] = key
end

local function MakeMockFrame(frameType, name, parent)
    local f = {
        _type = frameType,
        _name = name,
        _parent = parent,
        _shown = true,
        _scripts = {},
        _hooks = {},
        _text = "",
        _checked = false,
        _enabled = true,
        _level = 1,
        _width = 300,
        _height = 480,
    }
    if name then
        _G[name] = f
    end
    function f:SetSize(w, h) self._width = w; self._height = h end
    function f:SetWidth(w) self._width = w end
    function f:SetHeight(h) self._height = h end
    function f:GetWidth() return self._width end
    function f:GetHeight() return self._height end
    function f:SetPoint(...) self._point = { ... } end
    function f:GetPoint() return "TOP", nil, "TOP", 0, -110 end
    function f:ClearAllPoints() end
    function f:SetAllPoints() end
    function f:SetFrameStrata() end
    function f:SetFrameLevel(l) self._level = l end
    function f:GetFrameLevel() return self._level end
    function f:SetClampedToScreen() end
    function f:SetMovable() end
    function f:EnableMouse() end
    function f:RegisterForDrag() end
    function f:RegisterForClicks() end
    function f:SetBackdrop() end
    function f:SetBackdropColor() end
    function f:SetBackdropBorderColor() end
    function f:SetHighlightTexture() end
    function f:SetNormalTexture() end
    function f:SetTexture() end
    function f:SetTexCoord() end
    function f:SetColorTexture() end
    function f:SetVertexColor() end
    function f:SetAlpha() end
    function f:SetBlendMode() end
    function f:AddMaskTexture() end
    function f:SetJustifyH() end
    function f:SetWordWrap() end
    function f:SetAutoFocus() end
    function f:SetMaxLetters() end
    function f:SetFocus() end
    function f:ClearFocus() end
    function f:HighlightText() end
    function f:SetScrollChild() end
    function f:StartMoving() end
    function f:StopMovingOrSizing() end
    function f:Raise() end
    function f:Show()
        self._shown = true
        if self._scripts.OnShow then self._scripts.OnShow(self) end
        for i = 1, #(self._hooks.OnShow or {}) do self._hooks.OnShow[i](self) end
    end
    function f:Hide()
        self._shown = false
        if self._scripts.OnHide then self._scripts.OnHide(self) end
        for i = 1, #(self._hooks.OnHide or {}) do self._hooks.OnHide[i](self) end
    end
    function f:SetShown(v) if v then self:Show() else self:Hide() end end
    function f:IsShown() return self._shown end
    function f:SetText(t) self._text = t or "" end
    function f:GetText() return self._text end
    function f:SetChecked(c) self._checked = c and true or false end
    function f:GetChecked() return self._checked end
    function f:SetEnabled(e) self._enabled = e and true or false end
    function f:GetCenter() return 100, 100 end
    function f:GetEffectiveScale() return 1 end
    function f:RegisterEvent(ev)
        registeredEvents[ev] = registeredEvents[ev] or {}
        registeredEvents[ev][#registeredEvents[ev] + 1] = self
    end
    function f:SetScript(nameScript, fn) self._scripts[nameScript] = fn end
    function f:HookScript(nameScript, fn)
        self._hooks[nameScript] = self._hooks[nameScript] or {}
        self._hooks[nameScript][#self._hooks[nameScript] + 1] = fn
    end
    function f:CreateTexture() return MakeMockFrame("Texture", nil, self) end
    function f:CreateMaskTexture() return MakeMockFrame("MaskTexture", nil, self) end
    function f:CreateFontString() return MakeMockFrame("FontString", nil, self) end
    return f
end

_G.CreateFrame = function(frameType, name, parent)
    return MakeMockFrame(frameType, name, parent)
end

_G.UIParent = MakeMockFrame("Frame", "UIParent")
_G.Minimap = MakeMockFrame("Frame", "Minimap")
_G.Minimap:SetSize(140, 140)
_G.GameTooltip = {
    lines = {},
    SetOwner = function(self) self.lines = {} end,
    AddLine = function(self, txt) self.lines[#self.lines + 1] = txt end,
    Show = function() end,
    Hide = function() end,
}

-- Mock Blizzard AddonList with ScrollBox & TreeNode rows
local mockRows = {}
_G.AddonList = MakeMockFrame("Frame", "AddonList", _G.UIParent)
_G.AddonList._shown = false
_G.AddonList.selectedCharacter = "Shu Fan"
_G.AddonList.ScrollBox = {
    ForEachFrame = function(_, fn)
        for i = 1, #mockRows do
            fn(mockRows[i])
        end
    end,
    RegisterCallback = function() end,
}
_G.AddonList_Update = function() end
_G.AddonList_HasAnyChanged = function() return false end
_G.ShowUIPanel = function(f) f:Show() end
_G.HideUIPanel = function(f) f:Hide() end

---------------------------------------------------------------------------
-- Load Addon Files in TOC Order
---------------------------------------------------------------------------
local NS = {}
local tocFiles = {
    "AddonAPI.lua",
    "ProfileEngine.lua",
    "Core.lua",
    "SetEditor.lua",
    "SidePanel.lua",
    "SceneWatcher.lua",
    "SceneBanner.lua",
    "Minimap.lua",
}

for i = 1, #tocFiles do
    local path = addonDir .. "/" .. tocFiles[i]
    local chunk, err = loadfile(path)
    if not chunk then
        error("Failed to load " .. path .. ": " .. tostring(err))
    end
    chunk("ForeverAddonSets", NS)
end

local function FireEvent(ev, ...)
    local listeners = registeredEvents[ev] or {}
    for i = 1, #listeners do
        if listeners[i]._scripts.OnEvent then
            listeners[i]._scripts.OnEvent(listeners[i], ev, ...)
        end
    end
end

---------------------------------------------------------------------------
-- Test Cases
---------------------------------------------------------------------------
local passed = 0
local function RunTest(name, fn)
    ResetMockAddons()
    _G.ForeverAddonSetsDB = nil
    _G.ForeverAddonSetsCharDB = nil
    mockInCombat = false
    mockInstanceType = "none"
    mockInstanceMapID = 0
    mockResting = false
    printed = {}

    NS.InitDB()
    fn()
    passed = passed + 1
    print("[PASS] " .. name)
end

RunTest("1. Overlapping sets {1,2,3} <-> {2,3,5,6} + Core & User Protection", function()
    -- Pin Addon4 as always-on protected
    local okProt = NS.Engine.SetProtected(NS.db, "Addon4", true)
    assertTrue(okProt, "set user protected")
    -- Core self-protection cannot be disabled
    local okCore = NS.Engine.SetProtected(NS.db, "ForeverAddonSets", false)
    assertFalse(okCore, "cannot unprotect self")

    local setA = NS.Engine.CreateSet(NS.db, "日常组合", { Addon1 = true, Addon2 = true, Addon3 = true }, "profile")
    local setB = NS.Engine.CreateSet(NS.db, "副本组合", { Addon2 = true, Addon3 = true, Addon5 = true, Addon6 = true }, "profile")
    assertTrue(setA ~= nil and setB ~= nil, "created overlapping sets")

    -- Switch to Set B
    local catalog = NS.AddonAPI.BuildCatalog("Shu Fan")
    local planB = NS.Engine.ComputePlan(setB, "switch", catalog, NS.db)
    assertEq(planB.enableCount, 2, "enables Addon5 and Addon6")
    -- Disables Addon1, ZPerl, ZPerl_Options (Addon4 & ForeverAddonSets kept by protection!)
    assertEq(planB.disableCount, 3, "disables Addon1, ZPerl, ZPerl_Options only")
    NS.Engine.ApplyPlan(planB, "Shu Fan", catalog, NS.charDB, setB.id, { save = true })

    assertEq(NS.AddonAPI.GetAddOnEnableState("Addon1", "Shu Fan"), 0, "Addon1 disabled")
    assertEq(NS.AddonAPI.GetAddOnEnableState("Addon2", "Shu Fan"), 2, "Addon2 kept enabled")
    assertEq(NS.AddonAPI.GetAddOnEnableState("Addon3", "Shu Fan"), 2, "Addon3 kept enabled")
    assertEq(NS.AddonAPI.GetAddOnEnableState("Addon4", "Shu Fan"), 2, "Addon4 kept by user protection")
    assertEq(NS.AddonAPI.GetAddOnEnableState("ForeverAddonSets", "Shu Fan"), 2, "self kept by core protection")
    assertEq(NS.AddonAPI.GetAddOnEnableState("Addon5", "Shu Fan"), 2, "Addon5 enabled")
    assertEq(NS.AddonAPI.GetAddOnEnableState("Addon6", "Shu Fan"), 2, "Addon6 enabled")
    assertEq(mockSaved, 1, "SaveAddOns called")

    -- Re-check match status
    local catAfter = NS.AddonAPI.BuildCatalog("Shu Fan")
    local matched = NS.Engine.FindMatchingSet(NS.db, catAfter)
    assertEq(matched and matched.id, setB.id, "Set B matches after switch")
end)

RunTest("2. Overlay pack +add and -sub preserve unrelated addons & protection", function()
    NS.Engine.SetProtected(NS.db, "Addon4", true)
    local pack = NS.Engine.CreateSet(NS.db, "副本套件", { Addon5 = true, Addon6 = true, Addon4 = true }, "pack")

    local cat1 = NS.AddonAPI.BuildCatalog("Shu Fan")
    local addPlan = NS.Engine.ComputePlan(pack, "add", cat1, NS.db)
    assertEq(addPlan.enableCount, 2, "overlay +add enables Addon5 & Addon6")
    assertEq(addPlan.disableCount, 0, "overlay +add disables nothing")
    NS.Engine.ApplyPlan(addPlan, "Shu Fan", cat1, NS.charDB, pack.id)
    assertEq(NS.AddonAPI.GetAddOnEnableState("Addon1", "Shu Fan"), 2, "Addon1 preserved")
    assertEq(NS.AddonAPI.GetAddOnEnableState("Addon5", "Shu Fan"), 2, "Addon5 enabled")

    local cat2 = NS.AddonAPI.BuildCatalog("Shu Fan")
    local subPlan = NS.Engine.ComputePlan(pack, "sub", cat2, NS.db)
    assertEq(subPlan.enableCount, 0, "overlay -sub enables nothing")
    assertEq(subPlan.disableCount, 2, "overlay -sub disables Addon5 & Addon6 but NOT protected Addon4")
    NS.Engine.ApplyPlan(subPlan, "Shu Fan", cat2, NS.charDB, pack.id)
    assertEq(NS.AddonAPI.GetAddOnEnableState("Addon4", "Shu Fan"), 2, "protected Addon4 stays enabled on -sub")
    assertEq(NS.AddonAPI.GetAddOnEnableState("Addon5", "Shu Fan"), 0, "Addon5 disabled on -sub")
end)

RunTest("3. Recursive dependencies, cycle safety, and LoadOnDemand preservation", function()
    -- Capture includes enabled LoD addon (ZPerl_Options) even though loaded=false
    local cat = NS.AddonAPI.BuildCatalog("Shu Fan")
    local snap = NS.Engine.CaptureEnabledMap(cat)
    assertTrue(snap["ZPerl_Options"] == true, "LoD enabled addon preserved in snapshot")
    local willLoad, willUnload = NS.Engine.ComputeLoadedVsDraftDiff(cat)
    assertEq(willLoad, 0, "LoD enabled addon does not count as pending load")
    assertEq(willUnload, 0, "no pending unload initially")

    -- Set referencing only child ZPerl_RaidFrames auto-resolves ZPerl parent
    local raidSet = NS.Engine.CreateSet(NS.db, "团本框体", { ZPerl_RaidFrames = true }, "profile")
    NS.AddonAPI.DisableAddOn("ZPerl", "Shu Fan")
    local cat2 = NS.AddonAPI.BuildCatalog("Shu Fan")
    local plan = NS.Engine.ComputePlan(raidSet, "switch", cat2, NS.db)
    assertTrue(plan.target["ZPerl"] == true, "parent ZPerl auto-resolved via dependency")
    assertEq(#plan.depAdditions, 1, "depAdditions tracks auto-added ZPerl")

    -- Circular dependency (CycleA <-> CycleB) terminates cleanly
    local cycSet = NS.Engine.CreateSet(NS.db, "循环测试", { CycleA = true }, "pack")
    local cycPlan = NS.Engine.ComputePlan(cycSet, "add", cat2, NS.db)
    assertTrue(cycPlan.target["CycleA"] and cycPlan.target["CycleB"], "cycle resolved without infinite loop")
end)

RunTest("4. Missing addons tolerance, cleanup, CRUD & undo restore", function()
    local setObj = NS.Engine.CreateSet(NS.db, "旧方案", { Addon1 = true, RemovedOldAddon = true }, "profile")
    local cat = NS.AddonAPI.BuildCatalog("Shu Fan")
    local plan = NS.Engine.ComputePlan(setObj, "switch", cat, NS.db)
    assertEq(plan.missingCount, 1, "reports 1 missing addon")
    assertEq(plan.missing[1], "RemovedOldAddon", "missing name recorded")

    -- Apply switch and verify Undo restores original snapshot
    NS.Engine.ApplyPlan(plan, "Shu Fan", cat, NS.charDB, setObj.id)
    assertEq(NS.AddonAPI.GetAddOnEnableState("Addon2", "Shu Fan"), 0, "Addon2 disabled by 旧方案")

    local catAfter = NS.AddonAPI.BuildCatalog("Shu Fan")
    local undoPlan = NS.Engine.ComputeUndoPlan(NS.charDB, catAfter, NS.db)
    assertTrue(undoPlan ~= nil and undoPlan.changeCount > 0, "undo plan computed")
    NS.Engine.ApplyPlan(undoPlan, "Shu Fan", catAfter, NS.charDB, nil, { skipUndoSnapshot = true })
    assertEq(NS.AddonAPI.GetAddOnEnableState("Addon2", "Shu Fan"), 2, "Addon2 restored by undo")

    -- Cleanup missing
    local removed = NS.Engine.CleanMissingFromSet(NS.db, setObj.id, cat)
    assertEq(removed, 1, "cleaned 1 missing addon")

    -- Scene binding cleanup when deleting set
    NS.SetSceneRule("party", setObj.id, "switch")
    assertTrue(NS.GetSceneRule("party") ~= nil, "scene rule bound")
    NS.Engine.DeleteSet(NS.db, NS.charDB, setObj.id)
    assertTrue(NS.GetSceneRule("party") == nil, "dangling scene rule cleaned on delete")
end)

RunTest("5. SceneWatcher detection, diff zero silence, ignore & combat defer", function()
    local dungeonSet = NS.Engine.CreateSet(NS.db, "副本方案", { Addon2 = true, Addon3 = true, Addon5 = true, Addon6 = true }, "profile")
    NS.SetSceneRule("party", dungeonSet.id, "switch")

    mockInstanceType = "party"
    mockInstanceMapID = 36
    NS.CheckSceneNow(false)
    assertTrue(_G.ForeverAddonSetsSceneBanner and _G.ForeverAddonSetsSceneBanner:IsShown(), "banner shown on dungeon diff > 0")

    -- Ignore suppresses repeated prompt in same instance
    NS.IgnoreCurrentScenePrompt()
    assertFalse(_G.ForeverAddonSetsSceneBanner:IsShown(), "banner hidden on ignore")
    NS.CheckSceneNow(false)
    assertFalse(_G.ForeverAddonSetsSceneBanner:IsShown(), "banner stays suppressed in same instance")

    -- Entering another instance triggers prompt again
    mockInstanceMapID = 43
    NS.CheckSceneNow(false)
    assertTrue(_G.ForeverAddonSetsSceneBanner:IsShown(), "banner shown in new instance")

    -- Combat blocks reload cleanly
    mockInCombat = true
    local okReload = NS.ApplySetAction(dungeonSet, "switch", { reload = true, save = true, forcePlayerScope = true })
    assertFalse(okReload, "reload blocked in combat")
    assertEq(mockReloaded, 0, "ReloadUI not called during combat")
end)

RunTest("6. Native AddonList row pin overlay keeps zero taint on Blizzard row frames", function()
    local rowFrame = MakeMockFrame("Frame", nil, _G.AddonList)
    local initialKeys = {}
    for k in pairs(rowFrame) do
        initialKeys[k] = true
    end
    rowFrame.GetElementData = function()
        return {
            GetData = function()
                return { addonIndex = 2 } -- Addon1
            end,
        }
    end
    initialKeys.GetElementData = true
    mockRows = { rowFrame }

    FireEvent("ADDON_LOADED", "ForeverAddonSets")
    FireEvent("PLAYER_LOGIN")
    _G.AddonList:Show()
    NS.RefreshNativeRowPins()

    -- Verify NO custom fields were added to Blizzard's rowFrame!
    for k in pairs(rowFrame) do
        assertTrue(initialKeys[k] == true, "Blizzard rowFrame must not be mutated with field: " .. tostring(k))
    end
end)

print(string.format("\nAll %d ForeverAddonSets unit tests passed!", passed))
