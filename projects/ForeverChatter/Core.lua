local ADDON_NAME, NS = ...

NS.ADDON_NAME = ADDON_NAME or "ForeverChatter"
NS.VERSION = "v1.1.0"
NS.PREFIX = "|cff44ddff[ForeverChatter]|r "

-- Keybinding localization globals for Bindings.xml
BINDING_HEADER_FOREVERCHATTER_HEADER = "ForeverChatter 聊天增强与手柄控制"
BINDING_NAME_FOREVERCHATTER_GAMEPAD_FOCUS = "切换手柄聊天焦点模式"
BINDING_NAME_FOREVERCHATTER_COPY_CHAT = "打开聊天复制窗口"
BINDING_NAME_FOREVERCHATTER_TOGGLE_FILTER = "开关消息过滤"

-- Public global API for Bindings.xml and macros
ForeverChatterAPI = ForeverChatterAPI or {}

NS.DEFAULTS = {
    -- 经典聊天增强
    hideButtons = true,
    disableFading = true,
    scrollbackLines = 500,
    fontSize = 14,
    fontOutline = true,
    editBoxPosition = "bottom", -- "bottom" | "top" | "free" | "default"
    editBoxFreePos = {
        point = "CENTER",
        relPoint = "CENTER",
        x = 0,
        y = -180,
    },
    editBoxOnTop = false, -- 兼容旧配置字段，自动与 editBoxPosition 同步
    editBoxAltArrows = true,
    stickyChannels = true,
    timestamps = true,
    timestampFormat = "[%H:%M] ",
    shortChannels = true,
    classColors = true,
    urlCopy = true,
    linkHover = true,
    mouseWheelScroll = true,
    allowAllResize = true,
    copyButton = true,

    -- 消息过滤与防刷屏
    filterEnabled = true,
    filterThrottleSec = 10,
    filterTrimRepeat = true,
    filterHideJoinLeave = true,
    filterBlockDND = true,
    filterApplyToSayYell = false,
    filterBlacklistEnabled = true,
    filterBlocklistEnabled = true,
    filterWhiteOnly = false,
    filterForwardWhitelist = false,
    filterForwardFrame = 2,
    filterForwardFlash = true,
    blacklist = {
        "代练",
        "工作室",
        "包团",
        "躺尸",
        "纯手工",
        "威信",
        "V信",
    },
    blocklist = {},
    whitelist = {},

    -- Forever 原生手柄聊天控制
    gamepadEnabled = true,
    gamepadExitInCombat = true,
    gamepadShowHints = true,
    gamepadZoomFontSize = 18,
    gamepadScrollStep = 3,
    gamepadPageStep = 10,
    quickPhrases = {
        "1",
        "进组",
        "等等我，喝口水",
        "准备好了",
        "谢谢！",
        "需要治疗",
        "抱歉失误了",
        "辛苦了，回见！",
    },

    -- 小地图与调试
    showMinimapButton = true,
    minimapAngle = 220,
    debug = false,
}

NS.stats = {
    blockedCount = 0,
    trimmedCount = 0,
    whitelistCount = 0,
}

local function DeepCopy(src)
    if type(src) ~= "table" then
        return src
    end
    local copy = {}
    for k, v in pairs(src) do
        copy[k] = DeepCopy(v)
    end
    return copy
end

local function ApplyDefaults(dst, defaults)
    for k, v in pairs(defaults) do
        if dst[k] == nil then
            dst[k] = DeepCopy(v)
        end
    end
end

function NS.IsSecret(val)
    if type(issecretvalue) == "function" then
        local ok, res = pcall(issecretvalue, val)
        if ok and res then
            return true
        end
    end
    return false
end

function NS.SafeText(val)
    if val == nil or NS.IsSecret(val) or type(val) ~= "string" then
        return nil
    end
    return val
end

