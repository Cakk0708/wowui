local ADDON_NAME, NS = ...

NS.ADDON_NAME = ADDON_NAME
NS.VERSION = "1.0.0"

local DEFAULTS = {
    enabled = true,
    takeoverNative = true,
    gamepadOnlyTakeover = false,
    columns = 10,
    slotSize = 42,
    scale = 1.0,
    cursorStartMode = "memory", -- "memory" | "first_item" | "new_item"
    lastCursorKey = nil,
    wrapNavigation = true,
    autoCompare = true,
    showEmptySlots = true,
    showBagDrawer = false,
    showMinimapButton = true,
    minimapAngle = 205,
    point = "CENTER",
    relPoint = "CENTER",
    x = 220,
    y = 0,
    debug = false,
}
NS.DEFAULTS = DEFAULTS

NS.isMerchantOpen = false
NS.isBankOpen = false
NS.isMailOpen = false
NS.isTradeOpen = false
NS.pendingRefresh = false

function NS.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ccff[ForeverPadBag]|r " .. tostring(msg))
    elseif print then
        print("[ForeverPadBag] " .. tostring(msg))
    end
end

function NS.Debug(msg)
    if NS.db and NS.db.debug then
        if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
            DEFAULT_CHAT_FRAME:AddMessage("|cff9999ff[ForeverPadBag Debug]|r " .. tostring(msg))
        elseif print then
            print("[ForeverPadBag Debug] " .. tostring(msg))
        end
    end
end

function NS.IsSecret(v)
    if issecretvalue then
        local ok, res = pcall(issecretvalue, v)
        if ok and res then
            return true
        end
    end
    return false
end

function NS.IsGamePadActive()
    if C_GamePad and C_GamePad.IsEnabled then
        local ok, enabled = pcall(C_GamePad.IsEnabled)
        if ok and enabled then
            return true
        end
    end
    if GetCVarBool then
        local ok, enabled = pcall(GetCVarBool, "GamePadEnable")
        if ok and enabled then
            return true
        end
    end
    return false
end

function NS.ShouldTakeoverNative()
    if not NS.db or not NS.db.enabled or not NS.db.takeoverNative then
        return false
    end
    if NS.db.gamepadOnlyTakeover and not NS.IsGamePadActive() then
        return false
    end
    return true
end

local function InitDB()
    if type(ForeverPadBagDB) ~= "table" then
        ForeverPadBagDB = {}
    end
    for k, v in pairs(DEFAULTS) do
        if ForeverPadBagDB[k] == nil then
            ForeverPadBagDB[k] = v
        end
    end
    NS.db = ForeverPadBagDB
end

function NS.ResetDB()
    if type(ForeverPadBagDB) ~= "table" then
        ForeverPadBagDB = {}
    end
    for k, v in pairs(DEFAULTS) do
        ForeverPadBagDB[k] = v
    end
    NS.db = ForeverPadBagDB
    if NS.ApplyBagLayout then
        NS.ApplyBagLayout()
    end
    if NS.UpdateMinimapButtonVisibility then
        NS.UpdateMinimapButtonVisibility()
    end
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow("已重置为默认设置。")
    end
end

-- Hide Blizzard native container / gamepad bag frames when taking over
local NATIVE_BAG_FRAME_NAMES = {
    "ContainerFrameCombinedBags",
    "GamepadContainerFrame",
    "GamepadBagFrame",
    "GamepadInventoryFrame",
    "GamepadBagsFrame",
}

local function HideNativeBags()
    if InCombatLockdown and InCombatLockdown() then
        return
    end
    for _, frameName in ipairs(NATIVE_BAG_FRAME_NAMES) do
        local f = _G[frameName]
        if f and f.IsShown and f:IsShown() then
            pcall(f.Hide, f)
        end
    end
    local numFrames = NUM_CONTAINER_FRAMES or 13
    for i = 1, numFrames do
        local f = _G["ContainerFrame" .. i]
        if f and f.IsShown and f:IsShown() then
            pcall(f.Hide, f)
        end
    end
end
NS.HideNativeBags = HideNativeBags

local hookedNative = false
local suppressingHook = false

local function TryHookNativeBagFrame(frame)
    if not frame or frame._fpbHooked or not frame.HookScript then
        return
    end
    frame._fpbHooked = true
    frame:HookScript("OnShow", function(self)
        if suppressingHook or not NS.ShouldTakeoverNative() then
            return
        end
        if InCombatLockdown and InCombatLockdown() then
            return
        end
        suppressingHook = true
        pcall(self.Hide, self)
        if NS.OpenBagFrame then
            NS.OpenBagFrame()
        end
        suppressingHook = false
    end)
end

