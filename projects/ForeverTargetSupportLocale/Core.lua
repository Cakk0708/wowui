local ADDON, NS = ...

local Core = {}
NS.Core = Core

local FTS_DEFAULT_FONT = "Fonts\\FRIZQT__.TTF"
local BINDING_HEADER_ORIG = "Forever Target Support"
local BINDING_NAME_ORIG = "Friendly arrow on target (on / off)"

local KNOWN_FRAMES = {
    "ForeverTargetSupportMinimapButton",
    "ForeverTargetSupportOptions",
    "ForeverTargetSupportPreview",
    "ForeverTargetSupportCounter",
    "ForeverTargetSupportShare",
    "ForeverTargetSupportPopup",
    "ForeverTargetSupportMarkButton",
}

local db
local hookedFrames = {}
local hookedFrameCount = 0
local hookedArrows = {}
local hookedArrowList = {}
local hookedArrowCount = 0
local hookedObjects = {}
local hookedTooltips = {}
local hookedSpecialButtons = {}
local hookedFonts = {}
local trackedObjects = {}
local trackedList = {}
local applyingText = {}
local applyingFont = {}
local lastUIParentChildren = -1
local entryPointsHooked = false
local lazyTicker = nil

---------------------------------------------------------------------------
-- Language state
---------------------------------------------------------------------------
local function EnsureDB()
    if not db then
        ForeverTargetSupportLocaleDB = ForeverTargetSupportLocaleDB or {}
        db = ForeverTargetSupportLocaleDB
    end
    local normalized = NS.NormalizeMode(db.language)
    db.language = normalized or "auto"
    return db
end

function NS.GetClientLocale()
    if GetLocale then
        local ok, loc = pcall(GetLocale)
        if ok and type(loc) == "string" and loc ~= "" then
            return loc
        end
    end
    return "enUS"
end

function NS.GetLanguageMode()
    return EnsureDB().language
end

function NS.GetActiveLanguage()
    return NS.ResolveLanguage(NS.GetLanguageMode(), NS.GetClientLocale())
end

function NS.IsChinese()
    return NS.GetActiveLanguage() == "zhCN"
end

function NS.GetModeDisplayName(mode, uiLang)
    local L = NS.L(uiLang or NS.GetActiveLanguage())
    if mode == "zhCN" then
        return L.modeZh
    elseif mode == "enUS" then
        return L.modeEn
    end
    return L.modeAuto
end

function NS.GetActiveDisplayName(uiLang)
    local active = NS.GetActiveLanguage()
    local L = NS.L(uiLang or active)
    return (active == "zhCN") and L.zhFullName or L.enFullName
end

function NS.GetHookedFrameCount()
    return hookedFrameCount
end

function NS.GetHookedArrowCount()
    return hookedArrowCount
end

function NS.Print(msg)
    local L = NS.L(NS.GetActiveLanguage())
    print(L.prefix .. ": " .. tostring(msg))
end

---------------------------------------------------------------------------
-- CJK font support (counter text, quest progress text, distance text)
---------------------------------------------------------------------------
local function GetCJKFont()
    if GameFontNormal and GameFontNormal.GetFont then
        local ok, fontPath = pcall(GameFontNormal.GetFont, GameFontNormal)
        if ok and type(fontPath) == "string" and fontPath ~= "" then
            return fontPath
        end
    end
    if type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT ~= "" then
        return STANDARD_TEXT_FONT
    end
    return "Fonts\\ARKai_T.ttf"
end

