local ADDON_NAME, NS = ...

-- Keybinding localization strings (provisioned for NS.MAX_SLOTS generic slots)
BINDING_HEADER_FOREVERSUPPLY = "ForeverSupply 智能补给"
for i = 1, NS.MAX_SLOTS do
    _G["BINDING_NAME_CLICK ForeverSupplySlot" .. i .. ":LeftButton"] = "补给栏位 " .. i
end

local DEFAULT_ICON = 134400
local MACRO_ICON = "INV_MISC_QUESTIONMARK"

local DEFAULTS = {
    shown = true,
    locked = true,
    autoMacro = true,
    usePreset = true,        -- enable the class preset slots (Mage food/water, Warlock stones)
    showCaption = true,
    scale = 1.0,
    iconSize = 48,
    spacing = 12,
    point = "CENTER",
    relPoint = "CENTER",
    x = 0,
    y = -155,
    showMinimapButton = true,
    minimapAngle = 220,
    customSlots = {},
    macroNames = {},         -- slotKey -> user-edited macro title
    nextSlotId = 1,
    debug = false,
}

-- Print helpers
function NS.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ccff[ForeverSupply]|r " .. tostring(msg))
    elseif print then
        print("[ForeverSupply] " .. tostring(msg))
    end
end

function NS.Debug(msg)
    if NS.db and NS.db.debug then
        if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
            DEFAULT_CHAT_FRAME:AddMessage("|cff9999ff[ForeverSupply Debug]|r " .. tostring(msg))
        elseif print then
            print("[ForeverSupply Debug] " .. tostring(msg))
        end
    end
end

-- Safe helpers for 12.x / Forever (Interface 16001) Secret Values & API compatibility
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

local function GetBagItemCount(itemID)
    if C_Item and C_Item.GetItemCount then
        local ok, n = pcall(C_Item.GetItemCount, itemID, false, false, false, false)
        if ok and type(n) == "number" and not IsSecret(n) then
            return n
        end
    end
    if GetItemCount then
        local ok, n = pcall(GetItemCount, itemID, false)
        if ok and type(n) == "number" and not IsSecret(n) then
            return n
        end
    end
    return 0
end

local function GetItemRequiredLevel(itemID)
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not fn then
        return nil
    end
    local ok, name, _, _, _, reqLevel = pcall(fn, itemID)
    if ok and name ~= nil and not IsSecret(name) then
        if reqLevel ~= nil and not IsSecret(reqLevel) then
            return reqLevel
        end
        return 0
    end
    return nil
end

local function RequestItemData(itemID)
    if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end
end
NS.RequestItemData = RequestItemData

local function GetItemIconSafe(itemID)
    local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if fn then
        local ok, tex = pcall(fn, itemID)
        if ok and tex and not IsSecret(tex) then
            return tex
        end
    end
    return DEFAULT_ICON
end
NS.GetItemIconSafe = GetItemIconSafe

local function GetItemNameSafe(itemID)
    if C_Item and C_Item.GetItemNameByID then
        local ok, name = pcall(C_Item.GetItemNameByID, itemID)
        if ok and name and not IsSecret(name) then
            return name
        end
    end
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if fn then
        local ok, name = pcall(fn, itemID)
        if ok and name and not IsSecret(name) then
            return name
        end
    end
    return nil
end
NS.GetItemNameSafe = GetItemNameSafe

local function GetSpellTextureSafe(spellID)
    local fn = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
    if fn then
        local ok, tex = pcall(fn, spellID)
        if ok and tex and not IsSecret(tex) then
            return tex
        end
    end
    return DEFAULT_ICON
end
NS.GetSpellTextureSafe = GetSpellTextureSafe

local function GetSpellNameSafe(spellID)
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
NS.GetSpellNameSafe = GetSpellNameSafe

-- Does this item ID exist in the client database? (works for uncached items)
function NS.IsValidItemID(itemID)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not fn then
        return true
    end
    local ok, id = pcall(fn, itemID)
    return ok and id ~= nil
end

function NS.IsValidSpellID(spellID)
    return GetSpellNameSafe(spellID) ~= nil
end

local spellDataRequested = {}

local function GetSpellSubtextSafe(spellID)
    if C_Spell and C_Spell.GetSpellSubtext then
        local ok, sub = pcall(C_Spell.GetSpellSubtext, spellID)
        if ok and not IsSecret(sub) then
            if type(sub) == "string" then
                return sub, false
            end
            if not spellDataRequested[spellID] and C_Spell.RequestLoadSpellData then
                spellDataRequested[spellID] = true
                pcall(C_Spell.RequestLoadSpellData, spellID)
                return nil, true
            end
            return nil, false
        end
    end
    if GetSpellSubtext then
        local ok, sub = pcall(GetSpellSubtext, spellID)
        if ok and type(sub) == "string" and not IsSecret(sub) then
            return sub, false
        end
    end
    return nil, false
end

local function GetMacroSpellSpec(spellID)
    local name = GetSpellNameSafe(spellID)
    if not name or name == "" then
        return nil, false
    end
    local subtext, requested = GetSpellSubtextSafe(spellID)
    if subtext and subtext ~= "" and not name:find(subtext, 1, true) then
        return name .. "(" .. subtext .. ")", requested
    end
    return name, requested
end

