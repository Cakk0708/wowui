local ADDON_NAME, NS = ...

-- Constants
NS.SHOOT_SPELL_ID = 5019
NS.RANGED_SLOT_ID = INVSLOT_RANGED or 18
NS.TARGET_KEY = "PAD3" -- Xbox X button in Blizzard native GamePad mode
NS.TARGET_BUTTON_NAME = "GamepadMainActionBarFramePageUnitTopCenteredAnchorTopBarActionButton5"
NS.SHOOT_STATE_COND = "[nomod,harm,nodead,nooverridebar,novehicleui,nopossessbar] on; off"

NS.ALLOWED_CLASSES = {
    MAGE = true,
    WARLOCK = true,
    PRIEST = true,
}

local DEFAULTS = {
    enabled = true,
    showOverlay = true,
    debug = false,
}

-- Runtime state
NS.db = nil
NS.isActive = false
NS.isAutoShooting = false
NS.pendingRefresh = false
NS.driverRegistered = false

-- Print helpers
function NS.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ccff[ForeverWandX]|r " .. tostring(msg))
end

function NS.Debug(msg)
    if NS.db and NS.db.debug then
        DEFAULT_CHAT_FRAME:AddMessage("|cff9999ff[ForeverWandX Debug]|r " .. tostring(msg))
    end
end

-- API compatibility helpers (12.x / Forever 1.60.x)
function NS.GetShootSpellName()
    if C_Spell and C_Spell.GetSpellName then
        return C_Spell.GetSpellName(NS.SHOOT_SPELL_ID)
    elseif GetSpellInfo then
        return (GetSpellInfo(NS.SHOOT_SPELL_ID))
    end
    return nil
end

function NS.GetShootSpellTexture()
    if C_Spell and C_Spell.GetSpellTexture then
        local tex = C_Spell.GetSpellTexture(NS.SHOOT_SPELL_ID)
        if tex then
            return tex
        end
    elseif GetSpellTexture then
        local tex = GetSpellTexture(NS.SHOOT_SPELL_ID)
        if tex then
            return tex
        end
    end
    return 135468 -- Standard wand shoot icon fallback
end

function NS.IsShootKnown()
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        if C_SpellBook.IsSpellKnown(NS.SHOOT_SPELL_ID) then
            return true
        end
    end
    if IsPlayerSpell and IsPlayerSpell(NS.SHOOT_SPELL_ID) then
        return true
    end
    if IsSpellKnown and IsSpellKnown(NS.SHOOT_SPELL_ID) then
        return true
    end
    return false
end

function NS.HasWandEquipped()
    local itemID = GetInventoryItemID("player", NS.RANGED_SLOT_ID)
    if not itemID then
        return false
    end

    local classID, subClassID
    if C_Item and C_Item.GetItemInfoInstant then
        _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
    elseif GetItemInfoInstant then
        _, _, _, _, _, classID, subClassID = GetItemInfoInstant(itemID)
    end

    -- Enum.ItemClass.Weapon == 2, Enum.ItemWeaponSubclass.Wand == 19
    local weaponClass = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local wandSubClass = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Wand) or 19
    if classID ~= nil and subClassID ~= nil then
        return classID == weaponClass and subClassID == wandSubClass
    end

    -- Fallback: for Mage/Warlock/Priest in Classic/Forever, ranged slot holds wands
    return true
end

function NS.IsAllowedClass()
    local _, classFile = UnitClass("player")
    return classFile ~= nil and NS.ALLOWED_CLASSES[classFile] == true
end

function NS.IsGamePadEnabled()
    if C_GamePad and C_GamePad.IsEnabled then
        return C_GamePad.IsEnabled() and true or false
    end
    if GetCVarBool then
        return GetCVarBool("GamePadEnable") and true or false
    end
    return false
end

function NS.HasAttackableTarget()
    local ok, canAttack = pcall(function()
        if not UnitExists("target") then
            return false
        end
        if UnitIsDeadOrGhost("target") then
            return false
        end
        return UnitCanAttack("player", "target") and true or false
    end)
    return ok and canAttack == true
end