local function SetupNativeHooks()
    if hookedNative then
        return
    end
    hookedNative = true

    if hooksecurefunc then
        if type(ToggleAllBags) == "function" then
            hooksecurefunc("ToggleAllBags", function()
                if suppressingHook or not NS.ShouldTakeoverNative() then
                    return
                end
                suppressingHook = true
                HideNativeBags()
                if NS.ToggleBagFrame then
                    NS.ToggleBagFrame()
                end
                suppressingHook = false
            end)
        end

        if type(OpenAllBags) == "function" then
            hooksecurefunc("OpenAllBags", function()
                if suppressingHook or not NS.ShouldTakeoverNative() then
                    return
                end
                suppressingHook = true
                HideNativeBags()
                if NS.OpenBagFrame then
                    NS.OpenBagFrame()
                end
                suppressingHook = false
            end)
        end

        if type(CloseAllBags) == "function" then
            hooksecurefunc("CloseAllBags", function()
                if suppressingHook or not NS.ShouldTakeoverNative() then
                    return
                end
                suppressingHook = true
                if NS.CloseBagFrame then
                    NS.CloseBagFrame()
                end
                suppressingHook = false
            end)
        end

        if type(ToggleBackpack) == "function" then
            hooksecurefunc("ToggleBackpack", function()
                if suppressingHook or not NS.ShouldTakeoverNative() then
                    return
                end
                suppressingHook = true
                HideNativeBags()
                if NS.ToggleBagFrame then
                    NS.ToggleBagFrame()
                end
                suppressingHook = false
            end)
        end
    end

    for _, frameName in ipairs(NATIVE_BAG_FRAME_NAMES) do
        TryHookNativeBagFrame(_G[frameName])
    end
    local numFrames = NUM_CONTAINER_FRAMES or 13
    for i = 1, numFrames do
        TryHookNativeBagFrame(_G["ContainerFrame" .. i])
    end
end