local function IsSpellLearned(spellID)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, known = pcall(C_SpellBook.IsSpellKnown, spellID)
        if ok and known then
            return true
        end
    end
    if IsPlayerSpell then
        local ok, known = pcall(IsPlayerSpell, spellID)
        if ok and known then
            return true
        end
    end
    if IsSpellKnown then
        local ok, known = pcall(IsSpellKnown, spellID)
        if ok and known then
            return true
        end
    end
    return false
end

local function GetItemCooldownSafe(itemID)
    local fn = (C_Container and C_Container.GetItemCooldown)
        or (C_Item and C_Item.GetItemCooldown)
        or GetItemCooldown
    if not fn then
        return nil, nil, 0
    end
    local ok, startTime, duration, enable = pcall(fn, itemID)
    if not ok then
        return nil, nil, 0
    end
    return startTime, duration, enable
end

local function GetSpellCooldownSafe(spellID)
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
        if ok and type(info) == "table" then
            return info.startTime, info.duration, info.isEnabled and 1 or 0
        end
    end
    if GetSpellCooldown then
        local ok, startTime, duration, enable = pcall(GetSpellCooldown, spellID)
        if ok then
            return startTime, duration, enable
        end
    end
    return nil, nil, 0
end

local function ApplyCooldown(cooldownFrame, startTime, duration, enable)
    if not cooldownFrame then
        return
    end
    if IsSecret(startTime) or IsSecret(duration) then
        pcall(cooldownFrame.SetCooldown, cooldownFrame, startTime, duration)
        return
    end
    if enable ~= 0 and startTime and duration and startTime > 0 and duration > 0 then
        pcall(cooldownFrame.SetCooldown, cooldownFrame, startTime, duration)
    elseif cooldownFrame.Clear then
        pcall(cooldownFrame.Clear, cooldownFrame)
    end
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
local _, PLAYER_CLASS = UnitClass("player")
local PRESETS = (PLAYER_CLASS and NS.CLASS_SLOTS and NS.CLASS_SLOTS[PLAYER_CLASS]) or {}
NS.PLAYER_CLASS = PLAYER_CLASS
NS.HAS_PRESETS = #PRESETS > 0

NS.db = nil
NS.buttons = {}
NS.slotConfigs = {}
NS.anchor = nil
NS.dragHandle = nil
NS.pendingRefresh = false
NS.layoutDirty = true
NS.macrosReady = false
NS.macroFullWarned = false
NS.macroCreatedHintShown = false
NS.pendingDeleteMacros = {}

local isSyncingMacros = false

local function DeepCopy(v)
    if type(v) ~= "table" then
        return v
    end
    local out = {}
    for k, x in pairs(v) do
        out[k] = DeepCopy(x)
    end
    return out
end

local function InitDB()
    if type(ForeverSupplyDB) ~= "table" then
        ForeverSupplyDB = {}
    end
    for k, v in pairs(DEFAULTS) do
        if ForeverSupplyDB[k] == nil then
            ForeverSupplyDB[k] = DeepCopy(v)
        end
    end
    ForeverSupplyDB.customSlots = NS.SanitizeCustomSlots(ForeverSupplyDB.customSlots)
    ForeverSupplyDB.macroNames = NS.SanitizeMacroNames(ForeverSupplyDB.macroNames)
    local maxId = 0
    for _, def in ipairs(ForeverSupplyDB.customSlots) do
        if def.id > maxId then
            maxId = def.id
        end
    end
    if type(ForeverSupplyDB.nextSlotId) ~= "number" or ForeverSupplyDB.nextSlotId <= maxId then
        ForeverSupplyDB.nextSlotId = maxId + 1
    end
    NS.db = ForeverSupplyDB
    return NS.db
end
NS.InitDB = InitDB