function NS.ShouldActivate()
    if not NS.db or not NS.db.enabled then
        return false, "disabled"
    end
    if not NS.IsAllowedClass() then
        return false, "class"
    end
    if not NS.IsGamePadEnabled() then
        return false, "gamepad_off"
    end
    if not NS.HasWandEquipped() then
        return false, "no_wand"
    end
    if not NS.IsShootKnown() then
        return false, "no_spell"
    end
    local spellName = NS.GetShootSpellName()
    if not spellName or spellName == "" then
        return false, "no_spell_name"
    end
    return true, spellName
end

-- Secure button: casts Shoot (toggle on / toggle off on second press)
local shootButton = CreateFrame("Button", "ForeverWandXShootButton", UIParent, "SecureActionButtonTemplate")
-- Register both Down and Up so SecureActionButtonTemplate honors ActionButtonUseKeyDown
-- and triggers exactly once per press without double-toggling.
shootButton:RegisterForClicks("AnyDown", "AnyUp")
shootButton:SetAttribute("useOnKeyDown", true)
NS.shootButton = shootButton

-- Restricted state handler: securely toggles PAD3 override binding when targeting a living attackable target
local stateHandler = CreateFrame("Frame", "ForeverWandXStateHandler", UIParent, "SecureHandlerStateTemplate")
stateHandler:SetAttribute("fwx_key", NS.TARGET_KEY)
stateHandler:SetAttribute("fwx_button", "ForeverWandXShootButton")
stateHandler:SetAttribute("_onstate-shoot", [[
    if newstate == "on" then
        local key = self:GetAttribute("fwx_key")
        local btn = self:GetAttribute("fwx_button")
        if key and btn then
            self:SetBindingClick(false, key, btn, "LeftButton")
        end
    else
        self:ClearBindings()
    end
]])
NS.stateHandler = stateHandler

-- Forever switches bars without changing the PAD3 binding. ShowHighlight raises
-- the selected bar above its peers. Read the live storage ID on key down only,
-- so a page change or releasing a trigger first cannot redirect the key up.
SecureHandlerWrapScript(shootButton, "PreClick", stateHandler, [[
    if down then
        local level = self:GetFrameRef("topBar"):GetFrameLevel()
        local route = "topBar"
        if self:GetFrameRef("leftBar"):GetFrameLevel() > level then
            route = "leftBar"
        elseif self:GetFrameRef("rightBar"):GetFrameLevel() > level then
            route = "rightBar"
        elseif self:GetFrameRef("bottomBar"):GetFrameLevel() > level then
            route = "bottomBar"
        end
        self:SetAttribute("fwx_route", route)
        if route == "topBar" then
            self:SetAttribute("type", "spell")
        else
            local slot = self:GetFrameRef(route .. "Button"):GetID()
            self:SetAttribute("action", slot)
            self:SetAttribute("type", slot > 0 and "action" or nil)
        end
    end
]])

local watchedPage
local function PrepareBars()
    local page = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
    local bars = page and page.actionBars
    if not bars then return false end
    for _, name in ipairs({"topBar", "leftBar", "rightBar", "bottomBar"}) do
        local bar = bars[name]
        local button = bar and bar.actionButtons and bar.actionButtons[5] -- PAD3 / GAMEPADACTIONBUTTON5
        if not button then return false end
        SecureHandlerSetFrameRef(shootButton, name, bar)
        SecureHandlerSetFrameRef(shootButton, name .. "Button", button)
    end
    if watchedPage ~= page and page.RegisterActiveActionBarUpdatedCallback then
        page:RegisterActiveActionBarUpdatedCallback(function()
            if NS.UpdateOverlay then NS.UpdateOverlay() end
        end, NS)
        watchedPage = page
    end
    return true
end

-- Mirror the secure decision, including modifier changes while the target stays the same.
stateHandler:HookScript("OnAttributeChanged", function(_, name)
    if name == "state-shoot" and NS.UpdateOverlay then
        NS.UpdateOverlay()
    end
end)

