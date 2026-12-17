-- Offline unit test suite for ForeverChatter (WoW: Forever Interface 16001)
-- Run with: lua projects/ForeverChatter/tests/chatter_spec.lua

local passed = 0
local failed = 0

local function assertEq(actual, expected, msg)
    if actual ~= expected then
        failed = failed + 1
        print(string.format("[FAIL] %s: expected=%s, actual=%s", msg or "assertEq", tostring(expected), tostring(actual)))
    else
        passed = passed + 1
    end
end

local function assertTrue(cond, msg)
    if not cond then
        failed = failed + 1
        print(string.format("[FAIL] %s: expected truthy", msg or "assertTrue"))
    else
        passed = passed + 1
    end
end

-- ===== Mock WoW Forever 16001 / 12.x API Environment =====
local mockNow = 100
local mockInCombat = false
local mockGamePadEnabled = true
local sentMessages = {}
local registeredFilters = {}
local modifiedMenus = {}

UISpecialFrames = {}
SlashCmdList = {}
ChatTypeInfo = {
    SAY = { sticky = 0 },
    GUILD = { sticky = 0 },
    PARTY = { sticky = 0 },
    RAID = { sticky = 0 },
    WHISPER = { sticky = 0 },
    CHANNEL = { sticky = 0 },
}
NUM_CHAT_WINDOWS = 3

local SECRET_SENTINEL = { __secret = true }
function issecretvalue(v)
    return v == SECRET_SENTINEL
end

function GetTime()
    return mockNow
end

function InCombatLockdown()
    return mockInCombat
end

function UnitName(unit)
    if unit == "player" then return "测试玩家", "无限服" end
    if unit == "target" then return "目标队友", "无限服" end
    return nil
end

function UnitExists(unit)
    return unit == "target"
end

function UnitIsPlayer(unit)
    return unit == "target"
end

function Ambiguate(name)
    return (name:gsub("%-.*$", ""))
end

function IsInGroup() return true end
function IsInRaid() return false end
function IsInGuild() return true end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return false end
function GetCursorPosition() return 500, 500 end
function date(fmt) return "[12:34] " end

C_GamePad = {
    IsEnabled = function() return mockGamePadEnabled end,
}

C_ChatInfo = {
    SendChatMessage = function(msg, chatType, _, target)
        table.insert(sentMessages, { msg = msg, chatType = chatType, target = target })
    end,
}

ChatFrameUtil = {
    AddMessageEventFilter = function(evt, fn)
        registeredFilters[evt] = registeredFilters[evt] or {}
        table.insert(registeredFilters[evt], fn)
    end,
    RemoveMessageEventFilter = function() end,
}

Menu = {
    ModifyMenu = function(tag, fn)
        modifiedMenus[tag] = fn
    end,
}

C_Timer = {
    After = function(_, fn) fn() end,
}

Settings = {
    RegisterCanvasLayoutCategory = function(panel, name) return { panel = panel, name = name } end,
    RegisterAddOnCategory = function() end,
}

function hooksecurefunc() end
function SetItemRef() end
function SetChatColorNameByClass() end
function FCF_StartAlertFlash() end

