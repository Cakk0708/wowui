local _, NS = ...

-- Soul Shard item ID (required reagent for Warlock Healthstone & Soulstone creation)
NS.SOUL_SHARD_ITEM_ID = 6265

-- Supply tables (highest rank / strongest variant first).
-- Each entry:
--   spell: creation spell ID
--   items: ordered list of resulting item IDs (strongest talent variant first)

NS.FOOD_ROWS = {
    { spell = 28612, items = { 22895 } }, -- Rank 7: Conjured Cinnamon Roll (Lv 55)
    { spell = 10145, items = { 8076 } },  -- Rank 6: Conjured Sweet Roll (Lv 55)
    { spell = 10144, items = { 8075 } },  -- Rank 5: Conjured Sourdough (Lv 45)
    { spell = 6129,  items = { 1487 } },  -- Rank 4: Conjured Pumpernickel (Lv 35)
    { spell = 990,   items = { 1114 } },  -- Rank 3: Conjured Rye (Lv 25)
    { spell = 597,   items = { 1113 } },  -- Rank 2: Conjured Bread (Lv 15)
    { spell = 587,   items = { 5349 } },  -- Rank 1: Conjured Muffin (Lv 5)
}

NS.WATER_ROWS = {
    { spell = 10140, items = { 8079 } },  -- Rank 7: Conjured Crystal Water (Lv 55)
    { spell = 10139, items = { 8078 } },  -- Rank 6: Conjured Sparkling Water (Lv 55)
    { spell = 10138, items = { 8077 } },  -- Rank 5: Conjured Mineral Water (Lv 45)
    { spell = 6127,  items = { 3772 } },  -- Rank 4: Conjured Spring Water (Lv 35)
    { spell = 5506,  items = { 2136 } },  -- Rank 3: Conjured Purified Water (Lv 25)
    { spell = 5505,  items = { 2288 } },  -- Rank 2: Conjured Fresh Water (Lv 15)
    { spell = 5504,  items = { 5350 } },  -- Rank 1: Conjured Water (Lv 5)
}

-- Warlock Healthstones: each rank has 3 item IDs for 2/2, 1/2, and 0/2 Improved Healthstone.
NS.HEALTHSTONE_ROWS = {
    { spell = 11730, items = { 19013, 19012, 9421 } }, -- Rank 5: Major Healthstone (Lv 58)
    { spell = 11729, items = { 19011, 19010, 5510 } }, -- Rank 4: Greater Healthstone (Lv 46)
    { spell = 5699,  items = { 19009, 19008, 5509 } }, -- Rank 3: Healthstone (Lv 34)
    { spell = 6202,  items = { 19007, 19006, 5511 } }, -- Rank 2: Lesser Healthstone (Lv 22)
    { spell = 6201,  items = { 19005, 19004, 5512 } }, -- Rank 1: Minor Healthstone (Lv 10)
}

-- Warlock Soulstones
NS.SOULSTONE_ROWS = {
    { spell = 20757, items = { 16896 } }, -- Rank 5: Major Soulstone (Lv 60)
    { spell = 20756, items = { 16895 } }, -- Rank 4: Greater Soulstone (Lv 50)
    { spell = 20755, items = { 16893 } }, -- Rank 3: Soulstone (Lv 40)
    { spell = 20752, items = { 16892 } }, -- Rank 2: Lesser Soulstone (Lv 30)
    { spell = 693,   items = { 5232 } },  -- Rank 1: Minor Soulstone (Lv 18)
}

-- Per-class 2-slot configuration
NS.CLASS_SLOTS = {
    MAGE = {
        {
            slot = 1,
            key = "food",
            frameName = "ForeverSupplySlot1",
            macroName = "FS_面包",
            useLabel = "吃",
            createLabel = "造食",
            showCount = "always",
            rows = NS.FOOD_ROWS,
        },
        {
            slot = 2,
            key = "water",
            frameName = "ForeverSupplySlot2",
            macroName = "FS_魔法水",
            useLabel = "喝",
            createLabel = "造水",
            showCount = "always",
            rows = NS.WATER_ROWS,
        },
    },
    WARLOCK = {
        {
            slot = 1,
            key = "healthstone",
            frameName = "ForeverSupplySlot1",
            macroName = "FS_治疗石",
            useLabel = "吃糖",
            createLabel = "造糖",
            showCount = "multi",
            reagentItemID = NS.SOUL_SHARD_ITEM_ID,
            rows = NS.HEALTHSTONE_ROWS,
        },
        {
            slot = 2,
            key = "soulstone",
            frameName = "ForeverSupplySlot2",
            macroName = "FS_灵魂石",
            useLabel = "绑魂",
            createLabel = "造魂",
            showCount = "multi",
            reagentItemID = NS.SOUL_SHARD_ITEM_ID,
            -- Use on friendly target if targeted; otherwise self-cast (Alt forces self-cast)
            useMacroTemplate = "/use [@player,mod:alt][@target,help][@player] item:%d",
            tooltipHint = "友方目标：绑定目标 | 无/敌方目标或按住Alt：绑定自身",
            rows = NS.SOULSTONE_ROWS,
        },
    },
}