function NS.RefreshBindingState()
    if InCombatLockdown() then
        NS.pendingRefresh = true
        NS.Debug("战斗锁定中，已延迟至脱战后刷新。")
        return
    end

    NS.pendingRefresh = false
    local shouldEnable, info = NS.ShouldActivate()

    if shouldEnable and not PrepareBars() then
        shouldEnable, info = false, "gamepad_bars_pending"
    end
    if shouldEnable then
        shootButton:SetAttribute("spell", info)
        if not NS.driverRegistered then
            RegisterStateDriver(stateHandler, "shoot", NS.SHOOT_STATE_COND)
            NS.driverRegistered = true
        end
        NS.isActive = true
        NS.Debug("已激活：选中可攻击目标时 X(PAD3) -> " .. info .. "（否则自动还原）")
    else
        if NS.driverRegistered then
            UnregisterStateDriver(stateHandler, "shoot")
            NS.driverRegistered = false
        end
        ClearOverrideBindings(stateHandler)
        stateHandler:SetAttribute("state-shoot", "off")
        NS.isActive = false
        NS.Debug("已停用（原因: " .. tostring(info) .. "）")
    end

    if NS.UpdateOverlay then
        NS.UpdateOverlay()
    end
end

-- Event driver
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
eventFrame:RegisterEvent("SPELLS_CHANGED")
eventFrame:RegisterEvent("GAME_PAD_ACTIVE_CHANGED")
eventFrame:RegisterEvent("GAME_PAD_CONNECTED")
eventFrame:RegisterEvent("GAME_PAD_DISCONNECTED")
eventFrame:RegisterEvent("CVAR_UPDATE")
eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
eventFrame:RegisterUnitEvent("UNIT_FLAGS", "target")
eventFrame:RegisterUnitEvent("UNIT_FACTION", "target")
eventFrame:RegisterUnitEvent("UNIT_HEALTH", "target")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("START_AUTOREPEAT_SPELL")
eventFrame:RegisterEvent("STOP_AUTOREPEAT_SPELL")
eventFrame:RegisterEvent("UPDATE_OVERRIDE_ACTIONBAR")
eventFrame:RegisterEvent("UPDATE_VEHICLE_ACTIONBAR")
eventFrame:RegisterEvent("UPDATE_POSSESS_BAR")
eventFrame:RegisterEvent("SPELL_UPDATE_COOLDOWN")

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then
            return
        end
        if type(ForeverWandXDB) ~= "table" then
            ForeverWandXDB = {}
        end
        for k, v in pairs(DEFAULTS) do
            if ForeverWandXDB[k] == nil then
                ForeverWandXDB[k] = v
            end
        end
        NS.db = ForeverWandXDB
        NS.RefreshBindingState()

    elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        NS.RefreshBindingState()
        if NS.TryAnchorOverlay then
            NS.TryAnchorOverlay()
        end

    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if arg1 == NS.RANGED_SLOT_ID then
            NS.RefreshBindingState()
        end

    elseif event == "SPELLS_CHANGED" then
        NS.RefreshBindingState()

    elseif event == "GAME_PAD_ACTIVE_CHANGED" or event == "GAME_PAD_CONNECTED" or event == "GAME_PAD_DISCONNECTED" then
        NS.RefreshBindingState()
        if NS.TryAnchorOverlay then
            NS.TryAnchorOverlay()
        end

    elseif event == "CVAR_UPDATE" then
        if arg1 == "GamePadEnable" then
            NS.RefreshBindingState()
        end

    elseif event == "PLAYER_TARGET_CHANGED" then
        NS.Debug("目标变更：可攻击=" .. tostring(NS.HasAttackableTarget()))
        if NS.UpdateOverlay then
            NS.UpdateOverlay()
        end

    elseif event == "UNIT_FLAGS" or event == "UNIT_FACTION" or event == "UNIT_HEALTH" then
        if arg1 == "target" and NS.UpdateOverlay then
            NS.UpdateOverlay()
        end

    elseif event == "PLAYER_REGEN_DISABLED" then
        if NS.UpdateOverlay then
            NS.UpdateOverlay()
        end

    elseif event == "PLAYER_REGEN_ENABLED" then
        NS.isAutoShooting = false
        if NS.pendingRefresh then
            NS.RefreshBindingState()
        elseif NS.UpdateOverlay then
            NS.UpdateOverlay()
        end

    elseif event == "START_AUTOREPEAT_SPELL" then
        NS.isAutoShooting = true
        if NS.UpdateOverlayGlow then
            NS.UpdateOverlayGlow()
        end

    elseif event == "STOP_AUTOREPEAT_SPELL" then
        NS.isAutoShooting = false
        if NS.UpdateOverlayGlow then
            NS.UpdateOverlayGlow()
        end

    elseif event == "UPDATE_OVERRIDE_ACTIONBAR" or event == "UPDATE_VEHICLE_ACTIONBAR" or event == "UPDATE_POSSESS_BAR" then
        if NS.UpdateOverlay then
            NS.UpdateOverlay()
        end

    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if NS.UpdateOverlayCooldown then
            NS.UpdateOverlayCooldown()
        end
    end