-- Lightweight Frame Mock
local function MakeMockFrame(frameType, name, parent)
    local f = {
        _type = frameType,
        _name = name,
        _parent = parent,
        _shown = true,
        _scripts = {},
        _messages = {},
        _font = "Fonts\\ARKai_T.ttf",
        _fontSize = 14,
        _fontFlags = "",
        _width = 400,
        _height = 200,
        _scrollUpCount = 0,
        _scrollDownCount = 0,
        _scrollBottomCount = 0,
        _checked = false,
        _value = 0,
        _text = "",
        _enabled = true,
        _points = {},
    }
    if name then _G[name] = f end
    function f:SetSize(w, h) self._width, self._height = w, h end
    function f:SetWidth(w) self._width = w end
    function f:SetHeight(h) self._height = h end
    function f:GetWidth() return self._width end
    function f:GetHeight() return self._height end
    function f:GetCenter() return 600, 600 end
    function f:GetEffectiveScale() return 1 end
    function f:SetPoint(point, rel, relPoint, x, y)
        table.insert(self._points, { point, rel, relPoint, x or 0, y or 0 })
    end
    function f:ClearAllPoints() self._points = {} end
    function f:GetNumPoints() return #self._points end
    function f:GetPoint(idx)
        local pt = self._points[idx]
        if pt then
            return pt[1], pt[2], pt[3], pt[4], pt[5]
        end
    end
    function f:SetFrameStrata() end
    function f:SetFrameLevel() end
    function f:SetClampedToScreen() end
    function f:SetMovable() end
    function f:EnableMouse() end
    function f:EnableMouseWheel() end
    function f:EnableGamePadButton(v) self._gpEnabled = v end
    function f:RegisterForDrag() end
    function f:RegisterForClicks() end
    function f:SetBackdrop() end
    function f:SetBackdropColor() end
    function f:SetBackdropBorderColor() end
    function f:SetAlpha() end
    function f:Show()
        self._shown = true
        if self._scripts.OnShow then self._scripts.OnShow(self) end
    end
    function f:Hide() self._shown = false end
    function f:SetShown(v) if v then self:Show() else self:Hide() end end
    function f:IsShown() return self._shown end
    function f:Enable() self._enabled = true end
    function f:Disable() self._enabled = false end
    function f:SetChecked(v) self._checked = v and true or false end
    function f:GetChecked() return self._checked end
    function f:SetText(t) self._text = tostring(t or "") end
    function f:GetText() return self._text end
    function f:SetJustifyH() end
    function f:SetTextColor() end
    function f:SetMultiLine() end
    function f:SetMaxLetters() end
    function f:SetAutoFocus() end
    function f:SetFontObject() end
    function f:SetFocus() end
    function f:ClearFocus() end
    function f:HighlightText() end
    function f:SetScrollChild() end
    function f:SetVerticalScroll() end
    function f:SetOrientation() end
    function f:SetMinMaxValues() end
    function f:SetValueStep() end
    function f:SetObeyStepOnDrag() end
    function f:SetThumbTexture() end
    function f:SetHighlightTexture() end
    function f:SetValue(v)
        self._value = v
        if self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, v) end
    end
    function f:SetFading() end
    function f:SetMaxLines(n) self._maxLines = n end
    function f:SetResizeBounds() end
    function f:SetClampRectInsets() end
    function f:SetAltArrowKeyMode() end
    function f:GetFont() return self._font, self._fontSize, self._fontFlags end
    function f:SetFont(p, s, fl) self._font, self._fontSize, self._fontFlags = p, s, fl end
    function f:ScrollUp() self._scrollUpCount = self._scrollUpCount + 1 end
    function f:ScrollDown() self._scrollDownCount = self._scrollDownCount + 1 end
    function f:ScrollToBottom() self._scrollBottomCount = self._scrollBottomCount + 1 end
    function f:ScrollToTop() end
    function f:PageUp() end
    function f:PageDown() end
    function f:AddMessage(msg) table.insert(self._messages, msg) end
    function f:GetNumMessages() return #self._messages end
    function f:GetMessageInfo(i) return self._messages[i] end
    function f:RegisterEvent() end
    function f:SetScript(ev, fn) self._scripts[ev] = fn end
    function f:HookScript(ev, fn)
        local prev = self._scripts[ev]
        self._scripts[ev] = function(...)
            if prev then prev(...) end
            fn(...)
        end
    end
    function f:CreateFontString() return MakeMockFrame("FontString") end
    function f:CreateTexture()
        local t = MakeMockFrame("Texture")
        function t:SetTexture() end
        function t:SetTexCoord() end
        function t:SetColorTexture() end
        function t:SetVertexColor() end
        function t:AddMaskTexture() end
        return t
    end
    function f:CreateMaskTexture()
        local t = MakeMockFrame("MaskTexture")
        function t:SetTexture() end
        return t
    end
    return f
end

function CreateFrame(frameType, name, parent)
    return MakeMockFrame(frameType, name, parent)
end

UIParent = CreateFrame("Frame", "UIParent")
Minimap = CreateFrame("Frame", "Minimap")
GameTooltip = CreateFrame("Frame", "GameTooltip")
function GameTooltip:SetOwner() end
function GameTooltip:AddLine() end
function GameTooltip:SetHyperlink() end

for i = 1, NUM_CHAT_WINDOWS do
    CreateFrame("ScrollingMessageFrame", "ChatFrame" .. i, UIParent)
    CreateFrame("EditBox", "ChatFrame" .. i .. "EditBox", UIParent)
    CreateFrame("Frame", "ChatFrame" .. i .. "ButtonFrame", UIParent)