local function ApplyDynamicFont(fs, useCJK, defaultSize, defaultFlags)
    if not fs or not fs.GetFont or not fs.SetFont then
        return
    end
    local ok, curFont, size, flags = pcall(fs.GetFont, fs)
    if not ok then
        return
    end
    size = (type(size) == "number" and size > 0) and math.floor(size + 0.5) or (defaultSize or 12)
    flags = (type(flags) == "string" and flags ~= "") and flags or (defaultFlags or "OUTLINE")

    applyingFont[fs] = true
    if useCJK then
        local cjk = GetCJKFont()
        if cjk and cjk ~= FTS_DEFAULT_FONT then
            if curFont ~= cjk then
                pcall(fs.SetFont, fs, cjk, size, flags)
            end
        else
            local setOk, loaded = pcall(fs.SetFont, fs, "Fonts\\ARKai_T.ttf", size, flags)
            if not (setOk and loaded) then
                pcall(fs.SetFont, fs, cjk or FTS_DEFAULT_FONT, size, flags)
            end
        end
    else
        if curFont ~= FTS_DEFAULT_FONT then
            pcall(fs.SetFont, fs, FTS_DEFAULT_FONT, size, flags)
        end
    end
    applyingFont[fs] = nil
end

local function ShouldUseQuestCJKFont()
    return NS.IsChinese() or NS.IsChineseLocale(NS.GetClientLocale())
end

local function HookFontGuard(fs, mode, defaultSize, defaultFlags)
    if not fs or hookedFonts[fs] or not hooksecurefunc or not fs.SetFont then
        return
    end
    hookedFonts[fs] = true
    hooksecurefunc(fs, "SetFont", function(self, fontPath, size, flags)
        if applyingFont[self] then
            return
        end
        local needCJK = (mode == "quest") and ShouldUseQuestCJKFont() or NS.IsChinese()
        if needCJK and type(fontPath) == "string" and fontPath:lower():find("frizqt__", 1, true) then
            local nextSize = (type(size) == "number" and size > 0) and math.floor(size + 0.5) or defaultSize
            local nextFlags = (type(flags) == "string" and flags ~= "") and flags or defaultFlags
            ApplyDynamicFont(self, true, nextSize, nextFlags)
        end
    end)
end

local function ResizeCounter(counter)
    if not counter or not counter.num or not counter.text or not counter.SetSize then
        return
    end
    local nw = (counter.num.GetStringWidth and counter.num:GetStringWidth()) or 0
    local tw = (counter.text.GetStringWidth and counter.text:GetStringWidth()) or 0
    local nh = (counter.num.GetStringHeight and counter.num:GetStringHeight()) or 20
    local th = (counter.text.GetStringHeight and counter.text:GetStringHeight()) or 20
    if nw > 0 or tw > 0 then
        pcall(counter.SetSize, counter, nw + tw + 20, math.max(nh, th, 20) + 8)
    end
end

---------------------------------------------------------------------------
-- Keybinding labels
---------------------------------------------------------------------------
function NS.ApplyBindings()
    local lang = NS.GetActiveLanguage()
    _G.BINDING_HEADER_FOREVERTARGETSUPPORT = NS.Translate(BINDING_HEADER_ORIG, lang)
    _G.BINDING_NAME_FOREVERTARGETSUPPORT_MARK = NS.Translate(BINDING_NAME_ORIG, lang)
end

---------------------------------------------------------------------------
-- Non-invasive text & tooltip hooking
---------------------------------------------------------------------------
local function ApplyEntry(entry, isLiveRefresh)
    local obj = entry.obj
    local orig = entry.original
    local lang = NS.GetActiveLanguage()

    if entry.fontKind == "counter" then
        ApplyDynamicFont(obj, lang == "zhCN", 22, "THICKOUTLINE")
    elseif entry.fontKind == "yards" then
        ApplyDynamicFont(obj, lang == "zhCN", 14, "OUTLINE")
    end

    if not orig or orig == "" then
        return
    end
    local target = NS.Translate(orig, lang)

    local current = obj.GetText and obj:GetText()
    if current ~= target then
        applyingText[obj] = true
        pcall(obj.SetText, obj, target)
        applyingText[obj] = nil
    end

    if entry.fontKind == "counter" and isLiveRefresh then
        local counter = _G.ForeverTargetSupportCounter
        if counter and counter.text == obj then
            ResizeCounter(counter)
        end
    end
end