local function SpellIDByName(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and info and not IsSecret(info) then return info.spellID end
    end
    if GetSpellInfo then
        local ok, _, _, _, _, _, _, id = pcall(GetSpellInfo, name)
        if ok then return id end
    end
end

-- Scan once per refresh, only for slots that use item names. Keep distinct
-- IDs for same-name variants so the normal level checks still apply.
local pendingNames = {}
local function IndexBagNames()
    local sizes = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local itemAt = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
    local index, seen = {}, {}
    if not sizes or not itemAt then return index end
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        for slot = 1, sizes(bag) or 0 do
            local id = itemAt(bag, slot)
            if not IsSecret(id) and id and not seen[id] then
                seen[id] = true
                local name = GetItemNameSafe(id)
                if name then
                    local ids = index[name] or {}
                    ids[#ids + 1] = id
                    index[name] = ids
                else
                    pendingNames[id] = true
                    RequestItemData(id)
                end
            end
        end
    end
    return index
end

local function ComputeSlotConfigs()
    NS.slotConfigs = NS.BuildSlotList(PRESETS, NS.db.usePreset, NS.db.customSlots, NS.MAX_SLOTS, NS.db.macroNames)
    pendingNames = {}
    local bags
    for _, cfg in ipairs(NS.slotConfigs) do
        if cfg.custom then
            for _, row in ipairs(cfg.rows) do
                if row.kind == "spell" then
                    local id = SpellIDByName(row.name)
                    if not IsSecret(id) and type(id) == "number" then row.spell = id end
                elseif row.kind == "item" then
                    bags = bags or IndexBagNames()
                    row.items = bags[row.name]
                end
            end
        end
    end
    return NS.slotConfigs
end

---------------------------------------------------------------------------
-- Cooldowns
---------------------------------------------------------------------------
local function UpdateButtonCooldown(button)
    if not button or not button.cooldown then
        return
    end
    if button.kind == "item" and button.actionID then
        local startTime, duration, enable = GetItemCooldownSafe(button.actionID)
        ApplyCooldown(button.cooldown, startTime, duration, enable)
    elseif button.kind == "spell" and button.actionID then
        local startTime, duration, enable = GetSpellCooldownSafe(button.actionID)
        ApplyCooldown(button.cooldown, startTime, duration, enable)
    elseif button.cooldown.Clear then
        pcall(button.cooldown.Clear, button.cooldown)
    end
end

local function UpdateAllCooldowns()
    for _, button in ipairs(NS.buttons) do
        UpdateButtonCooldown(button)
    end
end

---------------------------------------------------------------------------
-- Anchor / layout (all protected operations are out-of-combat only)
---------------------------------------------------------------------------
local function UpdateDragHandleVisibility(inCombat)
    if not NS.dragHandle or not NS.db then
        return
    end
    local lockedByCombat = inCombat or InCombatLockdown()
    if NS.db.shown and not NS.db.locked and not lockedByCombat and #NS.slotConfigs > 0 then
        NS.dragHandle:Show()
    else
        NS.dragHandle:Hide()
    end
end

local function ApplyAnchorLayout()
    if not NS.anchor or not NS.db then
        return false
    end
    if InCombatLockdown() then
        NS.layoutDirty = true
        return false
    end
    NS.layoutDirty = false
    local n = #NS.slotConfigs
    local size = NS.db.iconSize or 48
    local gap = NS.db.spacing or 12
    local scale = NS.db.scale or 1.0
    local width = math.max(size, n * size + math.max(n - 1, 0) * gap)

    NS.anchor:SetSize(width, size)
    NS.anchor:ClearAllPoints()
    NS.anchor:SetPoint(NS.db.point, UIParent, NS.db.relPoint, NS.db.x, NS.db.y)
    NS.anchor:SetScale(scale)
    if NS.dragHandle then
        NS.dragHandle:SetSize(width, 16)
        NS.dragHandle:SetScale(scale)
    end

    for i, button in ipairs(NS.buttons) do
        if i <= n then
            button:SetSize(size, size)
            button:ClearAllPoints()
            button:SetPoint("LEFT", NS.anchor, "LEFT", (i - 1) * (size + gap), 0)
            button:Show()
        else
            button:Hide()
        end
        if button.caption and button.caption.SetShown then
            button.caption:SetShown(NS.db.showCaption ~= false)
        end
    end

    if NS.db.shown and n > 0 then
        NS.anchor:Show()
    else
        NS.anchor:Hide()
    end
    UpdateDragHandleVisibility(false)
    return true
end

local function CreateAnchor()
    local anchor = CreateFrame("Frame", "ForeverSupplyAnchor", UIParent)
    anchor:SetSize(48, 48)
    anchor:SetPoint(DEFAULTS.point, UIParent, DEFAULTS.relPoint, DEFAULTS.x, DEFAULTS.y)
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    NS.anchor = anchor

    -- Non-secure drag handle shown only when unlocked and out of combat
    local handle = CreateFrame("Frame", "ForeverSupplyDragHandle", UIParent)
    handle:SetSize(108, 16)
    handle:SetPoint("BOTTOM", anchor, "TOP", 0, 4)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")

    local bg = handle:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.1, 0.35, 0.55, 0.85)

    local label = handle:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER")
    label:SetText("拖动移动")

    handle:SetScript("OnDragStart", function()
        if InCombatLockdown() or (NS.db and NS.db.locked) then
            return
        end
        anchor:StartMoving()
    end)

    handle:SetScript("OnDragStop", function()
        if InCombatLockdown() then
            return
        end
        anchor:StopMovingOrSizing()
        local point, _, relPoint, x, y = anchor:GetPoint()
        if NS.db and point and relPoint then
            NS.db.point = point
            NS.db.relPoint = relPoint
            NS.db.x = math.floor((x or 0) + 0.5)
            NS.db.y = math.floor((y or 0) + 0.5)
        end
    end)

    handle:Hide()
    NS.dragHandle = handle
    return anchor
end

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------
local function ShowButtonTooltip(button)
    if not GameTooltip or not GameTooltip.SetOwner or not button.cfg then
        return
    end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    if button.kind == "item" and button.actionID and GameTooltip.SetItemByID then
        pcall(GameTooltip.SetItemByID, GameTooltip, button.actionID)
    elseif button.kind == "spell" and button.actionID and GameTooltip.SetSpellByID then
        pcall(GameTooltip.SetSpellByID, GameTooltip, button.actionID)
    else
        GameTooltip:SetText(button.cfg.createLabel or "补给")
        if button.kind == "pending" then
            GameTooltip:AddLine("物品数据读取中...", 0.8, 0.8, 0.8)
        else
            GameTooltip:AddLine("尚未学习对应技能且背包无可用库存", 0.8, 0.4, 0.4)
        end
    end
    if button.cfg.tooltipHint and button.kind == "item" then
        GameTooltip:AddLine(button.cfg.tooltipHint, 0.4, 0.85, 1.0, true)
    end
    if button.missingReagent then
        GameTooltip:AddLine("背包中缺少灵魂碎片", 1.0, 0.35, 0.35)
    end
    if NS.db and NS.db.autoMacro and button.cfg.macroName then
        GameTooltip:AddLine("原生技能栏宏: " .. button.cfg.macroName .. "（/fsupply grab " .. tostring(button.cfg.slot) .. "）", 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
end

local function CreateSupplyButton(index)
    local name = "ForeverSupplySlot" .. index
    local button = CreateFrame("Button", name, NS.anchor, "SecureActionButtonTemplate")
    button:SetSize(48, 48)
    button:SetPoint("LEFT", NS.anchor, "LEFT", 0, 0)
    -- Match ActionButtonUseKeyDown cleanly (single trigger per press)
    button:RegisterForClicks("AnyDown", "AnyUp")

    local border = button:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0, 0, 0, 0.85)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    if icon.SetTexCoord then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    button.icon = icon

    if button.SetHighlightTexture then
        button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    end

    local cooldown = CreateFrame("Cooldown", name .. "Cooldown", button, "CooldownFrameTemplate")
    cooldown:SetAllPoints()
    button.cooldown = cooldown

    local caption = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    caption:SetPoint("TOP", button, "BOTTOM", 0, -3)
    button.caption = caption

    button:SetScript("OnEnter", ShowButtonTooltip)
    button:SetScript("OnLeave", function()
        if GameTooltip and GameTooltip.Hide then
            GameTooltip:Hide()
        end
    end)

    button.cfg = nil
    button.kind = "none"
    button.actionID = nil
    button.pending = nil
    button.pendingSpell = nil
    button.missingReagent = false
    button.macroIndex = nil
    button.macroState = "waiting"
    button.status = "-"
    return button
end

local function ClearButton(button)
    button:SetAttribute("type", nil)
    button:SetAttribute("item", nil)
    button:SetAttribute("spell", nil)
    button:SetAttribute("macrotext", nil)
    button.cfg = nil
    button.kind = "none"
    button.actionID = nil
    button.pending = nil
    button.pendingSpell = nil
    button.macroIndex = nil
    button.status = "-"
    if button.cooldown and button.cooldown.Clear then
        pcall(button.cooldown.Clear, button.cooldown)
    end
end

local function FindSlotMacroIndex(key, nameHint)
    if not (GetMacroInfo and GetNumMacros) then
        return 0
    end
    local charStart = (MAX_ACCOUNT_MACROS or 120) + 1
    local _, numChar = GetNumMacros()
    local scanLimit = math.max(MAX_CHARACTER_MACROS or 18, numChar or 0)
    local legacyIdx = 0

    for idx = charStart, charStart + scanLimit - 1 do
        local name, _, body = GetMacroInfo(idx)
        if name then
            local tag = NS.ExtractMacroTag(body)
            if key and tag == key then
                return idx
            end
            if legacyIdx == 0 and nameHint and name == nameHint and not tag
                and type(body) == "string" and body:find("^#showtooltip") then
                legacyIdx = idx
            end
        end
    end
    return legacyIdx
end

local function SyncSlotMacro(button)
    local cfg = button.cfg
    if not cfg or not cfg.macroName then
        return false
    end
    if not NS.db or not NS.db.autoMacro then
        button.macroState = "off"
        return false
    end
    if InCombatLockdown() then
        NS.pendingRefresh = true
        return false
    end
    if not NS.macrosReady then
        button.macroState = "waiting"
        return false
    end
    if not (CreateMacro and EditMacro and GetMacroInfo and GetNumMacros) then
        button.macroState = "unavailable"
        return false
    end

    local spellSpec
    button.pendingSpell = nil
    if button.kind == "spell" and button.actionID then
        local requested
        spellSpec, requested = GetMacroSpellSpec(button.actionID)
        if requested then
            button.pendingSpell = button.actionID
        end
    end

    local newBody = NS.BuildMacroBody(cfg, button.kind, button.actionID, spellSpec)
    local created = false

    isSyncingMacros = true
    local ok, err = pcall(function()
        local idx = FindSlotMacroIndex(cfg.key, cfg.macroName)
        if idx == 0 then
            local _, numChar = GetNumMacros()
            local maxChar = MAX_CHARACTER_MACROS or 18
            if (numChar or 0) >= maxChar then
                button.macroIndex = nil
                button.macroState = "full"
                if not NS.macroFullWarned then
                    NS.macroFullWarned = true
                    NS.Print("|cffffaa00角色专用宏已满（" .. tostring(numChar) .. "/" .. tostring(maxChar)
                        .. "），无法自动创建 [" .. cfg.macroName .. "]。请删除几个角色宏后输入 /fsupply macro 重试。|r")
                end
                return
            end
            local initialBody = newBody or NS.BuildMacroBody(cfg, "none")
            idx = CreateMacro(cfg.macroName, MACRO_ICON, initialBody, true)
            created = idx and idx > 0
            button.macroIndex = idx
            button.macroState = created and "ok" or "error"
            return
        end

        button.macroIndex = idx
        button.macroState = "ok"
        if newBody ~= nil then
            local _, _, existingBody = GetMacroInfo(idx)
            if existingBody ~= newBody then
                EditMacro(idx, nil, nil, newBody)
            end
        end
    end)
    isSyncingMacros = false

    if not ok then
        button.macroState = "error"
        NS.Debug("同步宏 [" .. cfg.macroName .. "] 失败: " .. tostring(err))
        return false
    end
    return created
end

local function ProcessPendingMacroDeletes()
    if #NS.pendingDeleteMacros == 0 or InCombatLockdown() or not NS.macrosReady then
        return
    end
    if not (GetMacroInfo and GetNumMacros and DeleteMacro) then
        NS.pendingDeleteMacros = {}
        return
    end
    isSyncingMacros = true
    for _, entry in ipairs(NS.pendingDeleteMacros) do
        local key = type(entry) == "table" and entry.key or nil
        local name = type(entry) == "table" and entry.name or entry
        local idx = FindSlotMacroIndex(key, name)
        if idx > 0 then
            pcall(DeleteMacro, idx)
        end
    end
    isSyncingMacros = false
    NS.pendingDeleteMacros = {}
end

local function FormatItemCaption(cfg, n)
    if cfg.showCount == "always" or (cfg.showCount == "multi" and n and n > 1) then
        return cfg.useLabel .. " " .. tostring(n)
    end
    return cfg.useLabel
end

local function UpdateButton(button)
    local cfg = button.cfg
    local kind, id, n = NS.Resolve(cfg.rows, GetBagItemCount, IsSpellLearned, GetItemRequiredLevel)

    -- Clear previous secure attributes before setting new ones
    button:SetAttribute("type", nil)
    button:SetAttribute("item", nil)
    button:SetAttribute("spell", nil)
    button:SetAttribute("macrotext", nil)

    local caption = cfg.noneLabel or "未学"
    local icon = DEFAULT_ICON
    local desaturated = true
    local missingReagent = false

    if kind == "item" then
        if cfg.useMacroTemplate then
            button:SetAttribute("type", "macro")
            button:SetAttribute("macrotext", string.format(cfg.useMacroTemplate, id))
        else
            button:SetAttribute("type", "item")
            button:SetAttribute("item", "item:" .. id)
        end
        icon = GetItemIconSafe(id)
        caption = FormatItemCaption(cfg, n)
        desaturated = false
    elseif kind == "spell" then
        button:SetAttribute("type", "spell")
        button:SetAttribute("spell", id)
        icon = GetSpellTextureSafe(id)
        if cfg.reagentItemID and GetBagItemCount(cfg.reagentItemID) <= 0 then
            caption = "|cffff6666" .. cfg.createLabel .. "(缺片)|r"
            desaturated = true
            missingReagent = true
        else
            caption = cfg.createLabel
            desaturated = false
        end
    elseif kind == "pending" then
        caption = "读取中"
        RequestItemData(id)
    end

    button.icon:SetTexture(icon or DEFAULT_ICON)
    if button.icon.SetDesaturated then
        button.icon:SetDesaturated(desaturated)
    end
    button.caption:SetText(caption)

    button.kind = kind
    button.actionID = (kind == "item" or kind == "spell") and id or nil
    button.pending = (kind == "pending") and id or nil
    button.missingReagent = missingReagent

    local resolvedName
    if kind == "item" then
        resolvedName = GetItemNameSafe(id)
    elseif kind == "spell" then
        resolvedName = GetSpellNameSafe(id)
    end
    local plainCaption = caption:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    button.status = plainCaption
        .. " [" .. kind .. " " .. tostring(id or "-") .. "]"
        .. (resolvedName and (" " .. resolvedName) or "")

    UpdateButtonCooldown(button)
end

function NS.Refresh()
    if InCombatLockdown() then
        NS.pendingRefresh = true
        NS.Debug("战斗锁定中，已延迟至脱战后刷新。")
        return
    end
    NS.pendingRefresh = false

    if not NS.db then
        InitDB()
    end
    ComputeSlotConfigs()
    local n = #NS.slotConfigs

    if not NS.anchor then
        CreateAnchor()
        NS.layoutDirty = true
    end
    for i = #NS.buttons + 1, n do
        NS.buttons[i] = CreateSupplyButton(i)
        NS.layoutDirty = true
    end
    if NS.layoutDirty then
        -- configs must be assigned first so layout can size to the final slot count
        ApplyAnchorLayout()
    end

    local createdAny = false
    local createdNames = {}
    for i, button in ipairs(NS.buttons) do
        if i <= n then
            button.cfg = NS.slotConfigs[i]
            UpdateButton(button)
            if SyncSlotMacro(button) then
                createdAny = true
                createdNames[#createdNames + 1] = "[" .. button.cfg.macroName .. "]"
            end
        else
            ClearButton(button)
        end
    end
    ProcessPendingMacroDeletes()

    if createdAny and not NS.macroCreatedHintShown then
        NS.macroCreatedHintShown = true
        NS.Print("已自动创建角色宏 " .. table.concat(createdNames, "、")
            .. "，可在 /macro「角色专用宏」拖入原生技能栏（或输入 /fsupply grab <栏位> 直接抓取）；拖完后可用 /fsupply hide 隐藏悬浮按钮。")
    end
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow()
    end
end

---------------------------------------------------------------------------
-- Public mutators (shared by the config dialog, minimap button and slash commands)
---------------------------------------------------------------------------
local COMBAT_MSG = "战斗中无法修改栏位，请脱战后再试"
local LAYOUT_KEYS = {
    shown = true, locked = true, scale = true, iconSize = true, spacing = true,
    showCaption = true, usePreset = true,
}

-- Returns ok, note. note is a short suffix explaining deferred effects.
function NS.SetOption(key, value)
    if not NS.db then
        InitDB()
    end
    if key == "macroRetry" then
        -- transient action (not persisted): re-arm the "macro slots full" warning and resync
        NS.macroFullWarned = false
        NS.Refresh()
        return true, nil
    end
    if key == "usePreset" and InCombatLockdown() then
        return false, COMBAT_MSG
    end
    NS.db[key] = value
    if LAYOUT_KEYS[key] then
        NS.layoutDirty = true
    end
    if key == "showMinimapButton" and NS.UpdateMinimapButtonVisibility then
        NS.UpdateMinimapButtonVisibility()
    end
    NS.Refresh()
    if InCombatLockdown() and (LAYOUT_KEYS[key] or key == "autoMacro") then
        return true, "（战斗中，脱战后生效）"
    end
    return true, nil
end

local function CountSlotsAfter(extraCustom)
    local count = NS.db.usePreset and #PRESETS or 0
    return count + #NS.db.customSlots + (extraCustom or 0)
end

local function ValidateSlotInput(name, entries, ignoreId)
    name = tostring(name or ""):match("^%s*(.-)%s*$")
    if name == "" then
        return nil, "请填写栏位名称"
    end
    if #name > NS.MAX_NAME_BYTES then
        return nil, "名称过长（最多 8 个汉字或 24 个字母）"
    end
    if type(entries) ~= "table" or #entries == 0 then
        return nil, "请至少添加 1 个物品或技能条目"
    end
    local cleaned = NS.SanitizeCustomSlots({ { id = 1, name = name, entries = entries } })
    if #cleaned == 0 or #cleaned[1].entries == 0 then
        return nil, "条目无效"
    end
    return name, nil, cleaned[1].entries
end

function NS.AddCustomSlot(name, entries)
    if InCombatLockdown() then
        return false, COMBAT_MSG
    end
    if not NS.db then
        InitDB()
    end
    if CountSlotsAfter(1) > NS.MAX_SLOTS then
        return false, "栏位已达上限（" .. NS.MAX_SLOTS .. " 个），请先删除一个"
    end
    local cleanName, err, cleanEntries = ValidateSlotInput(name, entries)
    if not cleanName then
        return false, err
    end
    local id = NS.db.nextSlotId
    NS.db.nextSlotId = id + 1
    NS.db.customSlots[#NS.db.customSlots + 1] = { id = id, name = cleanName, entries = cleanEntries }
    NS.layoutDirty = true
    NS.Refresh()
    return true, "已创建栏位「" .. cleanName .. "」", id
end

function NS.UpdateCustomSlot(id, name, entries)
    if InCombatLockdown() then
        return false, COMBAT_MSG
    end
    if not NS.db then
        InitDB()
    end
    for _, def in ipairs(NS.db.customSlots) do
        if def.id == id then
            local cleanName, err, cleanEntries = ValidateSlotInput(name, entries)
            if not cleanName then
                return false, err
            end
            def.name = cleanName
            def.entries = cleanEntries
            NS.layoutDirty = true
            NS.Refresh()
            return true, "已保存栏位「" .. cleanName .. "」"
        end
    end
    return false, "栏位不存在"
end

function NS.RemoveCustomSlot(id)
    if InCombatLockdown() then
        return false, COMBAT_MSG
    end
    if not NS.db then
        InitDB()
    end
    for i, def in ipairs(NS.db.customSlots) do
        if def.id == id then
            table.remove(NS.db.customSlots, i)
            local key = "custom" .. id
            NS.pendingDeleteMacros[#NS.pendingDeleteMacros + 1] = {
                key = key,
                name = NS.db.macroNames[key] or ("FS_自定义" .. id),
            }
            NS.db.macroNames[key] = nil
            NS.layoutDirty = true
            NS.Refresh()
            return true, "已删除栏位「" .. def.name .. "」"
        end
    end
    return false, "栏位不存在"
end

function NS.MoveCustomSlot(id, delta)
    if InCombatLockdown() then
        return false, COMBAT_MSG
    end
    if not NS.db then
        InitDB()
    end
    for i, def in ipairs(NS.db.customSlots) do
        if def.id == id then
            local j = i + delta
            if j < 1 or j > #NS.db.customSlots then
                return false, nil
            end
            NS.db.customSlots[i], NS.db.customSlots[j] = NS.db.customSlots[j], NS.db.customSlots[i]
            NS.layoutDirty = true
            NS.Refresh()
            return true, nil
        end
    end
    return false, nil
end

-- Rename the character macro behind slot #slotIndex. Empty text restores the default title.
-- Duplicate titles (including single-space " " across multiple slots) are allowed because
-- each slot's macro is tracked by its embedded #FS:<key> body tag.
function NS.RenameSlotMacro(slotIndex, newName)
    if InCombatLockdown() then
        return false, COMBAT_MSG
    end
    if not NS.db then
        InitDB()
    end
    local cfg = NS.slotConfigs[tonumber(slotIndex) or 0]
    if not cfg then
        return false, "栏位不存在"
    end
    newName = tostring(newName or "")
    if newName ~= " " then
        newName = newName:match("^%s*(.-)%s*$")
    end
    if newName == "" then
        newName = cfg.defaultMacroName or cfg.macroName
    end
    if NS.CountChars(newName) > NS.MAX_MACRO_NAME_CHARS then
        return false, "宏标题过长（最多 " .. NS.MAX_MACRO_NAME_CHARS .. " 个字符）"
    end
    local old = cfg.macroName
    if newName == old then
        return true, nil
    end
    local oldIdx = FindSlotMacroIndex(cfg.key, old)
    if oldIdx > 0 and EditMacro then
        local _, _, existingBody = GetMacroInfo and GetMacroInfo(oldIdx)
        local taggedBody
        if existingBody and NS.ExtractMacroTag(existingBody) ~= cfg.key then
            taggedBody = existingBody:gsub("%s+$", "") .. "\n" .. NS.MacroTag(cfg.key)
        end
        isSyncingMacros = true
        local ok = pcall(EditMacro, oldIdx, newName, nil, taggedBody)
        isSyncingMacros = false
        if not ok then
            return false, "重命名失败"
        end
    end
    if newName == cfg.defaultMacroName then
        NS.db.macroNames[cfg.key] = nil
    else
        NS.db.macroNames[cfg.key] = newName
    end
    NS.Refresh()
    return true, "宏标题已改为 [" .. newName .. "]"
end

function NS.GetCustomSlot(id)
    if not NS.db then
        return nil
    end
    for _, def in ipairs(NS.db.customSlots) do
        if def.id == id then
            return def
        end
    end
end

function NS.GrabSlotMacro(slotNum)
    if InCombatLockdown() then
        NS.Print("战斗中无法抓取宏，请脱战后再执行。")
        return false
    end
    if not NS.db then
        InitDB()
    end
    local idxNum = tonumber(slotNum)
    if not idxNum or not NS.slotConfigs[idxNum] then
        NS.Print("用法: /fsupply grab <栏位序号>（可用 /fsupply 查看栏位）")
        return false
    end
    NS.db.autoMacro = true
    NS.macrosReady = true
    NS.macroFullWarned = false
    NS.Refresh()

    local button = NS.buttons[idxNum]
    local cfg = NS.slotConfigs[idxNum]
    local macroIndex = FindSlotMacroIndex(cfg.key, cfg.macroName)
    if macroIndex == 0 and button and button.macroIndex then
        macroIndex = button.macroIndex
    end
    if macroIndex and macroIndex > 0 and PickupMacro then
        local ok = pcall(PickupMacro, macroIndex)
        if ok then
            NS.Print("已抓取角色宏 [" .. cfg.macroName .. "]，请点击任意原生技能栏格子放置。")
            return true
        end
    end
    NS.Print("未能抓取角色宏 [" .. cfg.macroName .. "]，请检查 /macro 角色专用宏是否有空位。")
    return false
end

---------------------------------------------------------------------------
-- Events (registered for every class: custom slots are class independent)
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame", "ForeverSupplyEventFrame")
NS.eventFrame = eventFrame
for _, event in ipairs({
    "ADDON_LOADED",
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "UPDATE_MACROS",
    "BAG_UPDATE_DELAYED",
    "BAG_UPDATE_COOLDOWN",
    "SPELLS_CHANGED",
    "SPELL_UPDATE_COOLDOWN",
    "SPELL_DATA_LOAD_RESULT",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "GET_ITEM_INFO_RECEIVED",
    "PLAYER_LEVEL_UP",
}) do
    eventFrame:RegisterEvent(event)
end

local function AnyButtonMatches(field, id)
    for _, button in ipairs(NS.buttons) do
        if button[field] == id then
            return true
        end
    end
    return false
end

eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then
            return
        end
        InitDB()
        if IsLoggedIn and IsLoggedIn() then
            NS.Refresh()
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        NS.macrosReady = true
        NS.Refresh()
    elseif event == "UPDATE_MACROS" then
        if isSyncingMacros then
            return
        end
        if not NS.macrosReady then
            NS.macrosReady = true
            if not IsLoggedIn or IsLoggedIn() then
                NS.Refresh()
            end
        end
    elseif event == "BAG_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN" then
        UpdateAllCooldowns()
    elseif event == "PLAYER_REGEN_DISABLED" then
        UpdateDragHandleVisibility(true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        UpdateDragHandleVisibility(false)
        if NS.db then
            NS.Refresh()
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if arg2 and (pendingNames[arg1] or AnyButtonMatches("pending", arg1)) then
            NS.Refresh()
        elseif NS.RefreshConfigWindow then
            NS.RefreshConfigWindow()
        end
    elseif event == "SPELL_DATA_LOAD_RESULT" then
        if arg2 and AnyButtonMatches("pendingSpell", arg1) then
            NS.Refresh()
        end
    else
        if NS.db and (not IsLoggedIn or IsLoggedIn()) then
            NS.Refresh()
        end
    end
end)

---------------------------------------------------------------------------
-- Slash commands (/fsupply, alias /wuisupply)
---------------------------------------------------------------------------
local MACRO_STATE_LABELS = {
    ok = "已同步",
    full = "角色宏已满",
    off = "已关闭",
    waiting = "等待加载",
    unavailable = "API不可用",
    error = "同步失败",
}

local function PrintStatus()
    if not NS.db then
        InitDB()
    end
    if not InCombatLockdown() then
        NS.Refresh()
    else
        NS.Print("当前处于战斗锁定中，以下为上次刷新状态（脱战后自动更新）：")
    end
    NS.Print("职业: " .. tostring(PLAYER_CLASS)
        .. " | 预设栏位: " .. (NS.HAS_PRESETS and (NS.db.usePreset and "启用" or "关闭") or "本职业无")
        .. " | 悬浮窗: " .. (NS.db.shown and "显示" or "隐藏")
        .. " | 锁定: " .. (NS.db.locked and "是" or "否")
        .. " | 角色宏同步: " .. (NS.db.autoMacro and "开启" or "关闭")
        .. " | 缩放: " .. string.format("%.2f", NS.db.scale or 1.0))
    if PLAYER_CLASS == "WARLOCK" then
        NS.Print("灵魂碎片库存: " .. tostring(GetBagItemCount(NS.SOUL_SHARD_ITEM_ID)))
    end
    if #NS.slotConfigs == 0 then
        NS.Print("当前没有任何栏位。输入 /fsupply 打开设置窗口，添加自定义栏位（物品/技能优先级列表）。")
        return
    end
    for i, cfg in ipairs(NS.slotConfigs) do
        local button = NS.buttons[i]
        local mState = button and (MACRO_STATE_LABELS[button.macroState] or tostring(button.macroState)) or "-"
        NS.Print("  栏位" .. i .. " " .. (cfg.custom and "[自定义] " or "[预设] ") .. tostring(cfg.macroName)
            .. " / " .. mState .. " -> " .. tostring(button and button.status))
    end
end

local function Suffix(note)
    return note or ""
end

local function HandleSlashCommand(msg)
    local raw = (msg or ""):match("^%s*(.-)%s*$")
    local cmd, arg = raw:match("^(%S+)%s*(.-)$")
    cmd = (cmd or ""):lower()
    arg = arg or ""

    if not NS.db then
        InitDB()
    end

    if cmd == "" or cmd == "config" or cmd == "options" then
        if NS.ToggleConfigWindow then
            NS.ToggleConfigWindow()
        else
            PrintStatus()
        end
    elseif cmd == "status" then
        PrintStatus()
    elseif cmd == "unlock" then
        local _, note = NS.SetOption("locked", false)
        NS.SetOption("shown", true)
        NS.Print("已解锁：脱战时可拖动按钮上方蓝条移动位置，完成后输入 /fsupply lock 锁定。" .. Suffix(note))
    elseif cmd == "lock" then
        local _, note = NS.SetOption("locked", true)
        NS.Print("已锁定按钮位置。" .. Suffix(note))
    elseif cmd == "show" then
        local _, note = NS.SetOption("shown", true)
        NS.Print("已显示补给按钮。" .. Suffix(note))
    elseif cmd == "hide" then
        local _, note = NS.SetOption("shown", false)
        NS.Print("已隐藏补给按钮（已绑定的快捷键与技能栏宏仍可正常使用）。" .. Suffix(note))
    elseif cmd == "scale" then
        local val = tonumber(arg)
        if not val or val < 0.5 or val > 2.0 then
            NS.Print("用法: /fsupply scale <0.5~2.0>")
            return
        end
        local _, note = NS.SetOption("scale", val)
        NS.Print("缩放已设为 " .. string.format("%.2f", val) .. Suffix(note))
    elseif cmd == "reset" then
        for _, key in ipairs({ "point", "relPoint", "x", "y", "scale", "iconSize", "spacing" }) do
            NS.db[key] = DEFAULTS[key]
        end
        NS.db.locked = true
        local _, note = NS.SetOption("shown", true)
        NS.Print("已重置按钮位置、缩放与尺寸。" .. Suffix(note))
    elseif cmd == "grab" or cmd == "pickup" then
        NS.GrabSlotMacro(arg)
    elseif cmd == "macro" then
        if arg:lower() == "off" then
            NS.SetOption("autoMacro", false)
            NS.Print("已关闭角色宏自动同步。")
        else
            NS.macrosReady = true
            local _, note = NS.SetOption("autoMacro", true)
            NS.SetOption("macroRetry", true)
            NS.Print("角色宏已同步。可打开 /macro「角色专用宏」或输入 /fsupply grab <栏位> 放入技能栏。" .. Suffix(note))
        end
    elseif cmd == "rename" then
        local slotArg, nameArg = arg:match("^(%d+)%s*(.-)$")
        if not slotArg then
            NS.Print("用法: /fsupply rename <栏位> <新宏标题>（留空恢复默认）")
            return
        end
        local ok, note = NS.RenameSlotMacro(tonumber(slotArg), nameArg)
        NS.Print(note or (ok and "无变化" or "失败"))
    elseif cmd == "minimap" then
        NS.SetOption("showMinimapButton", not NS.db.showMinimapButton)
        NS.Print("小地图图标已" .. (NS.db.showMinimapButton and "显示" or "隐藏"))
    elseif cmd == "debug" then
        NS.db.debug = not NS.db.debug
        NS.Print("调试日志已" .. (NS.db.debug and "开启" or "关闭"))
    else
        NS.Print("可用命令: /fsupply [config | status | grab <栏位> | rename <栏位> <宏标题> | macro [on|off] | minimap | unlock | lock | show | hide | scale <0.5-2.0> | reset | debug]")
    end
end

SLASH_FOREVERSUPPLY1 = "/fsupply"
SLASH_FOREVERSUPPLY2 = "/wuisupply"
SlashCmdList["FOREVERSUPPLY"] = HandleSlashCommand