end
DEFAULT_CHAT_FRAME = ChatFrame1
SELECTED_CHAT_FRAME = ChatFrame1
GENERAL_CHAT_DOCK = { DOCKED_CHAT_FRAMES = { ChatFrame1, ChatFrame2, ChatFrame3 } }
function FCF_SelectDockFrame(cf)
    SELECTED_CHAT_FRAME = cf
end

-- ===== Load All ForeverChatter Files in TOC Order =====
local NS = {}
local baseDir = "projects/ForeverChatter/"
local files = {
    "Core.lua",
    "MsgTrim.lua",
    "CopyChat.lua",
    "ChatEnhance.lua",
    "ChatFilter.lua",
    "GamePadChat.lua",
    "Options.lua",
    "Minimap.lua",
}

for _, filename in ipairs(files) do
    local chunk, err = loadfile(baseDir .. filename)
    assertTrue(chunk ~= nil, "loadfile " .. filename .. " (" .. tostring(err) .. ")")
    if chunk then
        chunk("ForeverChatter", NS)
    end
end

-- Initialize addon lifecycle
NS.InitDB()
NS.InitChatEnhance()
NS.InitChatFilter()
NS.InitGamePadChat()
NS.InitMinimapButton()
NS.RegisterBlizzardOptionsShortcut()
NS.ApplyAllSettings()

-- ===== 1. ChatEnhance & Secret Values Tests =====
local fmtMsg = NS.FormatChatMessage("|Hchannel:channel:1|h[1. 综合 - 奥格瑞玛]|h 有人打怒焰吗")
assertTrue(fmtMsg:find("%[1%.综%]") ~= nil, "Shortens Chinese General channel")
assertTrue(fmtMsg:find("%[12:34%]") ~= nil, "Prepends timestamp")

local guildFmt = NS.FormatChatMessage("|Hchannel:GUILD|h[公会]|h 晚上开团")
assertTrue(guildFmt:find("%[会%]") ~= nil, "Shortens Guild channel")

-- Secret value passthrough
local secretOut = NS.FormatChatMessage(SECRET_SENTINEL)
assertEq(secretOut, SECRET_SENTINEL, "FormatChatMessage safely passes through secret values")

-- URL Copy highlighting
local urlOut, urlChanged = NS.HighlightUrls("来看攻略 https://example.com/wow-forever 很详细")
assertTrue(urlChanged, "HighlightUrls detects https URL")
assertTrue(urlOut:find("|Hfchatterurl:https://example.com/wow%-forever|h") ~= nil, "HighlightUrls wraps URL hyperlink")

-- ===== 1b. Configurable EditBox Position Tests =====
assertEq(NS.db.editBoxPosition, "bottom", "Default editBoxPosition is bottom")
assertEq(ChatFrame1EditBox._points[1][1], "TOPLEFT", "Bottom mode anchors editBox TOPLEFT")
assertEq(ChatFrame1EditBox._points[1][3], "BOTTOMLEFT", "Bottom mode anchors editBox to ChatFrame BOTTOMLEFT")

NS.SetEditBoxPosition("top")
assertEq(NS.db.editBoxPosition, "top", "SetEditBoxPosition switches to top")
assertEq(NS.db.editBoxOnTop, true, "Legacy editBoxOnTop stays synced on top")
assertEq(ChatFrame1EditBox._points[1][1], "BOTTOMLEFT", "Top mode anchors editBox BOTTOMLEFT")
assertEq(ChatFrame1EditBox._points[1][3], "TOPLEFT", "Top mode anchors editBox to ChatFrame TOPLEFT")

NS.SetEditBoxPosition("free")
assertEq(NS.db.editBoxPosition, "free", "SetEditBoxPosition switches to free")
assertEq(NS.db.editBoxOnTop, false, "Legacy editBoxOnTop is false in free mode")
assertEq(ChatFrame1EditBox._points[1][2], UIParent, "Free mode anchors editBox to UIParent")

NS.SetEditBoxMoverShown(true)
assertTrue(NS.IsEditBoxMoverShown(), "EditBox mover shows when unlocked")
NS.SetEditBoxPosition("bottom")
assertEq(NS.IsEditBoxMoverShown(), false, "Switching away from free hides mover")

-- ===== 2. CopyChat Tests =====
local stripped = NS.StripEscapeCodes("|cff8899aa[12:34] |r|Hplayer:张三|h[张三]|h: 出了 |cffa335ee|Hitem:19019|h[逐风者的祝福之剑]|h|r")
assertEq(stripped, "[12:34] [张三]: 出了 [逐风者的祝福之剑]", "StripEscapeCodes keeps readable text")

