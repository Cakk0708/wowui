-- Run from the repository root with: lua ForeverSupply/tests/supplies.lua
-- Simulates WoW: Forever (Interface 16001) APIs: preset slots (Mage / Warlock), class-independent custom
-- slots, character macro sync, config dialog widgets and the minimap button.

math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local function runScenario(classFile, playerLevel, testFn, opts)
    opts = opts or {}
    local bag, spells = {}, {}
    local frames, allFrames = {}, {}
    local combat = false
    local pendingItem = nil
    local pendingSpellSubtext = {}
    local requestedItems, requestedSpells = {}, {}
    local itemCooldowns = {}
    local secretTag = {}
    local prints = {}
    local timers = {}
    local shiftDown = false
    local cursorX = 0

    local macros = {}
    local charMacroCount = 0
    local editMacroCalls = 0
    local pickedUpMacro = nil

    _G.MAX_ACCOUNT_MACROS = 120
    _G.MAX_CHARACTER_MACROS = 18
    _G.ForeverSupplyDB = opts.savedDB
    _G.SlashCmdList = {}
    _G.UISpecialFrames = {}
    _G.Settings = nil
    _G.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, msg) prints[#prints + 1] = msg end,
    }
    _G.GameTooltip = setmetatable({}, { __index = function() return function() end end })
    _G.UIParent = { _isUIParent = true }
    _G.UnitClass = function() return classFile, classFile end
    _G.UnitLevel = function() return playerLevel end
    _G.IsLoggedIn = function() return true end
    _G.InCombatLockdown = function() return combat end
    _G.IsShiftKeyDown = function() return shiftDown end
    _G.GetCursorPosition = function() return cursorX, 100 end
    _G.issecretvalue = function(v) return type(v) == "table" and v._secret == secretTag end
    _G.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }

    local function dispatch(event, ...)
        for _, f in ipairs(allFrames) do
            if f._events[event] and f._scripts.OnEvent then
                f._scripts.OnEvent(f, event, ...)
            end
        end
    end

    -- Macro API mocks ------------------------------------------------------
    _G.GetNumMacros = function() return 0, charMacroCount end
    _G.GetMacroIndexByName = function(name)
        for idx, m in pairs(macros) do
            if m.name == name then return idx end
        end
        return 0
    end
    _G.GetMacroInfo = function(idx)
        local m = macros[idx]
        if m then return m.name, m.icon, m.body end
    end
    _G.CreateMacro = function(name, icon, body, perCharacter)
        assert(not combat, "CreateMacro called during combat lockdown!")
        assert(perCharacter == true, "Expected per-character macro")
        assert(charMacroCount < _G.MAX_CHARACTER_MACROS, "Character macros full")
        charMacroCount = charMacroCount + 1
        local idx = _G.MAX_ACCOUNT_MACROS + charMacroCount
        macros[idx] = { name = name, icon = icon, body = body }
        dispatch("UPDATE_MACROS")
        return idx
    end
    _G.EditMacro = function(idx, name, icon, body)
        assert(not combat, "EditMacro called during combat lockdown!")
        local m = assert(macros[idx], "Invalid macro index")
        if name ~= nil then m.name = name end
        if icon ~= nil then m.icon = icon end
        if body ~= nil then m.body = body end
        editMacroCalls = editMacroCalls + 1
        dispatch("UPDATE_MACROS")
        return idx
    end
    _G.DeleteMacro = function(idx)
        assert(not combat, "DeleteMacro called during combat lockdown!")
        assert(macros[idx], "Invalid macro index")
        macros[idx] = nil
        charMacroCount = charMacroCount - 1
        dispatch("UPDATE_MACROS")
    end
    _G.PickupMacro = function(idx)
        assert(not combat, "PickupMacro called during combat lockdown!")
        pickedUpMacro = idx
    end

    -- Item / spell data mocks ---------------------------------------------
    local reqLevels = {
        [5349] = 5, [1113] = 15, [8076] = 55, [5350] = 5, [8079] = 55,
        [5512] = 10, [19004] = 10, [19005] = 10,
        [5511] = 22, [19006] = 22, [19007] = 22,
        [5509] = 34, [19008] = 34, [19009] = 34,
        [5510] = 46, [19010] = 46, [19011] = 46,
        [9421] = 58, [19012] = 58, [19013] = 58,
        [5232] = 18, [16892] = 30, [16893] = 40, [16895] = 50, [16896] = 60,
        [6265] = 0,
        -- generic consumables for custom slots
        [118] = 1, [929] = 1, [1710] = 20, [3827] = 30, [1180] = 1, [2455] = 1, [858] = 1,
    }
    local spellMeta = {
        [587]   = { "造食术", "等级 1" },
        [597]   = { "造食术", "等级 2" },
        [5504]  = { "造水术", "等级 1" },
        [11729] = { "制造治疗石", "强效" },
        [11730] = { "制造治疗石", "特效" },
        [20757] = { "制造灵魂石", "特效" },
        [2061]  = { "快速治疗", "" },
        [774]   = { "回春术", "" },
    }

    _G.C_Item = {
        GetItemCount = function(id) return bag[id] or 0 end,
        GetItemInfo = function(id)
            if pendingItem == id then return nil end
            return "Item#" .. tostring(id), nil, nil, nil, reqLevels[id] or 1
        end,
        GetItemInfoInstant = function(id) if reqLevels[id] then return id end end,
        GetItemIconByID = function(id) return id end,
        GetItemNameByID = function(id) return "Item#" .. tostring(id) end,
        RequestLoadItemDataByID = function(id) requestedItems[id] = true end,
    }
    _G.C_Spell = {
        GetSpellTexture = function(id) return id end,
        GetSpellName = function(id) return spellMeta[id] and spellMeta[id][1] or nil end,
        GetSpellSubtext = function(id)
            if pendingSpellSubtext[id] then return nil end
            return (spellMeta[id] and spellMeta[id][2]) or ""
        end,
        RequestLoadSpellData = function(id) requestedSpells[id] = true end,
        GetSpellCooldown = function() return { startTime = 0, duration = 0, isEnabled = true } end,
    }
    _G.C_SpellBook = { IsSpellKnown = function(id) return spells[id] == true end }
    _G.C_Container = {
        GetItemCooldown = function(id)
            local cd = itemCooldowns[id]
            if cd then return cd[1], cd[2], cd[3] end
            return 0, 0, 1
        end,
    }
    _G.IsPlayerSpell, _G.IsSpellKnown = nil, nil

    -- Frame mock ------------------------------------------------------------
    local function noop() end
    local METHOD_FALLBACK = {
        __index = function(_, key)
            if type(key) == "string" and key:match("^[A-Z]") then
                return noop -- any WoW widget method we don't model explicitly
            end
        end,
    }

    local function newRegion()
        local r = setmetatable({ _desaturated = false }, METHOD_FALLBACK)
        r.SetTexture = function(self, tex) self._tex = tex end
        r.SetDesaturated = function(self, flag) self._desaturated = flag end
        r.SetText = function(self, txt) self._text = txt end
        r.GetText = function(self) return self._text end
        r.SetShown = function(self, flag) self._shown = flag end
        return r
    end

    _G.CreateFrame = function(frameType, name, parent, template)
        local isProtected = (template == "SecureActionButtonTemplate")
        local f = setmetatable({
            _type = frameType, _name = name, _parent = parent, _template = template,
            _attrs = {}, _scripts = {}, _events = {}, _shown = true, _scale = 1.0,
            _checked = false, _value = nil,
        }, METHOD_FALLBACK)
        local function guard(self, what)
            assert(not (combat and (isProtected or self._name == "ForeverSupplyAnchor")),
                "Protected " .. what .. " called during combat")
        end
        function f.GetName(self) return self._name end
        function f.SetPoint(self) guard(self, "SetPoint") end
        function f.ClearAllPoints(self) guard(self, "ClearAllPoints") end
        function f.SetSize(self, w, h) guard(self, "SetSize"); self._w, self._h = w, h end
        function f.SetScale(self, s) guard(self, "SetScale"); self._scale = s end
        function f.GetPoint() return "CENTER", _G.UIParent, "CENTER", 0, -155 end
        function f.RegisterForClicks(self, ...) self._clicks = { ... } end
        function f.RegisterEvent(self, ev) self._events[ev] = true end
        function f.UnregisterEvent(self, ev) self._events[ev] = nil end
        function f.SetCooldown(self, s, d) self._cooldown = { s, d } end
        function f.Clear(self) self._cooldown = nil end
        function f.Show(self)
            guard(self, "Show")
            local was = self._shown
            self._shown = true
            if not was and self._scripts.OnShow then self._scripts.OnShow(self) end
        end
        function f.Hide(self)
            guard(self, "Hide")
            local was = self._shown
            self._shown = false
            if was and self._scripts.OnHide then self._scripts.OnHide(self) end
        end
        function f.SetShown(self, flag) if flag then self:Show() else self:Hide() end end
        function f.IsShown(self) return self._shown end
        function f.CreateTexture() return newRegion() end
        function f.CreateMaskTexture() return newRegion() end
        function f.CreateFontString() return newRegion() end
        function f.SetText(self, txt) self._text = txt end
        function f.GetText(self) return self._text or "" end
        function f.SetChecked(self, v) self._checked = v and true or false end
        function f.GetChecked(self) return self._checked end
        function f.SetValue(self, v) self._value = v end
        function f.GetValue(self) return self._value end
        function f.Enable(self) self._disabled = false end
        function f.Disable(self) self._disabled = true end
        function f.SetScript(self, scriptName, fn) self._scripts[scriptName] = fn end
        function f.SetAttribute(self, k, v)
            assert(not combat, "SetAttribute called during combat lockdown!")
            self._attrs[k] = v
        end
        function f.GetAttribute(self, k) return self._attrs[k] end
        function f.GetWidth(self) return self._w end
        if name then
            frames[name] = f
            _G[name] = f
        end
        allFrames[#allFrames + 1] = f
        return f
    end

    -- Blizzard Minimap global
    local minimap = _G.CreateFrame("Frame", "Minimap", _G.UIParent)
    minimap._w = 140
    minimap.GetCenter = function() return 100, 100 end
    minimap.GetEffectiveScale = function() return 1 end

    local ns = {}
    for _, file in ipairs({ "Supplies", "Core", "Options", "Minimap" }) do
        assert(loadfile("ForeverSupply/" .. file .. ".lua"))("ForeverSupply", ns)
    end

    local function findAll(pred)
        local out = {}
        for _, f in ipairs(allFrames) do
            if pred(f) then out[#out + 1] = f end
        end
        return out
    end

    local env = {
        ns = ns, bag = bag, spells = spells, frames = frames, macros = macros,
        requestedItems = requestedItems, requestedSpells = requestedSpells,
        itemCooldowns = itemCooldowns, prints = prints,
        getEditMacroCalls = function() return editMacroCalls end,
        getPickedUpMacro = function() return pickedUpMacro end,
        setCharMacroCount = function(n) charMacroCount = n end,
        setPendingSpellSubtext = function(id, flag) pendingSpellSubtext[id] = flag end,
        setShift = function(v) shiftDown = v end,
        setCursorX = function(x) cursorX = x end,
        flushTimers = function()
            local list = timers
            timers = {}
            for _, fn in ipairs(list) do fn() end
        end,
        getMacroBody = function(name)
            local idx = _G.GetMacroIndexByName(name)
            return idx > 0 and macros[idx].body or nil
        end,
        makeSecret = function()
            return setmetatable({ _secret = secretTag }, {
                __lt = function() error("attempt to compare a secret value") end,
                __le = function() error("attempt to compare a secret value") end,
            })
        end,
        setCombat = function(v)
            combat = v
            dispatch(v and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
        end,
        setPending = function(id) pendingItem = id end,
        fire = dispatch,
        slash = function(msg) _G.SlashCmdList.FOREVERSUPPLY(msg) end,
        findAll = findAll,
        checkboxes = function() return findAll(function(f) return f._type == "CheckButton" end) end,
        editBoxes = function() return findAll(function(f) return f._type == "EditBox" end) end,
        button = function(text)
            local r = findAll(function(f) return f._type == "Button" and f._text == text end)
            return r[1], r
        end,
        click = function(f, mouse) f._scripts.OnClick(f, mouse or "LeftButton") end,
        lastPrint = function() return prints[#prints] end,
    }
    testFn(env)
end

local function body(item, key)
    return "#showtooltip item:" .. item .. "\n/use item:" .. item .. (key and ("\n#FS:" .. key) or "")
end

----------------------------------------------------------------------------
-- 1. Mage presets (food/water) + macro sync + dirty check + pending stability
----------------------------------------------------------------------------
runScenario("MAGE", 20, function(e)
    e.fire("ADDON_LOADED", "ForeverSupply")
    e.fire("PLAYER_LOGIN")
    assert(e.getMacroBody("FS_面包") == nil, "Should wait for PLAYER_ENTERING_WORLD before creating macros")

    e.fire("PLAYER_ENTERING_WORLD")
    local s1, s2 = e.frames.ForeverSupplySlot1, e.frames.ForeverSupplySlot2
    assert(s1 and s2 and s1._clicks[1] == "AnyDown" and s1._clicks[2] == "AnyUp")
    assert(e.frames.ForeverSupplySlot3 == nil, "No extra buttons without custom slots")
    assert(e.getMacroBody("FS_面包") == "#showtooltip\n#FS:food")
    assert(e.getMacroBody("FS_魔法水") == "#showtooltip\n#FS:water")

    e.spells[587], e.spells[597], e.spells[5504] = true, true, true
    e.fire("SPELLS_CHANGED")
    assert(s1:GetAttribute("type") == "spell" and s1:GetAttribute("spell") == 597)
    assert(e.getMacroBody("FS_面包") == "#showtooltip 造食术(等级 2)\n/cast 造食术(等级 2)\n#FS:food")
    assert(e.getMacroBody("FS_魔法水") == "#showtooltip 造水术(等级 1)\n/cast 造水术(等级 1)\n#FS:water")

    local editsBefore = e.getEditMacroCalls()
    e.fire("BAG_UPDATE_DELAYED")
    assert(e.getEditMacroCalls() == editsBefore, "Unchanged macro must not trigger redundant EditMacro")

    e.bag[8076], e.bag[1113], e.bag[5349] = 1, 2, 1
    e.fire("BAG_UPDATE_DELAYED")
    assert(s1:GetAttribute("item") == "item:1113")
    assert(e.getMacroBody("FS_面包") == body(1113, "food"))

    e.bag[1113] = 0
    e.fire("BAG_UPDATE_DELAYED")
    assert(e.getMacroBody("FS_面包") == body(5349, "food"))

    e.setCombat(true)
    e.bag[5349] = 0
    e.fire("BAG_UPDATE_DELAYED")
    assert(s1:GetAttribute("type") == "item")
    assert(e.getMacroBody("FS_面包") == body(5349, "food"))
    e.setCombat(false)
    assert(s1:GetAttribute("type") == "spell" and s1:GetAttribute("spell") == 597)
    assert(e.getMacroBody("FS_面包") == "#showtooltip 造食术(等级 2)\n/cast 造食术(等级 2)\n#FS:food")

    e.bag[5350] = 3
    e.setPending(5350)
    e.fire("BAG_UPDATE_DELAYED")
    assert(s2:GetAttribute("type") == nil and e.requestedItems[5350] == true)
    assert(e.getMacroBody("FS_魔法水") == "#showtooltip 造水术(等级 1)\n/cast 造水术(等级 1)\n#FS:water")
    e.setPending(nil)
    e.fire("GET_ITEM_INFO_RECEIVED", 5350, true)
    assert(e.getMacroBody("FS_魔法水") == body(5350, "water"))
end)

----------------------------------------------------------------------------
-- 2. Warlock presets (talent variants, soulstone macro, async subtext, secret cooldowns, grab)
----------------------------------------------------------------------------
runScenario("WARLOCK", 60, function(e)
    e.setPendingSpellSubtext(11730, true)
    e.fire("ADDON_LOADED", "ForeverSupply")
    e.fire("PLAYER_ENTERING_WORLD")
    local hs, ss = e.frames.ForeverSupplySlot1, e.frames.ForeverSupplySlot2

    e.spells[11729], e.spells[11730], e.spells[20757] = true, true, true
    e.fire("SPELLS_CHANGED")
    assert(e.requestedSpells[11730] == true)
    assert(e.getMacroBody("FS_治疗石") == "#showtooltip 制造治疗石\n/cast 制造治疗石\n#FS:healthstone")
    assert(e.getMacroBody("FS_灵魂石") == "#showtooltip 制造灵魂石(特效)\n/cast 制造灵魂石(特效)\n#FS:soulstone")
    assert(hs.missingReagent == true and ss.missingReagent == true)

    e.setPendingSpellSubtext(11730, false)
    e.fire("SPELL_DATA_LOAD_RESULT", 11730, true)
    assert(e.getMacroBody("FS_治疗石") == "#showtooltip 制造治疗石(特效)\n/cast 制造治疗石(特效)\n#FS:healthstone")

    e.bag[6265], e.bag[9421], e.bag[19013], e.bag[16896] = 4, 1, 1, 1
    e.fire("BAG_UPDATE_DELAYED")
    assert(hs.missingReagent == false)
    assert(e.getMacroBody("FS_治疗石") == body(19013, "healthstone"))
    assert(e.getMacroBody("FS_灵魂石") == "#showtooltip item:16896\n/use [@player,mod:alt][@target,help][@player] item:16896\n#FS:soulstone")

    e.setCombat(true)
    e.bag[19013] = 0
    e.fire("BAG_UPDATE_DELAYED")
    assert(e.getMacroBody("FS_治疗石") == body(19013, "healthstone"))
    e.setCombat(false)
    assert(e.getMacroBody("FS_治疗石") == body(9421, "healthstone"))

    e.slash("grab 1")
    assert(e.getPickedUpMacro() == _G.GetMacroIndexByName("FS_治疗石"))
    e.slash("grab 2")
    assert(e.getPickedUpMacro() == _G.GetMacroIndexByName("FS_灵魂石"))

    local secStart, secDur = e.makeSecret(), e.makeSecret()
    e.itemCooldowns[16896] = { secStart, secDur, 1 }
    e.fire("BAG_UPDATE_COOLDOWN")
    assert(ss.cooldown._cooldown[1] == secStart and ss.cooldown._cooldown[2] == secDur)
end)

----------------------------------------------------------------------------
-- 3. Macro slots full (18/18) warns once without throwing
----------------------------------------------------------------------------
runScenario("WARLOCK", 60, function(e)
    e.setCharMacroCount(18)
    e.fire("ADDON_LOADED", "ForeverSupply")
    e.fire("PLAYER_ENTERING_WORLD")
    assert(e.frames.ForeverSupplySlot1.macroState == "full")
    assert(e.ns.macroFullWarned == true)
    assert(#e.prints == 1 and e.prints[1]:find("角色专用宏已满"))
end)

----------------------------------------------------------------------------
-- 4. Pure helpers: input parsing & saved-data sanitising
----------------------------------------------------------------------------
runScenario("WARRIOR", 60, function(e)
    local ns = e.ns
    local k, id = ns.ParseEntryInput("|cffffffff|Hitem:929::::::::60:::::|h[Healing Potion]|h|r", "spell")
    assert(k == "item" and id == 929)
    k, id = ns.ParseEntryInput("|cff71d5ff|Hspell:2061|h[Flash Heal]|h|r", "item")
    assert(k == "spell" and id == 2061)
    k, id = ns.ParseEntryInput("item:118", "spell")
    assert(k == "item" and id == 118)
    k, id = ns.ParseEntryInput("  929 ", "item")
    assert(k == "item" and id == 929)
    k, id = ns.ParseEntryInput("929", nil)
    assert(k == nil)
    local kind, number, name = ns.ParseEntryInput("  火焰石  ", "item")
    assert(kind == "item" and number == nil and name == "火焰石")
    assert(ns.ParseEntryInput("  ", "item") == nil)
    assert(ns.ParseEntryInput("|bad", "spell") == nil)

    local clean = ns.SanitizeCustomSlots({
        { id = 1, name = "ok", entries = { { kind = "item", id = 5 }, { kind = "bad", id = 1 }, { kind = "spell", id = -1 } } },
        { id = 1, name = "dup", entries = {} },
        { id = 2, name = "", entries = {} },
        "garbage",
        { id = "x", name = "n" },
    })
    assert(#clean == 1 and clean[1].name == "ok" and #clean[1].entries == 1)
    assert(#ns.SanitizeCustomSlots(nil) == 0)

    local list = ns.BuildSlotList({ { key = "p" } }, true, { { id = 3, name = "n", entries = {} } }, 6)
    assert(#list == 2 and list[1].slot == 1 and list[2].slot == 2 and list[2].frameName == "ForeverSupplySlot2")
    assert(list[2].macroName == "FS_自定义3" and list[2].custom == true)
    assert(#ns.BuildSlotList({ { key = "p" } }, false, { { id = 3, name = "n", entries = {} } }, 6) == 1)
end)

----------------------------------------------------------------------------
-- 5. Class-independent custom slots on a class without presets (Warrior) + corrupt saved data
----------------------------------------------------------------------------
runScenario("WARRIOR", 60, function(e)
    local ns = e.ns
    e.fire("ADDON_LOADED", "ForeverSupply")
    e.fire("PLAYER_ENTERING_WORLD")
    assert(ns.HAS_PRESETS == false and #ns.slotConfigs == 0)
    assert(e.frames.ForeverSupplySlot1 == nil, "No buttons without any slot")
    assert(ns.db.nextSlotId == 1 and #ns.db.customSlots == 0)

    e.slash("status")
    assert(e.lastPrint():find("当前没有任何栏位") or e.prints[#e.prints - 0]:find("栏位"), "Status should explain empty state")

    -- validation
    local ok, msg = ns.AddCustomSlot("", { { kind = "item", id = 929 } })
    assert(not ok and msg:find("名称"))
    ok, msg = ns.AddCustomSlot("这是一个非常非常非常长的名字", { { kind = "item", id = 929 } })
    assert(not ok and msg:find("过长"))
    ok, msg = ns.AddCustomSlot("药水", {})
    assert(not ok and msg:find("条目"))

    -- create: potion priority list (items first, spell fallback)
    local id
    ok, msg, id = ns.AddCustomSlot("药水", { { kind = "item", id = 929 }, { kind = "item", id = 118 }, { kind = "spell", id = 2061 } })
    assert(ok and id == 1, tostring(msg))
    local s1 = e.frames.ForeverSupplySlot1
    assert(s1, "Custom slot creates a secure button")
    assert(s1:GetAttribute("type") == nil and s1.caption._text == "无库存")

    e.bag[118] = 2
    e.fire("BAG_UPDATE_DELAYED")
    assert(s1:GetAttribute("type") == "item" and s1:GetAttribute("item") == "item:118")
    assert(s1.caption._text == "药水 2")
    assert(e.getMacroBody("FS_自定义1") == body(118, "custom1"))

    e.bag[929] = 1
    e.fire("BAG_UPDATE_DELAYED")
    assert(s1:GetAttribute("item") == "item:929", "Higher priority item must win")
    assert(e.getMacroBody("FS_自定义1") == body(929, "custom1"))

    e.bag[929], e.bag[118] = 0, 0
    e.spells[2061] = true
    e.fire("SPELLS_CHANGED")
    assert(s1:GetAttribute("type") == "spell" and s1:GetAttribute("spell") == 2061)
    assert(e.getMacroBody("FS_自定义1") == "#showtooltip 快速治疗\n/cast 快速治疗\n#FS:custom1")

    -- second slot, reorder, nextSlotId never reused after delete
    ok, msg, id = ns.AddCustomSlot("面包", { { kind = "item", id = 2455 } })
    assert(ok and id == 2 and e.frames.ForeverSupplySlot2)
    assert(ns.slotConfigs[1].id == 1 and ns.slotConfigs[2].id == 2)
    assert(ns.MoveCustomSlot(2, -1) and ns.slotConfigs[1].id == 2 and ns.slotConfigs[2].id == 1)
    assert(not ns.MoveCustomSlot(2, -1), "Cannot move first slot up")

    -- combat protection for structural edits
    e.setCombat(true)
    ok, msg = ns.AddCustomSlot("x", { { kind = "item", id = 929 } })
    assert(not ok and msg:find("战斗"))
    assert(not ns.RemoveCustomSlot(1))
    assert(not select(1, ns.SetOption("usePreset", false)))
    ok = ns.SetOption("iconSize", 60) -- layout options defer instead of failing
    assert(ok == true and ns.db.iconSize == 60 and ns.layoutDirty == true)
    e.setCombat(false)
    assert(ns.layoutDirty == false and e.frames.ForeverSupplySlot1._w == 60, "Deferred layout applied after combat")

    -- delete removes the character macro and hides the surplus button
    local macrosBefore = _G.GetMacroIndexByName("FS_自定义1")
    assert(macrosBefore > 0)
    ok = ns.RemoveCustomSlot(1)
    assert(ok and _G.GetMacroIndexByName("FS_自定义1") == 0, "Orphan macro removed")
    assert(#ns.db.customSlots == 1 and ns.db.nextSlotId == 3)
    assert(e.frames.ForeverSupplySlot2._shown == false and e.frames.ForeverSupplySlot2:GetAttribute("type") == nil)
    ok, msg, id = ns.AddCustomSlot("新", { { kind = "item", id = 929 } })
    assert(ok and id == 3, "Slot ids must not be reused")

    -- cap at MAX_SLOTS
    for i = 1, 4 do
        assert(ns.AddCustomSlot("栏" .. i, { { kind = "item", id = 929 } }))
    end
    assert(#ns.slotConfigs == ns.MAX_SLOTS)
    ok, msg = ns.AddCustomSlot("超限", { { kind = "item", id = 929 } })
    assert(not ok and msg:find("上限"))
end)

runScenario("WARRIOR", 60, function(e)
    -- corrupt SavedVariables must not break loading
    local ns = e.ns
    _G.ForeverSupplyDB = nil
end, { savedDB = nil })

runScenario("PRIEST", 60, function(e)
    local ns = e.ns
    _G.ForeverSupplyDB = {
        customSlots = { { id = 7, name = "旧", entries = { { kind = "item", id = 929 }, { kind = "oops" } } }, "junk" },
        nextSlotId = 1, iconSize = 40,
    }
    e.fire("ADDON_LOADED", "ForeverSupply")
    assert(#ns.db.customSlots == 1 and #ns.db.customSlots[1].entries == 1)
    assert(ns.db.nextSlotId == 8, "nextSlotId repaired above existing ids")
    assert(ns.db.iconSize == 40 and ns.db.spacing == 12 and ns.db.showMinimapButton == true, "Defaults merged")
end)

----------------------------------------------------------------------------
-- 6. Presets + custom mixed; usePreset toggle; layout options
----------------------------------------------------------------------------
runScenario("MAGE", 60, function(e)
    local ns = e.ns
    e.fire("ADDON_LOADED", "ForeverSupply")
    e.fire("PLAYER_ENTERING_WORLD")
    assert(#ns.slotConfigs == 2)
    assert(ns.AddCustomSlot("药水", { { kind = "item", id = 929 } }))
    assert(#ns.slotConfigs == 3 and ns.slotConfigs[3].slot == 3 and e.frames.ForeverSupplySlot3)
    assert(e.frames.ForeverSupplyAnchor._w == 48 * 3 + 12 * 2)

    assert(ns.SetOption("iconSize", 64) and ns.SetOption("spacing", 4))
    assert(e.frames.ForeverSupplyAnchor._w == 64 * 3 + 4 * 2)
    assert(e.frames.ForeverSupplySlot3._w == 64)
    assert(ns.SetOption("scale", 1.5) and e.frames.ForeverSupplyAnchor._scale == 1.5)

    assert(ns.SetOption("usePreset", false))
    assert(#ns.slotConfigs == 1 and ns.slotConfigs[1].custom == true)
    assert(e.frames.ForeverSupplySlot1.cfg.id == 1)
    assert(e.frames.ForeverSupplySlot2._shown == false and e.frames.ForeverSupplySlot3._shown == false)
    assert(ns.SetOption("usePreset", true) and #ns.slotConfigs == 3)

    ns.SetOption("shown", false)
    assert(e.frames.ForeverSupplyAnchor._shown == false)
    ns.SetOption("shown", true)
    assert(e.frames.ForeverSupplyAnchor._shown == true)
    ns.SetOption("showCaption", false)
    ns.SetOption("showCaption", true)

    e.slash("reset")
    assert(ns.db.iconSize == 48 and ns.db.spacing == 12 and ns.db.scale == 1.0)
end)

----------------------------------------------------------------------------
-- 6b. Editable macro titles
----------------------------------------------------------------------------
runScenario("MAGE", 60, function(e)
    local ns = e.ns
    e.fire("ADDON_LOADED", "ForeverSupply")
    e.fire("PLAYER_ENTERING_WORLD")
    e.spells[587] = true
    e.fire("SPELLS_CHANGED")
    assert(_G.GetMacroIndexByName("FS_面包") > 0)
    local idx = _G.GetMacroIndexByName("FS_面包")

    -- rename an existing macro in place (keeps body / index), persists as override
    local ok, msg = ns.RenameSlotMacro(1, "我的面包")
    assert(ok, msg)
    assert(_G.GetMacroIndexByName("FS_面包") == 0 and _G.GetMacroIndexByName("我的面包") == idx)
    assert(ns.slotConfigs[1].macroName == "我的面包" and ns.db.macroNames.food == "我的面包")
    assert(e.getMacroBody("我的面包") == "#showtooltip 造食术\n/cast 造食术" or e.getMacroBody("我的面包"):find("#showtooltip"))
    e.fire("BAG_UPDATE_DELAYED")
    assert(_G.GetMacroIndexByName("FS_面包") == 0, "Sync must not recreate the old default macro")

    -- validation: too long is still rejected, while duplicate titles (across slots or unrelated macros) are allowed
    ok, msg = ns.RenameSlotMacro(1, "一二三四五六七八九十一二三四五六七")
    assert(not ok and msg:find("过长"))
    local waterIdx = _G.GetMacroIndexByName("FS_魔法水")
    ok, msg = ns.RenameSlotMacro(1, "FS_魔法水")
    assert(ok, msg)
    assert(e.macros[idx].name == "FS_魔法水" and e.macros[waterIdx].name == "FS_魔法水")
    assert(e.macros[idx].body:find("#FS:food") and e.macros[waterIdx].body:find("#FS:water"))

    local otherIdx = _G.CreateMacro("别人的宏", "x", "#a", true)
    ok, msg = ns.RenameSlotMacro(1, "别人的宏")
    assert(ok, msg)
    assert(e.macros[idx].name == "别人的宏" and e.macros[otherIdx].body == "#a", "Unrelated macro must stay untouched")

    -- both slots renamed to single space " ": sync, grab and delete stay independent
    ok = ns.RenameSlotMacro(1, " ")
    assert(ok and ns.slotConfigs[1].macroName == " " and ns.db.macroNames.food == " ")
    ok = ns.RenameSlotMacro(2, " ")
    assert(ok and ns.slotConfigs[2].macroName == " " and ns.db.macroNames.water == " ")
    assert(e.macros[idx].name == " " and e.macros[waterIdx].name == " ")
    e.bag[5349], e.bag[5350] = 2, 3
    e.fire("BAG_UPDATE_DELAYED")
    assert(e.macros[idx].body == body(5349, "food"), "Duplicate-titled slot 1 updates its own macro")
    assert(e.macros[waterIdx].body == body(5350, "water"), "Duplicate-titled slot 2 updates its own macro")
    e.slash("grab 1")
    assert(e.getPickedUpMacro() == idx)
    e.slash("grab 2")
    assert(e.getPickedUpMacro() == waterIdx)

    -- empty text restores the default
    ok = ns.RenameSlotMacro(1, "")
    assert(ok and ns.db.macroNames.food == nil and e.macros[idx].name == "FS_面包")
    ok = ns.RenameSlotMacro(1, "   ")
    assert(ok and ns.db.macroNames.food == nil and e.macros[idx].name == "FS_面包")
    ok = ns.RenameSlotMacro(2, "")
    assert(ok and ns.db.macroNames.water == nil and e.macros[waterIdx].name == "FS_魔法水")

    -- slash form + combat guard
    e.slash("rename 2 水水")
    assert(e.macros[waterIdx].name == "水水")
    e.setCombat(true)
    ok, msg = ns.RenameSlotMacro(2, "战斗中")
    assert(not ok and msg:find("战斗"))
    e.setCombat(false)

    -- custom slot: renamed macro sharing a duplicate title deletes only its own macro
    local _, _, cid = ns.AddCustomSlot("药水", { { kind = "item", id = 929 } })
    ok = ns.RenameSlotMacro(3, "水水")
    local customIdx = e.frames.ForeverSupplySlot3.macroIndex
    assert(ok and customIdx and customIdx ~= waterIdx and e.macros[customIdx].name == "水水")
    assert(ns.RemoveCustomSlot(cid))
    assert(e.macros[customIdx] == nil and e.macros[waterIdx] ~= nil and ns.db.macroNames["custom" .. cid] == nil)

    -- inline editor in the dialog
    e.slash("")
    local boxes = e.editBoxes()
    local rowBox
    for _, b in ipairs(boxes) do
        if b._text == "水水" then rowBox = b end
    end
    assert(rowBox, "Row shows the current macro title")
    rowBox:SetText("饮品")
    rowBox._scripts.OnEnterPressed(rowBox)
    assert(_G.GetMacroIndexByName("饮品") > 0 and ns.slotConfigs[2].macroName == "饮品")
end)

----------------------------------------------------------------------------
-- 7. Config dialog (Options.lua) driven through its widgets
----------------------------------------------------------------------------
runScenario("WARRIOR", 60, function(e)
    local ns = e.ns
    e.fire("ADDON_LOADED", "ForeverSupply")
    e.fire("PLAYER_LOGIN")
    e.fire("PLAYER_ENTERING_WORLD")

    e.slash("") -- bare command toggles the dialog
    local win = e.frames.ForeverSupplyConfigFrame
    assert(win and win._shown, "Config window opens via bare /fsupply")
    local registered = false
    for _, n in ipairs(_G.UISpecialFrames) do registered = registered or n == "ForeverSupplyConfigFrame" end
    assert(registered, "ESC closes the dialog")

    local cbs = e.checkboxes()
    assert(#cbs == 6)
    assert(cbs[5]._disabled == true, "Preset checkbox disabled on classes without presets")
    cbs[1]:SetChecked(false)
    e.click(cbs[1])
    assert(ns.db.shown == false and e.frames.ForeverSupplyAnchor == nil or e.frames.ForeverSupplyAnchor._shown == false)
    cbs[1]:SetChecked(true)
    e.click(cbs[1])
    assert(ns.db.shown == true)
    cbs[6]:SetChecked(false)
    e.click(cbs[6])
    assert(ns.db.showMinimapButton == false and e.frames.ForeverSupplyMinimapButton._shown == false)
    cbs[6]:SetChecked(true)
    e.click(cbs[6])
    assert(e.frames.ForeverSupplyMinimapButton._shown == true)

    -- Independent fields save together. Invalid input keeps the draft.
    local boxes = e.editBoxes()
    local nameBox, itemBox, spellBox = boxes[1], boxes[2], boxes[3]
    nameBox:SetText("治疗")
    itemBox:SetText("|cffffffff|Hitem:929::::|h[Healing Potion]|h|r")
    spellBox:SetText("999999")
    e.click(e.button("创建栏位"))
    assert(#ns.db.customSlots == 0)
    spellBox:SetText("2061")
    e.fire("BAG_UPDATE_DELAYED")
    e.click(e.button("创建栏位"))
    assert(#ns.db.customSlots == 1 and #ns.db.customSlots[1].entries == 2, "Slot created with two entries")
    assert(ns.db.customSlots[1].entries[1].kind == "item" and ns.db.customSlots[1].entries[2].kind == "spell")
    assert(e.frames.ForeverSupplySlot1 ~= nil)

    -- list row for the new slot has edit/up/down/delete wired
    local editBtn = e.button("编辑")
    assert(editBtn and editBtn._shown)
    e.click(editBtn)
    assert(e.button("保存修改") and e.button("取消编辑"))
    nameBox:SetText("治疗2")
    assert(itemBox:GetText() == "929" and spellBox:GetText() == "2061")
    e.click(e.button("保存修改"))
    assert(ns.db.customSlots[1].name == "治疗2")

    -- two-step delete confirmation
    local del = e.button("删除")
    e.click(del)
    assert(#ns.db.customSlots == 1 and e.button("确认?"), "First click only arms deletion")
    e.click(e.button("确认?"))
    assert(#ns.db.customSlots == 0)

    -- sliders write through SetOption
    local sliderFrames = e.findAll(function(f) return f._type == "Slider" end)
    assert(#sliderFrames == 3)
    sliderFrames[2]._scripts.OnValueChanged(sliderFrames[2], 60)
    assert(ns.db.iconSize == 60)
    sliderFrames[1]._scripts.OnValueChanged(sliderFrames[1], 150)
    assert(ns.db.scale == 1.5)

    e.slash("") -- toggles closed
    assert(win._shown == false)
end)

----------------------------------------------------------------------------
-- 8. Minimap button
----------------------------------------------------------------------------
runScenario("MAGE", 60, function(e)
    local ns = e.ns
    e.fire("ADDON_LOADED", "ForeverSupply")
    e.fire("PLAYER_LOGIN")
    local btn = e.frames.ForeverSupplyMinimapButton
    assert(btn, "Minimap button created on login")

    e.click(btn, "LeftButton")
    assert(e.frames.ForeverSupplyConfigFrame and e.frames.ForeverSupplyConfigFrame._shown)
    e.click(btn, "LeftButton")
    assert(e.frames.ForeverSupplyConfigFrame._shown == false)

    e.click(btn, "RightButton")
    assert(ns.db.shown == false)
    e.click(btn, "RightButton")
    assert(ns.db.shown == true)
    e.setShift(true)
    e.click(btn, "RightButton")
    assert(ns.db.locked == false)
    e.setShift(false)
    e.slash("lock")
    assert(ns.db.locked == true)

    -- drag orbit: cursor to the right of minimap centre => angle 0
    e.setCursorX(200)
    btn._scripts.OnDragStart(btn)
    btn._scripts.OnUpdate(btn)
    assert(math.abs(ns.db.minimapAngle) < 0.001)
    btn._scripts.OnDragStop(btn)
    e.click(btn, "LeftButton") -- still "dragging" until timer flush -> ignored
    assert(not (e.frames.ForeverSupplyConfigFrame._shown), "Click right after a drag is ignored")
    e.flushTimers()
    e.click(btn, "LeftButton")
    assert(e.frames.ForeverSupplyConfigFrame._shown)

    e.slash("minimap")
    assert(ns.db.showMinimapButton == false and btn._shown == false)
    e.slash("minimap")
    assert(btn._shown == true)
end)

runScenario("WARRIOR", 60, function(e)
    local ns = e.ns
    e.fire("ADDON_LOADED", "ForeverSupply")
    e.fire("PLAYER_ENTERING_WORLD")
    C_Spell.GetSpellInfo = function(name)
        if name == "回春术" then return { spellID = 774 } end
    end
    e.spells[774] = true
    local current, cached
    C_Container.GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end
    C_Container.GetContainerItemID = function() return current end
    C_Item.GetItemNameByID = function() if cached then return "火焰石" end end
    e.slash("")
    local boxes = e.editBoxes()
    boxes[1]:SetText("石头")
    boxes[2]:SetText("火焰石")
    boxes[3]:SetText("回春术")
    e.click(e.button("+ 备选道具"))
    local inputs = e.editBoxes()
    inputs[#inputs]:SetText("备用石")
    local _, arrows = e.button("↑")
    e.click(arrows[#arrows])
    assert(boxes[2]:GetText() == "备用石")
    e.click(arrows[#arrows])
    e.click(e.button("+ 备选技能"))
    inputs = e.editBoxes()
    inputs[#inputs]:SetText("待移除")
    local _, remove = e.button("×")
    e.click(remove[#remove])
    e.click(e.button("创建栏位"))
    e.click(e.button("编辑"))
    e.click(e.button("保存修改"))
    local entries = ns.db.customSlots[1].entries
    assert(#entries == 3 and entries[1].name == "火焰石" and entries[2].name == "备用石" and entries[3].name == "回春术")
    local button = e.frames.ForeverSupplySlot1
    assert(button:GetAttribute("spell") == 774)
    current, e.bag[929] = 929, 1
    C_Item.GetItemInfo = function() if cached then return "火焰石", nil, nil, nil, 1 end end
    e.fire("BAG_UPDATE_DELAYED")
    cached = true
    e.fire("GET_ITEM_INFO_RECEIVED", 929, true)
    assert(button:GetAttribute("item") == "item:929")
    current, e.bag[929], e.bag[118] = 118, 0, 1
    e.fire("BAG_UPDATE_DELAYED")
    assert(button:GetAttribute("item") == "item:118")
    current, e.bag[118] = nil, 0
    e.fire("BAG_UPDATE_DELAYED")
    assert(button:GetAttribute("spell") == 774)
end)

print("All ForeverSupply simulation checks passed!")