local function TrackTextObject(obj, fontKind)
    if not obj or trackedObjects[obj] then
        return
    end
    if not obj.GetText or not obj.SetText then
        return
    end

    local ok, cur = pcall(obj.GetText, obj)
    local entry = {
        obj = obj,
        original = (ok and type(cur) == "string") and cur or nil,
        fontKind = fontKind or nil,
    }
    trackedObjects[obj] = entry
    trackedList[#trackedList + 1] = entry

    if hooksecurefunc then
        hooksecurefunc(obj, "SetText", function(self, text)
            if applyingText[self] then
                return
            end
            if type(text) == "string" then
                entry.original = text
            else
                entry.original = nil
            end
            ApplyEntry(entry, false)
        end)
    end

    ApplyEntry(entry, true)
end

local function TranslateOwnerTooltip(owner, isMinimapButton)
    local tooltip = _G.GameTooltip
    if not tooltip or not tooltip.IsShown or not tooltip:IsShown() then
        return
    end
    if tooltip.GetOwner and tooltip:GetOwner() ~= owner then
        return
    end

    local lang = NS.GetActiveLanguage()
    local changed = false

    if lang == "zhCN" then
        local numLines = (tooltip.NumLines and tooltip:NumLines()) or 0
        for i = 1, numLines do
            local left = _G["GameTooltipTextLeft" .. i]
            if left and left.GetText and left.SetText then
                local ok, txt = pcall(left.GetText, left)
                if ok and type(txt) == "string" and txt ~= "" then
                    local translated = NS.Translate(txt, lang)
                    if translated ~= txt then
                        pcall(left.SetText, left, translated)
                        changed = true
                    end
                end
            end
        end
    end

    if isMinimapButton and tooltip.AddLine then
        local L = NS.L(lang)
        local mode = NS.GetLanguageMode()
        local detail
        if mode == "auto" then
            detail = string.format(L.autoShort, NS.IsChinese() and L.zhName or L.enName)
        else
            detail = NS.GetActiveDisplayName(lang)
        end
        pcall(tooltip.AddLine, tooltip, string.format(L.minimapLangLine, detail), 0.55, 0.85, 1)
        changed = true
    end

    if changed and tooltip.Show then
        pcall(tooltip.Show, tooltip)
    end
end

local function HookButtonTooltip(btn, isMinimapButton)
    if not btn or hookedTooltips[btn] or not btn.HookScript then
        return
    end
    if not isMinimapButton and (not btn.GetScript or not btn:GetScript("OnEnter")) then
        return
    end
    hookedTooltips[btn] = true
    btn:HookScript("OnEnter", function(self)
        TranslateOwnerTooltip(self, isMinimapButton)
    end)
end

local function IsObjectType(obj, kind)
    if not obj or not obj.IsObjectType then
        return false
    end
    local ok, res = pcall(obj.IsObjectType, obj, kind)
    return ok and res == true
end

local function HookSpecialButtonBehavior(btn, rootName)
    if not btn or hookedSpecialButtons[btn] or not btn.HookScript then
        return
    end
    local entry = trackedObjects[btn]
    local orig = entry and entry.original
    if rootName == "ForeverTargetSupportOptions" then
        if orig == "Export" or orig == "Import" or orig == "Preview" then
            hookedSpecialButtons[btn] = true
            btn:HookScript("OnClick", function()
                NS.ScanKnownFrames()
            end)
        elseif btn.text and btn.GetScript and btn:GetScript("OnClick") then
            -- Profile dropdown button in ForeverTargetSupportOptions
            hookedSpecialButtons[btn] = true
            btn:HookScript("OnClick", function()
                if NS.CloseLanguageMenu then
                    NS.CloseLanguageMenu()
                end
            end)
        end
    end
end

local function HookFrameTree(frame, rootName)
    if not frame or frame._ftsLocaleOwned or hookedObjects[frame] then
        return
    end
    -- Never touch user input EditBoxes (profile rename or FTS1 export/import box)
    if IsObjectType(frame, "EditBox") then
        return
    end
    hookedObjects[frame] = true

    local isButton = IsObjectType(frame, "Button")
    local buttonFS = nil
    if isButton then
        if frame.GetFontString then
            local ok, fs = pcall(frame.GetFontString, frame)
            if ok then
                buttonFS = fs
            end
        end
        if not IsObjectType(frame, "CheckButton") then
            local ok, txt = pcall(frame.GetText, frame)
            if ok and type(txt) == "string" and txt ~= "" then
                TrackTextObject(frame, nil)
            end
        end
        HookButtonTooltip(frame, rootName == "ForeverTargetSupportMinimapButton")
        HookSpecialButtonBehavior(frame, rootName)
    end

    if frame.GetRegions then
        local regions = { frame:GetRegions() }
        for _, region in ipairs(regions) do
            if region and not region._ftsLocaleOwned and region ~= buttonFS then
                if IsObjectType(region, "FontString") then
                    local fontKind = (rootName == "ForeverTargetSupportCounter" and frame.text == region) and "counter" or nil
                    TrackTextObject(region, fontKind)
                end
            end
        end
    end

    if frame.GetChildren then
        local children = { frame:GetChildren() }
        for _, child in ipairs(children) do
            HookFrameTree(child, rootName)
        end
    end
end

local function HookSingleFrame(name, frame)
    if not frame or hookedFrames[name] then
        return
    end
    hookedFrames[name] = frame
    hookedFrameCount = hookedFrameCount + 1

    HookFrameTree(frame, name)

    if name == "ForeverTargetSupportOptions" then
        if NS.AttachOptionsLanguageSelector then
            NS.AttachOptionsLanguageSelector(frame)
        end
        if frame.HookScript then
            frame:HookScript("OnShow", function()
                NS.ScanKnownFrames()
                NS.RefreshAll(false)
            end)
            frame:HookScript("OnHide", function()
                if NS.CloseLanguageMenu then
                    NS.CloseLanguageMenu()
                end
            end)
        end
    elseif name == "ForeverTargetSupportMinimapButton" then
        if frame.HookScript then
            frame:HookScript("OnClick", function()
                NS.ScanKnownFrames()
            end)
        end
    elseif name == "ForeverTargetSupportShare"
        or name == "ForeverTargetSupportPreview"
        or name == "ForeverTargetSupportPopup" then
        if frame.HookScript then
            frame:HookScript("OnShow", function()
                HookFrameTree(frame, name)
                NS.RefreshAll(false)
            end)
        end
    end
end

---------------------------------------------------------------------------
-- Anonymous arrow frame discovery (Fixes CJK quest progress & yards text)
---------------------------------------------------------------------------
local function IsFTSArrowFrame(frame)
    if type(frame) ~= "table" then
        return false
    end
    if frame.IsForbidden then
        local ok, forbidden = pcall(frame.IsForbidden, frame)
        if not ok or forbidden then
            return false
        end
    end
    if rawget(frame, "_ftsLocaleOwned") then
        return false
    end
    -- Skip all named frames (never touch Blizzard UI frames)
    if frame.GetName then
        local ok, name = pcall(frame.GetName, frame)
        if not ok or name ~= nil then
            return false
        end
    end
    local qtext = rawget(frame, "qtext")
    local yards = rawget(frame, "yards")
    local quest = rawget(frame, "quest")
    local cross = rawget(frame, "cross")
    local line = rawget(frame, "line")
    local tex = rawget(frame, "tex")
    local num = rawget(frame, "num")
    if not (qtext and yards and quest and cross and line and tex and num) then
        return false
    end
    return IsObjectType(qtext, "FontString")
        and IsObjectType(yards, "FontString")
        and IsObjectType(num, "FontString")
        and IsObjectType(quest, "Texture")
        and IsObjectType(cross, "Texture")
        and IsObjectType(line, "Texture")
        and IsObjectType(tex, "Texture")
end

local function HookArrowFrame(arrow)
    if not arrow or hookedArrows[arrow] then
        return
    end
    hookedArrows[arrow] = true
    hookedArrowCount = hookedArrowCount + 1
    hookedArrowList[hookedArrowCount] = arrow

    local qtext = rawget(arrow, "qtext")
    if qtext then
        HookFontGuard(qtext, "quest", 12, "OUTLINE")
        ApplyDynamicFont(qtext, ShouldUseQuestCJKFont(), 12, "OUTLINE")
    end

    local yards = rawget(arrow, "yards")
    if yards then
        HookFontGuard(yards, "yards", 14, "OUTLINE")
        TrackTextObject(yards, "yards")
    end
end

function NS.ScanArrowFrames(force)
    local parent = _G.UIParent
    if not parent or not parent.GetChildren then
        return
    end
    if not force and parent.GetNumChildren then
        local ok, count = pcall(parent.GetNumChildren, parent)
        if ok and count == lastUIParentChildren and hookedArrowCount > 0 then
            return
        end
        if ok then
            lastUIParentChildren = count
        end
    elseif parent.GetNumChildren then
        local ok, count = pcall(parent.GetNumChildren, parent)
        if ok then
            lastUIParentChildren = count
        end
    end

    local children = { parent:GetChildren() }
    for _, child in ipairs(children) do
        if not hookedArrows[child] and IsFTSArrowFrame(child) then
            HookArrowFrame(child)
        end
    end
end

function NS.ScanKnownFrames()
    for _, name in ipairs(KNOWN_FRAMES) do
        local frame = _G[name]
        if frame and not hookedFrames[name] then
            HookSingleFrame(name, frame)
        end
    end
    NS.ScanArrowFrames(false)
    if hookedFrameCount >= #KNOWN_FRAMES and lazyTicker and lazyTicker.Cancel then
        lazyTicker:Cancel()
        lazyTicker = nil
    end
end

function NS.RefreshAll(rescan)
    if rescan ~= false then
        NS.ScanKnownFrames()
    end
    NS.ApplyBindings()
    local useQuestCJK = ShouldUseQuestCJKFont()
    for _, arrow in ipairs(hookedArrowList) do
        local qtext = rawget(arrow, "qtext")
        if qtext then
            ApplyDynamicFont(qtext, useQuestCJK, 12, "OUTLINE")
        end
    end
    for _, entry in ipairs(trackedList) do
        ApplyEntry(entry, true)
    end
    if NS.RefreshLanguageUI then
        NS.RefreshLanguageUI()
    end
end

function NS.SetLanguageMode(mode, silent)
    local normalized = NS.NormalizeMode(mode)
    if not normalized then
        if not silent then
            NS.Print(NS.L(NS.GetActiveLanguage()).invalidModeMsg)
        end
        return false
    end
    EnsureDB().language = normalized
    NS.RefreshAll(true)
    if not silent then
        local lang = NS.GetActiveLanguage()
        local L = NS.L(lang)
        NS.Print(string.format(L.switchedMsg, NS.GetActiveDisplayName(lang), NS.GetModeDisplayName(normalized, lang)))
    end
    return true
end

function NS.OpenTargetSupportOptions()
    if type(_G.ForeverTargetSupport_OnCompartmentClick) == "function" then
        _G.ForeverTargetSupport_OnCompartmentClick()
        NS.ScanKnownFrames()
        return true
    end
    local ftsSlash = _G.SlashCmdList and _G.SlashCmdList.FOREVERTARGETSUPPORT
    if type(ftsSlash) == "function" then
        ftsSlash("")
        NS.ScanKnownFrames()
        return true
    end
    return false
end

---------------------------------------------------------------------------
-- Slash commands & entry-point hooks
---------------------------------------------------------------------------
function NS.PrintStatus()
    local lang = NS.GetActiveLanguage()
    local L = NS.L(lang)
    NS.Print(string.format(
        L.statusFmt,
        NS.ADDON_VERSION,
        NS.GetClientLocale(),
        NS.GetModeDisplayName(NS.GetLanguageMode(), lang),
        NS.GetActiveDisplayName(lang),
        hookedFrameCount,
        hookedArrowCount
    ))
end

function NS.PrintHelp()
    local L = NS.L(NS.GetActiveLanguage())
    NS.Print(L.helpHeader)
    print(L.helpToggle)
    print(L.helpAuto)
    print(L.helpZh)
    print(L.helpEn)
    print(L.helpStatus)
    print(L.helpFtsLang)
end

function NS.HandleSlashCommand(msg)
    local raw = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd = raw:lower()

    if cmd == "" then
        if not NS.OpenTargetSupportOptions() then
            NS.PrintStatus()
        end
        return
    end

    if cmd == "help" or cmd == "?" then
        NS.PrintHelp()
        return
    end

    if cmd == "status" then
        NS.ScanKnownFrames()
        NS.PrintStatus()
        return
    end

    local normalized = NS.NormalizeMode(raw)
    if normalized then
        NS.SetLanguageMode(normalized, false)
        return
    end

    NS.Print(NS.L(NS.GetActiveLanguage()).invalidModeMsg)
end

local function HookEntryPoints()
    if entryPointsHooked then
        return
    end
    entryPointsHooked = true

    if _G.SlashCmdList and type(_G.SlashCmdList.FOREVERTARGETSUPPORT) == "function" then
        local origSlash = _G.SlashCmdList.FOREVERTARGETSUPPORT
        _G.SlashCmdList.FOREVERTARGETSUPPORT = function(msg, editBox)
            local raw = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
            local cmd, rest = raw:lower():match("^(%S+)%s*(.*)$")
            if cmd == "lang" or cmd == "locale" or cmd == "language" then
                if rest == "" then
                    NS.PrintStatus()
                else
                    NS.HandleSlashCommand(rest)
                end
                return
            end
            origSlash(msg, editBox)
            NS.ScanKnownFrames()
        end
    end

    if hooksecurefunc and type(_G.ForeverTargetSupport_OnCompartmentClick) == "function" then
        hooksecurefunc("ForeverTargetSupport_OnCompartmentClick", function()
            NS.ScanKnownFrames()
        end)
    end
end

_G.SLASH_FOREVERTARGETSUPPORTLOCALE1 = "/ftsl"
_G.SLASH_FOREVERTARGETSUPPORTLOCALE2 = "/ftscn"
_G.SLASH_FOREVERTARGETSUPPORTLOCALE3 = "/ftslang"
_G.SlashCmdList = _G.SlashCmdList or {}
_G.SlashCmdList.FOREVERTARGETSUPPORTLOCALE = function(msg)
    NS.HandleSlashCommand(msg)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function ScheduleScan(delay)
    if hookedFrameCount >= #KNOWN_FRAMES then
        return
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(delay or 0, NS.ScanKnownFrames)
    else
        NS.ScanKnownFrames()
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterEvent("CVAR_UPDATE")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")

ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        EnsureDB()
        NS.ApplyBindings()
    elseif event == "PLAYER_LOGIN" then
        EnsureDB()
        HookEntryPoints()
        NS.ApplyBindings()
        NS.ScanKnownFrames()
        NS.ScanArrowFrames(true)
        ScheduleScan(0)
        if NS.RegisterBlizzardSettings then
            NS.RegisterBlizzardSettings()
        end
        if C_Timer and C_Timer.NewTicker and hookedFrameCount < #KNOWN_FRAMES then
            lazyTicker = C_Timer.NewTicker(0.5, function()
                NS.ScanKnownFrames()
            end)
        end
        local lang = NS.GetActiveLanguage()
        local L = NS.L(lang)
        NS.Print(string.format(L.loadedMsg, NS.GetActiveDisplayName(lang), NS.GetModeDisplayName(NS.GetLanguageMode(), lang)))
    elseif event == "PLAYER_TARGET_CHANGED" then
        NS.ScanArrowFrames(false)
        ScheduleScan(0.25)
    elseif event == "CVAR_UPDATE" or event == "PLAYER_REGEN_ENABLED" then
        NS.ScanArrowFrames(false)
        ScheduleScan(0.05)
        ScheduleScan(0.6)
    elseif event == "PLAYER_REGEN_DISABLED" then
        ScheduleScan(0.15)
    end
end)