function NS.TrimString(s)
    if type(s) ~= "string" then
        return ""
    end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function NS.ShortPlayerName(fullname)
    local safe = NS.SafeText(fullname)
    if not safe or safe == "" then
        return ""
    end
    local dash = safe:find("-", 1, true)
    if dash then
        return safe:sub(1, dash - 1)
    end
    return safe
end

function NS.ContainsInList(list, item)
    if type(list) ~= "table" then
        return false
    end
    local target = NS.TrimString(item):lower()
    if target == "" then
        return false
    end
    for _, existing in ipairs(list) do
        if type(existing) == "string" and existing:lower() == target then
            return true
        end
    end
    return false
end

function NS.AddToList(list, item)
    if type(list) ~= "table" then
        return false
    end
    local cleaned = NS.TrimString(item)
    if cleaned == "" then
        return false
    end
    if NS.ContainsInList(list, cleaned) then
        return false
    end
    table.insert(list, cleaned)
    return true
end

function NS.RemoveFromList(list, item)
    if type(list) ~= "table" then
        return false
    end
    local target = NS.TrimString(item):lower()
    for i = #list, 1, -1 do
        if type(list[i]) == "string" and list[i]:lower() == target then
            table.remove(list, i)
            return true
        end
    end
    return false
end

function NS.Print(msg)
    local out = DEFAULT_CHAT_FRAME
    if out and out.AddMessage then
        out:AddMessage(NS.PREFIX .. tostring(msg))
    elseif print then
        print("[ForeverChatter] " .. tostring(msg))
    end
end

local reportedErrors = {}
function NS.ReportError(where, err)
    local key = tostring(where) .. tostring(err)
    if reportedErrors[key] then
        return
    end
    reportedErrors[key] = true
    local text = "|cffff4444初始化错误|r [" .. tostring(where) .. "]: " .. tostring(err)
    NS.errors = NS.errors or {}
    table.insert(NS.errors, text)
    if C_Timer and C_Timer.After then
        C_Timer.After(5, function() NS.Print(text) end)
    else
        NS.Print(text)
    end
end

function NS.Debug(msg)
    if NS.db and NS.db.debug then
        NS.Print("|cff88aacc[DEBUG]|r " .. tostring(msg))
    end
end

-- 优先使用经典全局函数（Forever 客户端中其他聊天插件验证可用），
-- 仅在其不存在时才退回 ChatFrameUtil，避免注册到未被实际使用的过滤表。
function NS.AddMessageEventFilter(event, fn)
    if type(ChatFrame_AddMessageEventFilter) == "function" then
        ChatFrame_AddMessageEventFilter(event, fn)
        return true
    elseif ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
        ChatFrameUtil.AddMessageEventFilter(event, fn)
        return true
    end
    NS.ReportError("过滤注册", "找不到 AddMessageEventFilter API")
    return false
end

function NS.RemoveMessageEventFilter(event, fn)
    if type(ChatFrame_RemoveMessageEventFilter) == "function" then
        ChatFrame_RemoveMessageEventFilter(event, fn)
    elseif ChatFrameUtil and ChatFrameUtil.RemoveMessageEventFilter then
        ChatFrameUtil.RemoveMessageEventFilter(event, fn)
    end
end

function NS.SendChat(msg, chatType, language, target)
    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        C_ChatInfo.SendChatMessage(msg, chatType, language, target)
    elseif SendChatMessage then
        SendChatMessage(msg, chatType, language, target)
    end
end

function NS.IsGamePadEnabled()
    if C_GamePad and C_GamePad.IsEnabled then
        local ok, enabled = pcall(C_GamePad.IsEnabled)
        if ok then
            return enabled and true or false
        end
    end
    if GetCVarBool then
        local ok, enabled = pcall(GetCVarBool, "GamePadEnable")
        if ok then
            return enabled and true or false
        end
    end
    return false
end

function NS.ForEachChatFrame(fn)
    local count = NUM_CHAT_WINDOWS or 10
    for i = 1, count do
        local cf = _G["ChatFrame" .. i]
        if cf then
            fn(cf, i)
        end
    end