-- Pure resolver:
--   1. Scans rows from highest rank to lowest, and item variants from strongest to base.
--   2. If an item is in bags and its item info isn't loaded yet, returns "pending", itemID.
--   3. If an item is in bags and meets playerLevel, returns "item", itemID, count.
--   4. Otherwise falls back to the highest-rank known creation spell: "spell", spellID.
--   5. If nothing is available or learned, returns "none".
function NS.Resolve(rows, getCount, isKnown, getReqLevel, playerLevel)
    local pLevel = playerLevel or (UnitLevel and UnitLevel("player")) or 1
    local createSpell

    for _, row in ipairs(rows) do
        local items = row.items
        if items then
            for _, itemID in ipairs(items) do
                local n = getCount(itemID) or 0
                if n > 0 then
                    local req = getReqLevel(itemID)
                    if req == nil then
                        return "pending", itemID
                    end
                    if req <= pLevel then
                        return "item", itemID, n
                    end
                end
            end
        end
        if not createSpell and row.spell and isKnown(row.spell) then
            createSpell = row.spell
        end
    end

    if createSpell then
        return "spell", createSpell
    end
    return "none"
end

---------------------------------------------------------------------------
-- Generic (class-independent) custom slots
---------------------------------------------------------------------------
NS.MAX_SLOTS = 6        -- bindings / frames are provisioned for this many slots
NS.MAX_ENTRIES = 12     -- entries per custom slot
NS.MAX_NAME_BYTES = 24  -- about 8 CJK characters

local function CleanEntryName(value)
    if type(value) ~= "string" or value:find("[|\r\n\t]") then return end
    value = value:match("^%s*(.-)%s*$")
    if value ~= "" and not value:match("^%d+$") then return value end
end

-- Returns kind, numeric ID, explicit name. Links override the selected type.
function NS.ParseEntryInput(text, defaultKind)
    text = tostring(text or "")
    local id = text:match("|Hitem:(%d+)")
    if id then return "item", tonumber(id) end
    id = text:match("|Hspell:(%d+)")
    if id then return "spell", tonumber(id) end
    id = text:match("[Ii][Tt][Ee][Mm]:(%d+)")
    if id then return "item", tonumber(id) end
    id = text:match("[Ss][Pp][Ee][Ll][Ll]:(%d+)")
    if id then return "spell", tonumber(id) end
    id = text:match("^%s*(%d+)%s*$")
    if id and (defaultKind == "item" or defaultKind == "spell") then
        return defaultKind, tonumber(id)
    end
    if defaultKind == "item" or defaultKind == "spell" then
        local name = CleanEntryName(text)
        if name then return defaultKind, nil, name end
    end
    return nil
end