end)

-- Slash commands
local function PrintStatus()
    local _, classFile = UnitClass("player")
    local shouldEnable, info = NS.ShouldActivate()
    local targetBtn = _G[NS.TARGET_BUTTON_NAME]
    local targetInfo = targetBtn and (
        "已找到 (" .. tostring(targetBtn:GetFrameStrata()) .. " / L" .. tostring(targetBtn:GetFrameLevel()) .. ")"
    ) or "未找到（可能未处于原生手柄界面）"

    NS.Print("====== 状态诊断 ======")
    NS.Print("插件开关: " .. (NS.db.enabled and "|cff00ff00开启|r" or "|cffff3333关闭|r"))
    NS.Print("图标覆盖: " .. (NS.db.showOverlay and "|cff00ff00开启|r" or "|cffff3333关闭|r"))
    NS.Print("当前职业: " .. tostring(classFile) .. (NS.IsAllowedClass() and " (支持)" or " (不支持)"))
    NS.Print("原生手柄模式: " .. (NS.IsGamePadEnabled() and "已开启" or "未开启"))
    NS.Print("装备魔杖: " .. (NS.HasWandEquipped() and "是" or "否"))
    NS.Print("学会射击(5019): " .. (NS.IsShootKnown() and ("是 (" .. tostring(NS.GetShootSpellName()) .. ")") or "否"))
    NS.Print("驱动器状态: " .. (NS.isActive and "|cff00ff00就绪（选中可攻击目标时接管 PAD3）|r" or ("|cffffaa00未激活: " .. tostring(info) .. "|r")))
    NS.Print("原生 X 键按钮: " .. targetInfo)
    if shouldEnable then
        NS.Print("目标状态: " .. (NS.HasAttackableTarget() and "|cffff6600可攻击存活目标|r" or "|cff00ff00无可攻击目标|r"))
        NS.Print("上次按键所在栏: " .. tostring(shootButton:GetAttribute("fwx_route")) ..
            "，执行类型: " .. tostring(shootButton:GetAttribute("type")))
        NS.Print("射击驱动: " .. tostring(stateHandler:GetAttribute("state-shoot")) ..
            "，PAD3 实际绑定: " .. tostring(GetBindingAction(NS.TARGET_KEY, true)))
    end
end

SLASH_FOREVERWANDX1 = "/fwx"
SLASH_FOREVERWANDX2 = "/foreverwandx"
SlashCmdList["FOREVERWANDX"] = function(msg)
    local cmd = strtrim((msg or ""):lower())
    if cmd == "" or cmd == "status" then
        PrintStatus()
    elseif cmd == "toggle" then
        NS.db.enabled = not NS.db.enabled
        NS.Print("插件已" .. (NS.db.enabled and "|cff00ff00开启|r" or "|cffff3333关闭|r"))
        NS.RefreshBindingState()
    elseif cmd == "icon" then
        NS.db.showOverlay = not NS.db.showOverlay
        NS.Print("图标覆盖已" .. (NS.db.showOverlay and "|cff00ff00开启|r" or "|cffff3333关闭|r"))
        if NS.UpdateOverlay then
            NS.UpdateOverlay()
        end
    elseif cmd == "preview" then
        if NS.PreviewOverlay then
            NS.PreviewOverlay(5)
        end
    elseif cmd == "debug" then
        NS.db.debug = not NS.db.debug
        NS.Print("调试日志已" .. (NS.db.debug and "|cff00ff00开启|r" or "|cffff3333关闭|r"))
    else
        NS.Print("可用命令: /fwx status | toggle | icon | preview | debug")
    end
end