end

function NS.GetActiveChatFrame()
    if SELECTED_CHAT_FRAME then
        return SELECTED_CHAT_FRAME
    end
    if FCFDock_GetSelectedWindow and GENERAL_CHAT_DOCK then
        local ok, frame = pcall(FCFDock_GetSelectedWindow, GENERAL_CHAT_DOCK)
        if ok and frame then
            return frame
        end
    end
    return DEFAULT_CHAT_FRAME or _G["ChatFrame1"]
end

local VALID_EDITBOX_POSITIONS = {
    bottom = true,
    top = true,
    free = true,
    default = true,
}

function NS.NormalizeEditBoxPosition(pos)
    if type(pos) == "string" then
        local lower = NS.TrimString(pos):lower()
        if VALID_EDITBOX_POSITIONS[lower] then
            return lower
        end
    end
    return "bottom"
end

function NS.SetEditBoxPosition(pos)
    if not NS.db then
        NS.InitDB()
    end
    local normalized = NS.NormalizeEditBoxPosition(pos)
    NS.db.editBoxPosition = normalized
    NS.db.editBoxOnTop = (normalized == "top")
    if normalized ~= "free" and NS.SetEditBoxMoverShown then
        NS.SetEditBoxMoverShown(false)
    end
    NS.ApplyAllSettings()
    return normalized
end

function NS.InitDB()
    if type(ForeverChatterDB) ~= "table" then
        ForeverChatterDB = {}
    end
    -- Migrate legacy editBoxOnTop if editBoxPosition was not explicitly saved
    if ForeverChatterDB.editBoxPosition == nil and ForeverChatterDB.editBoxOnTop ~= nil then
        ForeverChatterDB.editBoxPosition = ForeverChatterDB.editBoxOnTop and "top" or "bottom"
    end
    ApplyDefaults(ForeverChatterDB, NS.DEFAULTS)
    ForeverChatterDB.editBoxPosition = NS.NormalizeEditBoxPosition(ForeverChatterDB.editBoxPosition)
    ForeverChatterDB.editBoxOnTop = (ForeverChatterDB.editBoxPosition == "top")
    if type(ForeverChatterDB.editBoxFreePos) ~= "table" then
        ForeverChatterDB.editBoxFreePos = DeepCopy(NS.DEFAULTS.editBoxFreePos)
    end
    NS.db = ForeverChatterDB
    return NS.db
end

function NS.ResetDB()
    ForeverChatterDB = DeepCopy(NS.DEFAULTS)
    NS.db = ForeverChatterDB
    if NS.ApplyAllSettings then
        NS.ApplyAllSettings()
    end
end

function NS.ApplyAllSettings()
    if NS.ApplyChatEnhance then
        NS.ApplyChatEnhance()
    end
    if NS.UpdateMinimapButtonVisibility then
        NS.UpdateMinimapButtonVisibility()
    end
    if NS.RefreshMinimapAppearance then
        NS.RefreshMinimapAppearance()
    end
    if NS.RefreshConfigWindow then
        NS.RefreshConfigWindow()
    end
end

local function PrintHelp()
    NS.Print(NS.VERSION .. " 命令帮助：")
    NS.Print("  /fchatter 或 /fchat — 打开 / 关闭设置窗口")
    NS.Print("  /fchatter status — 查看运行状态、拦截统计与手柄状态")
    NS.Print("  /fchatter filter — 一键开关消息过滤")
    NS.Print("  /fchatter copy — 打开当前聊天框复制窗口")
    NS.Print("  /fchatter block <玩家名> — 将玩家加入屏蔽名单")
    NS.Print("  /fchatter unblock <玩家名> — 将玩家移出屏蔽名单")
    NS.Print("  /fchatter gp — 进入 / 退出手柄聊天焦点模式")
    NS.Print("  /fchatter phrase — 打开手柄快捷短语面板")
    NS.Print("  /fchatter editbox [bottom|top|free|default] — 设置输入框位置（底部/顶部/自由/默认）")
    NS.Print("  /fchatter minimap — 显示 / 隐藏小地图按钮")
    NS.Print("  /fchatter debug — 开关调试日志")
    NS.Print("  /tt <内容> — 快速密语当前目标")