-- Drop malformed saved data so a hand-edited / old SavedVariables file can never break loading.
function NS.SanitizeCustomSlots(list)
    local out, seen = {}, {}
    if type(list) ~= "table" then
        return out
    end
    for _, def in ipairs(list) do
        if type(def) == "table" and type(def.name) == "string" and def.name ~= ""
            and type(def.id) == "number" and def.id > 0 and not seen[def.id] then
            local entries = {}
            if type(def.entries) == "table" then
                for _, e in ipairs(def.entries) do
                    if type(e) == "table" and (e.kind == "item" or e.kind == "spell")
                        and #entries < NS.MAX_ENTRIES then
                        local name = CleanEntryName(e.name)
                        if type(e.id) == "number" and e.id > 0 then
                            entries[#entries + 1] = { kind = e.kind, id = e.id }
                        elseif name then
                            entries[#entries + 1] = { kind = e.kind, name = name }
                        end
                    end
                end
            end
            seen[def.id] = true
            out[#out + 1] = { id = def.id, name = def.name, entries = entries }
        end
    end
    return out
end

-- Named rows are populated from current bag and spell data on refresh.
function NS.BuildCustomRows(entries)
    local rows = {}
    for _, e in ipairs(entries or {}) do
        if e.name then
            rows[#rows + 1] = { kind = e.kind, name = e.name }
        elseif e.kind == "item" then
            rows[#rows + 1] = { items = { e.id } }
        elseif e.kind == "spell" then
            rows[#rows + 1] = { spell = e.id }
        end
    end
    return rows
end

function NS.BuildCustomConfig(def)
    return {
        custom = true,
        id = def.id,
        key = "custom" .. def.id,
        name = def.name,
        macroName = "FS_自定义" .. def.id,
        useLabel = def.name,
        createLabel = def.name,
        noneLabel = "无库存",
        showCount = "always",
        entries = def.entries,
        rows = NS.BuildCustomRows(def.entries),
    }
end

NS.MAX_MACRO_NAME_CHARS = 16 -- Blizzard macro title limit

function NS.CountChars(text)
    if strlenutf8 then
        return strlenutf8(text)
    end
    local _, continuation = text:gsub("[\128-\191]", "")
    return #text - continuation
end

-- Keep only well-formed macro title overrides from saved data.
function NS.SanitizeMacroNames(map)
    local out = {}
    if type(map) == "table" then
        for k, v in pairs(map) do
            if type(k) == "string" and type(v) == "string" and v ~= ""
                and NS.CountChars(v) <= NS.MAX_MACRO_NAME_CHARS then
                out[k] = v
            end
        end
    end
    return out
end

-- Final ordered slot list: class presets first (optional), then custom slots, capped at maxSlots.
function NS.BuildSlotList(presets, usePreset, customSlots, maxSlots, macroNames)
    local out = {}
    local cap = maxSlots or NS.MAX_SLOTS
    macroNames = macroNames or {}
    local function push(src)
        if #out >= cap then
            return
        end
        local cfg = {}
        for k, v in pairs(src) do
            cfg[k] = v
        end
        cfg.slot = #out + 1
        cfg.frameName = "ForeverSupplySlot" .. cfg.slot
        -- user-editable macro title (falls back to the built-in default)
        cfg.defaultMacroName = cfg.macroName
        local custom = cfg.key and macroNames[cfg.key]
        if type(custom) == "string" and custom ~= "" then
            cfg.macroName = custom
        end
        out[#out + 1] = cfg
    end
    if usePreset ~= false then
        for _, p in ipairs(presets or {}) do
            push(p)
        end
    end
    for _, def in ipairs(customSlots or {}) do
        push(NS.BuildCustomConfig(def))
    end
    return out
end

-- Per-slot comment tag embedded in macro bodies so slots stay uniquely identifiable
-- even when multiple macros share the same title (e.g. " " to hide action-bar text).
function NS.MacroTag(key)
    return "#FS:" .. tostring(key)
end

function NS.ExtractMacroTag(body)
    if type(body) ~= "string" then
        return nil
    end
    for line in body:gmatch("[^\r\n]+") do
        local tag = line:match("^#FS:(.+)$")
        if tag then
            return tag
        end
    end
    return nil
end

-- Build the Blizzard macro body for a resolved slot action.
-- Returns nil when kind == "pending" so an existing macro keeps its last valid body until item data arrives.
function NS.BuildMacroBody(cfg, kind, id, spellSpec)
    local body
    if kind == "item" and id then
        local useLine
        if cfg and cfg.useMacroTemplate then
            useLine = string.format(cfg.useMacroTemplate, id)
        else
            useLine = "/use item:" .. tostring(id)
        end
        body = "#showtooltip item:" .. tostring(id) .. "\n" .. useLine
    elseif kind == "spell" and spellSpec and spellSpec ~= "" then
        body = "#showtooltip " .. spellSpec .. "\n/cast " .. spellSpec
    elseif kind == "pending" then
        return nil
    else
        body = "#showtooltip"
    end
    if cfg and cfg.key then
        return body .. "\n" .. NS.MacroTag(cfg.key)
    end
    return body == "#showtooltip" and "#showtooltip\n" or body
end