ChatFrame1._messages = { "第一行", SECRET_SENTINEL, "|cffff0000第二行|r" }
local copied = NS.CollectChatLines(ChatFrame1)
assertEq(#copied, 2, "CollectChatLines skips secret values safely")
assertEq(copied[2], "第二行", "CollectChatLines strips color codes")

-- ===== 3. MsgTrim Tests =====
local removedChars, trimmedChars = NS.TrimMessage("啊啊啊啊啊啊啊收矿石！！！！！！")
assertTrue(removedChars > 0, "TrimMessage collapses repeated chars and symbols")
assertTrue(#trimmedChars < #"啊啊啊啊啊啊啊收矿石！！！！！！", "TrimMessage shortens spam")

local itemLink = "|cffa335ee|Hitem:19019::::::::60:::::|h[逐风者的祝福之剑]|h|r"
local _, trimmedWithLink = NS.TrimMessage("出售" .. itemLink .. "！！！！！！")
assertTrue(trimmedWithLink:find(itemLink, 1, true) ~= nil, "TrimMessage preserves item hyperlinks intact")

local dupSentence = "MC金团来治疗来DPS马上开组MC金团来治疗来DPS马上开组"
local removedSent, trimmedSent = NS.TrimMessage(dupSentence)
assertTrue(removedSent > 0, "TrimMessage trims duplicated sentences")
assertTrue(#trimmedSent < #dupSentence, "TrimMessage produces shorter deduplicated sentence")

-- ===== 4. ChatFilter Tests =====
-- Keyword blacklist
local blocked1 = NS.EvaluateChannelMessage("CHAT_MSG_CHANNEL", "专业代练1-60纯手工", "广告哥-无限服", "", 4, "大脚世界频道", 1001, "Player-1")
assertTrue(blocked1, "Blocks blacklisted keyword")

-- Own message never blocked even if containing blacklist word
local blockedSelf = NS.EvaluateChannelMessage("CHAT_MSG_CHANNEL", "别理代练", "测试玩家-无限服", "", 4, "大脚世界频道", 1002, "Player-self")
assertEq(blockedSelf, false, "Never blocks own message")

-- Player blocklist
assertTrue(NS.AddBlockedPlayer("讨厌鬼-无限服"), "AddBlockedPlayer succeeds")
local blockedPlayer = NS.EvaluateChannelMessage("CHAT_MSG_CHANNEL", "正常说话内容", "讨厌鬼-无限服", "", 4, "大脚世界频道", 1003, "Player-2")
assertTrue(blockedPlayer, "Blocks player in blocklist")
assertTrue(NS.RemoveBlockedPlayer("讨厌鬼"), "RemoveBlockedPlayer succeeds")
local unblockedPlayer = NS.EvaluateChannelMessage("CHAT_MSG_CHANNEL", "正常说话内容", "讨厌鬼-无限服", "", 4, "大脚世界频道", 1004, "Player-2")
assertEq(unblockedPlayer, false, "Allows player after unblock")

-- Same-player throttle
mockNow = 200
local firstMsg = NS.EvaluateChannelMessage("CHAT_MSG_CHANNEL", "通灵学院来T", "正常人-无限服", "", 4, "大脚世界频道", 2001, "Player-3")
assertEq(firstMsg, false, "Allows first message from player")
mockNow = 203
local spamMsg = NS.EvaluateChannelMessage("CHAT_MSG_CHANNEL", "通灵学院来T", "正常人-无限服", "", 4, "大脚世界频道", 2002, "Player-3")
assertTrue(spamMsg, "Throttles rapid repeat from same player within interval")
mockNow = 215
local afterCooldown = NS.EvaluateChannelMessage("CHAT_MSG_CHANNEL", "通灵学院来T", "正常人-无限服", "", 4, "大脚世界频道", 2003, "Player-3")
assertEq(afterCooldown, false, "Allows message after throttle interval")

-- Whitelist forwarding & white-only mode
NS.AddToList(NS.db.whitelist, "黑石深渊")
NS.db.filterForwardWhitelist = true
NS.db.filterForwardFrame = 2
NS.db.filterWhiteOnly = true
ChatFrame2._messages = {}

local nonWhiteBlocked = NS.EvaluateChannelMessage("CHAT_MSG_CHANNEL", "血色修道院来法师", "路人甲-无限服", "", 4, "寻求组队", 3001, "Player-4")
assertTrue(nonWhiteBlocked, "Blocks non-whitelist message in white-only mode")
local whiteAllowed = NS.EvaluateChannelMessage("CHAT_MSG_CHANNEL", "黑石深渊救元帅来奶", "路人乙-无限服", "", 4, "寻求组队", 3002, "Player-5")
assertEq(whiteAllowed, false, "Allows whitelist message in white-only mode")
assertEq(#ChatFrame2._messages, 1, "Forwards whitelist message to target ChatFrame")

-- Secret message safe passthrough in filter
local secretBlocked = NS.EvaluateChannelMessage("CHAT_MSG_CHANNEL", SECRET_SENTINEL, "路人丙-无限服", "", 4, "大脚世界频道", 3003, "Player-6")
assertEq(secretBlocked, false, "ChatFilter safely passes through secret values")

-- Menu.ModifyMenu registered for 12.x right-click block
assertTrue(modifiedMenus["MENU_UNIT_FRIEND"] ~= nil, "Hooks 12.x MENU_UNIT_FRIEND context menu")

-- ===== 5. GamePadChat State Machine Tests =====
mockInCombat = true
assertEq(NS.EnterGamePadFocus(), false, "Cannot enter GamePad focus during combat")
mockInCombat = false

assertTrue(NS.EnterGamePadFocus(), "Enters GamePad focus out of combat")
assertTrue(NS.IsGamePadFocusActive(), "Focus active flag is true")

-- Scrolling & bottom
local prevUp = ChatFrame1._scrollUpCount
NS.HandleGamePadButton("PADDUP")
assertEq(ChatFrame1._scrollUpCount, prevUp + NS.db.gamepadScrollStep, "PADDUP scrolls up by gamepadScrollStep")

NS.HandleGamePadButton("PAD4")
assertEq(ChatFrame1._scrollBottomCount, 1, "PAD4 (Y) scrolls to bottom")

-- Tab cycling
NS.HandleGamePadButton("PADRSHOULDER")
assertEq(SELECTED_CHAT_FRAME, ChatFrame2, "RB cycles to next chat tab")
NS.HandleGamePadButton("PADLSHOULDER")
assertEq(SELECTED_CHAT_FRAME, ChatFrame1, "LB cycles back to previous chat tab")

-- Zoom mode toggle
NS.HandleGamePadButton("PAD3")
assertTrue(NS.IsGamePadZoomActive(ChatFrame1), "PAD3 (X) enables large-text reading zoom")
assertEq(ChatFrame1._fontSize, NS.db.gamepadZoomFontSize, "Zoom mode increases chat font size")

-- Quick Phrase panel & send
sentMessages = {}
NS.HandleGamePadButton("PAD1") -- open quick phrase panel
NS.HandleGamePadButton("PADDDOWN") -- move to phrase #2 ("进组")
NS.HandleGamePadButton("PAD1") -- send phrase #2
assertEq(#sentMessages, 1, "Quick phrase sends 1 message via C_ChatInfo.SendChatMessage")
assertEq(sentMessages[1].msg, "进组", "Sent selected quick phrase text")
assertEq(sentMessages[1].chatType, "PARTY", "Auto-selected PARTY channel while in group")

-- Exit focus mode restores zoom
NS.HandleGamePadButton("PAD2")
assertEq(NS.IsGamePadFocusActive(), false, "PAD2 (B) exits GamePad focus")
assertEq(NS.IsGamePadZoomActive(), false, "Exiting focus restores zoom state")
assertEq(ChatFrame1._fontSize, NS.db.fontSize, "Exiting focus restores normal font size")

-- ===== 6. Options Dialog & Minimap Tests =====
NS.ToggleConfigWindow()
assertTrue(ForeverChatterConfigFrame ~= nil and ForeverChatterConfigFrame:IsShown(), "Options config window opens cleanly")
NS.RefreshConfigWindow("测试状态")
NS.ToggleConfigWindow()
assertEq(ForeverChatterConfigFrame:IsShown(), false, "Options config window toggles closed")
assertTrue(ForeverChatterMinimapButton ~= nil, "Minimap button initialized")

print(string.format("\nForeverChatter Offline Test Result: %d passed, %d failed", passed, failed))
if failed > 0 then
    os.exit(1)
end