end

local function PrintStatus()
    local db = NS.db or NS.DEFAULTS
    local gpEnabled = NS.IsGamePadEnabled()
    local gpFocus = NS.IsGamePadFocusActive and NS.IsGamePadFocusActive() or false
    NS.Print(string.format(
        "%s | 过滤: %s (已拦截 %d 条, 压缩 %d 条, 白名单 %d 条) | 黑名单 %d / 屏蔽玩家 %d / 白名单 %d | 原生手柄: %s (焦点模式: %s)",
        NS.VERSION,
        db.filterEnabled and "|cff44ff88开|r" or "|cffff6666关|r",
        NS.stats.blockedCount,
        NS.stats.trimmedCount,
        NS.stats.whitelistCount,
        #(db.blacklist or {}),
        #(db.blocklist or {}),
        #(db.whitelist or {}),
        gpEnabled and "|cff44ff88已启用|r" or "|cffaaaaaa未启用|r",
        gpFocus and "|cff44ddff激活|r" or "|cffaaaaaa关闭|r"
    ))
end

local function HandleSlashCommand(input)
    local trimmed = NS.TrimString(input or "")
    local cmd, rest = trimmed:match("^(%S+)%s*(.-)$")
    cmd = (cmd or ""):lower()

    if cmd == "" or cmd == "config" or cmd == "options" then
        if NS.ToggleConfigWindow then
            NS.ToggleConfigWindow()
        end
    elseif cmd == "help" or cmd == "?" then
        PrintHelp()
    elseif cmd == "status" then
        PrintStatus()
    elseif cmd == "filter" then
        if ForeverChatterAPI.ToggleFilter then
            ForeverChatterAPI.ToggleFilter()
        end
    elseif cmd == "copy" then
        if ForeverChatterAPI.OpenCopyChat then
            ForeverChatterAPI.OpenCopyChat()
        end
    elseif cmd == "block" then
        if rest == "" then
            NS.Print("用法：/fchatter block <玩家名>")
            return
        end
        if NS.AddBlockedPlayer and NS.AddBlockedPlayer(rest) then
            NS.Print("已屏蔽玩家：|cffff8866" .. rest .. "|r")
        else
            NS.Print("玩家已在屏蔽名单中或名称无效：" .. rest)
        end
    elseif cmd == "unblock" then
        if rest == "" then
            NS.Print("用法：/fchatter unblock <玩家名>")
            return
        end
        if NS.RemoveBlockedPlayer and NS.RemoveBlockedPlayer(rest) then
            NS.Print("已移出屏蔽名单：|cff44ff88" .. rest .. "|r")
        else
            NS.Print("未在屏蔽名单中找到：" .. rest)
        end
    elseif cmd == "gp" or cmd == "gamepad" or cmd == "focus" then
        if ForeverChatterAPI.ToggleGamePadFocus then
            ForeverChatterAPI.ToggleGamePadFocus()
        end
    elseif cmd == "phrase" or cmd == "phrases" then
        if NS.ToggleQuickPhrasePanel then
            NS.ToggleQuickPhrasePanel()
        end
    elseif cmd == "editbox" or cmd == "input" then
        local mode = NS.TrimString(rest or ""):lower()
        if mode == "" then
            local order = { "bottom", "top", "free", "default" }
            local cur = NS.NormalizeEditBoxPosition(NS.db and NS.db.editBoxPosition)
            local nextMode = "bottom"
            for i, m in ipairs(order) do
                if m == cur then
                    nextMode = order[(i % #order) + 1]
                    break
                end
            end
            mode = nextMode
        elseif mode == "unlock" or mode == "move" then
            NS.SetEditBoxPosition("free")
            if NS.SetEditBoxMoverShown then
                NS.SetEditBoxMoverShown(true)
            end
            NS.Print("已切换到自由拖动模式，请拖动屏幕上的输入框定位条，完成后再次输入 /fchatter editbox lock 或在设置中锁定。")
            return
        elseif mode == "lock" then
            if NS.SetEditBoxMoverShown then
                NS.SetEditBoxMoverShown(false)
            end
            NS.Print("已锁定输入框位置。")
            return
        elseif mode == "reset" then
            if NS.ResetEditBoxFreePosition then
                NS.ResetEditBoxFreePosition()
            end
            NS.Print("已重置输入框自由位置。")
            return
        elseif not VALID_EDITBOX_POSITIONS[mode] then
            NS.Print("用法：/fchatter editbox [bottom|top|free|default|unlock|lock|reset]")
            return
        end
        local labels = {
            bottom = "聊天框底部",
            top = "聊天框顶部",
            free = "自由拖动",
            default = "系统默认",
        }
        NS.SetEditBoxPosition(mode)
        NS.Print("聊天输入框位置已设置为：|cff44ddff" .. (labels[mode] or mode) .. "|r")
    elseif cmd == "minimap" then
        NS.db.showMinimapButton = not NS.db.showMinimapButton
        NS.ApplyAllSettings()
        NS.Print("小地图图标已" .. (NS.db.showMinimapButton and "显示" or "隐藏"))
    elseif cmd == "debug" then
        NS.db.debug = not NS.db.debug
        NS.Print("调试日志已" .. (NS.db.debug and "开启" or "关闭"))
    else
        PrintHelp()
    end
end

local function HandleTellTarget(msg)
    local text = NS.TrimString(msg or "")
    if text == "" then
        NS.Print("用法：/tt <密语内容>")
        return
    end
    if not UnitExists or not UnitExists("target") or not UnitIsPlayer("target") then
        NS.Print("当前没有选中玩家目标。")
        return
    end
    local name, realm = UnitName("target")
    if not name or NS.IsSecret(name) then
        NS.Print("无法读取目标名称。")
        return
    end
    local targetName = (realm and realm ~= "") and (name .. "-" .. realm) or name
    NS.SendChat(text, "WHISPER", nil, targetName)
end

-- Bootstrap event frame
local bootFrame = CreateFrame and CreateFrame("Frame") or nil
if bootFrame then
    bootFrame:RegisterEvent("ADDON_LOADED")
    bootFrame:RegisterEvent("PLAYER_LOGIN")
    bootFrame:SetScript("OnEvent", function(_, event, arg1)
        if event == "ADDON_LOADED" and arg1 == NS.ADDON_NAME then
            NS.InitDB()
            SLASH_FOREVERCHATTER1 = "/fchatter"
            SLASH_FOREVERCHATTER2 = "/fchat"
            SlashCmdList["FOREVERCHATTER"] = HandleSlashCommand

            SLASH_FOREVERCHATTERTT1 = "/tt"
            SlashCmdList["FOREVERCHATTERTT"] = HandleTellTarget
        elseif event == "PLAYER_LOGIN" then
            if not NS.db then
                NS.InitDB()
            end
            local steps = {
                { "聊天增强", NS.InitChatEnhance },
                { "聊天过滤", NS.InitChatFilter },
                { "手柄控制", NS.InitGamePadChat },
                { "小地图按钮", NS.InitMinimapButton },
                { "选项入口", NS.RegisterBlizzardOptionsShortcut },
            }
            for _, step in ipairs(steps) do
                if step[2] then
                    local ok, err = pcall(step[2])
                    if not ok then
                        NS.ReportError(step[1], err)
                    end
                end
            end
            local ok, err = pcall(NS.ApplyAllSettings)
            if not ok then
                NS.ReportError("应用设置", err)
            end
        end
    end)
end