-- Diagnostic probe for verifying WoW: Forever 16001 native bag / gamepad frames
function NS.RunProbe()
    NS.Print("=== ForeverPadBag 环境探针 (v" .. NS.VERSION .. ") ===")
    NS.Print("GamePad 启用: " .. tostring(NS.IsGamePadActive()) .. " | 战斗中: " .. tostring(InCombatLockdown and InCombatLockdown() or false))
    NS.Print("C_Container.SortBags: " .. tostring(C_Container and C_Container.SortBags ~= nil) .. " | 全局 SortBags: " .. tostring(type(SortBags) == "function"))

    local found = {}
    for k, v in pairs(_G) do
        if type(k) == "string" and type(v) == "table" and v.GetObjectType then
            local lower = string.lower(k)
            if (string.find(lower, "gamepad", 1, true) and (string.find(lower, "bag", 1, true) or string.find(lower, "container", 1, true) or string.find(lower, "invent", 1, true)))
                or lower == "containerframecombinedbags"
                or lower == "containerframe1" then
                local shown = false
                if v.IsShown then
                    local ok, s = pcall(v.IsShown, v)
                    if ok then shown = s end
                end
                table.insert(found, k .. (shown and " [SHOWN]" or " [hidden]"))
            end
        end
    end
    table.sort(found)
    if #found == 0 then
        NS.Print("未发现匹配的原生手柄/容器框架。")
    else
        NS.Print("发现框架 (" .. #found .. "):")
        for i = 1, math.min(#found, 15) do
            NS.Print("  - " .. found[i])
        end
    end
end

function NS.PrintStatus()
    local used, total = 0, 0
    if NS.GetBagUsage then
        used, total = NS.GetBagUsage()
    end
    NS.Print("状态: " .. (NS.db.enabled and "已启用" or "已禁用")
        .. " | 接管原生: " .. (NS.db.takeoverNative and "开" or "关")
        .. " | 仅手柄接管: " .. (NS.db.gamepadOnlyTakeover and "开" or "关")
        .. " | 容量: " .. used .. "/" .. total
        .. " | 光标模式: " .. tostring(NS.db.cursorStartMode))
end

local function PrintHelp()
    NS.Print("命令列表 (/fbag 或 /fpb):")
    NS.Print("  /fbag          - 打开或关闭手柄背包")
    NS.Print("  /fbag config   - 打开设置窗口")
    NS.Print("  /fbag sort     - 立即整理背包")
    NS.Print("  /fbag junk     - 一键卖垃圾（需打开商人窗口）")
    NS.Print("  /fbag status   - 查看当前状态")
    NS.Print("  /fbag probe    - 探测客户端原生背包/手柄框架")
    NS.Print("  /fbag debug    - 切换调试日志")
end

local function HandleSlash(msg)
    local cmd = string.lower((msg or ""):match("^%s*(%S*)") or "")
    if cmd == "" then
        if NS.ToggleBagFrame then
            NS.ToggleBagFrame()
        end
    elseif cmd == "config" or cmd == "opt" or cmd == "options" then
        if NS.ToggleConfigWindow then
            NS.ToggleConfigWindow()
        end
    elseif cmd == "sort" then
        if NS.SortBags then
            NS.SortBags()
        end
    elseif cmd == "junk" or cmd == "sell" then
        if NS.SellAllJunk then
            NS.SellAllJunk()
        end
    elseif cmd == "status" then
        NS.PrintStatus()
    elseif cmd == "probe" then
        NS.RunProbe()
    elseif cmd == "minimap" then
        NS.db.showMinimapButton = not NS.db.showMinimapButton
        if NS.UpdateMinimapButtonVisibility then
            NS.UpdateMinimapButtonVisibility()
        end
        if NS.RefreshConfigWindow then
            NS.RefreshConfigWindow()
        end
        NS.Print("小地图按钮已" .. (NS.db.showMinimapButton and "显示" or "隐藏"))
    elseif cmd == "debug" then
        NS.db.debug = not NS.db.debug
        NS.Print("调试日志: " .. (NS.db.debug and "开" or "关"))
    elseif cmd == "reset" then
        NS.ResetDB()
        NS.Print("设置已重置。")
    else
        PrintHelp()
    end
end

SLASH_FOREVERPADBAG1 = "/fbag"
SLASH_FOREVERPADBAG2 = "/fpb"
SlashCmdList["FOREVERPADBAG"] = HandleSlash

-- Main event bus
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
eventFrame:RegisterEvent("BAG_UPDATE_COOLDOWN")
eventFrame:RegisterEvent("ITEM_LOCK_CHANGED")
eventFrame:RegisterEvent("PLAYER_MONEY")
eventFrame:RegisterEvent("CURSOR_CHANGED")
eventFrame:RegisterEvent("MERCHANT_SHOW")
eventFrame:RegisterEvent("MERCHANT_CLOSED")
eventFrame:RegisterEvent("BANKFRAME_OPENED")
eventFrame:RegisterEvent("BANKFRAME_CLOSED")
eventFrame:RegisterEvent("MAIL_SHOW")
eventFrame:RegisterEvent("MAIL_CLOSED")
eventFrame:RegisterEvent("TRADE_SHOW")
eventFrame:RegisterEvent("TRADE_CLOSED")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("GAME_PAD_ACTIVE_CHANGED")

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            InitDB()
        end
    elseif event == "PLAYER_LOGIN" then
        SetupNativeHooks()
        if NS.InitGamepadNav then
            NS.InitGamepadNav()
        end
        if NS.CreateMinimapButton then
            NS.CreateMinimapButton()
        end
        if NS.RegisterBlizzardOptionsShortcut then
            NS.RegisterBlizzardOptionsShortcut()
        end
        if NS.SnapshotBags then
            NS.SnapshotBags(true)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        SetupNativeHooks()
        if NS.SnapshotBags then
            NS.SnapshotBags(true)
        end
    elseif event == "BAG_UPDATE_DELAYED" then
        if NS.SnapshotBags then
            NS.SnapshotBags(false)
        end
        if NS.RefreshBagFrame then
            NS.RefreshBagFrame()
        end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        if NS.RefreshCooldowns then
            NS.RefreshCooldowns()
        end
    elseif event == "ITEM_LOCK_CHANGED" then
        if NS.RefreshLocks then
            NS.RefreshLocks()
        end
    elseif event == "PLAYER_MONEY" then
        if NS.RefreshMoney then
            NS.RefreshMoney()
        end
    elseif event == "CURSOR_CHANGED" then
        if NS.OnCursorChanged then
            NS.OnCursorChanged()
        end
    elseif event == "MERCHANT_SHOW" then
        NS.isMerchantOpen = true
        if NS.ShouldTakeoverNative() and NS.OpenBagFrame then
            HideNativeBags()
            NS.OpenBagFrame()
        elseif NS.RefreshBagFrame then
            NS.RefreshBagFrame()
        end
    elseif event == "MERCHANT_CLOSED" then
        NS.isMerchantOpen = false
        if NS.RefreshBagFrame then
            NS.RefreshBagFrame()
        end
    elseif event == "BANKFRAME_OPENED" then
        NS.isBankOpen = true
        if NS.ShouldTakeoverNative() and NS.OpenBagFrame then
            HideNativeBags()
            NS.OpenBagFrame()
        elseif NS.RefreshBagFrame then
            NS.RefreshBagFrame()
        end
    elseif event == "BANKFRAME_CLOSED" then
        NS.isBankOpen = false
        if NS.RefreshBagFrame then
            NS.RefreshBagFrame()
        end
    elseif event == "MAIL_SHOW" then
        NS.isMailOpen = true
        if NS.RefreshBagFrame then
            NS.RefreshBagFrame()
        end
    elseif event == "MAIL_CLOSED" then
        NS.isMailOpen = false
        if NS.RefreshBagFrame then
            NS.RefreshBagFrame()
        end
    elseif event == "TRADE_SHOW" then
        NS.isTradeOpen = true
        if NS.RefreshBagFrame then
            NS.RefreshBagFrame()
        end
    elseif event == "TRADE_CLOSED" then
        NS.isTradeOpen = false
        if NS.RefreshBagFrame then
            NS.RefreshBagFrame()
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if NS.OnEnterCombat then
            NS.OnEnterCombat()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if NS.OnLeaveCombat then
            NS.OnLeaveCombat()
        end
        if NS.pendingRefresh then
            NS.pendingRefresh = false
            if NS.RefreshBagFrame then
                NS.RefreshBagFrame()
            end
        end
    elseif event == "GAME_PAD_ACTIVE_CHANGED" then
        if NS.RefreshBagFrame then
            NS.RefreshBagFrame()
        end
    end
end)
