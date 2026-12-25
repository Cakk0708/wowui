-- Offline unit tests for ForeverTargetSupportLocale
-- Run with: lua tests/locale.lua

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

-- Determine addon root directory relative to this script
local scriptPath = (arg and arg[0]) or "tests/locale.lua"
local addonDir = scriptPath:gsub("[/\\][^/\\]+[/\\][^/\\]+$", "")
if addonDir == scriptPath then
    addonDir = "."
end

---------------------------------------------------------------------------
-- Minimal WoW API & Frame Simulator
---------------------------------------------------------------------------
local mockLocale = "zhCN"
local hookRegistry = {}
local events = {}
local printed = {}
local registeredCategories = {}

_G.GetLocale = function() return mockLocale end
_G.InCombatLockdown = function() return false end
_G.STANDARD_TEXT_FONT = "Fonts\\ARKai_T.ttf"
_G.GameFontNormal = {
    GetFont = function() return "Fonts\\ARKai_T.ttf", 12, "" end,
}
_G.print = function(...)
    local t = {}
    for i = 1, select("#", ...) do
        t[#t + 1] = tostring(select(i, ...))
    end
    printed[#printed + 1] = table.concat(t, " ")
end

_G.hooksecurefunc = function(tbl, key, fn)
    if type(tbl) == "string" then
        fn = key
        key = tbl
        tbl = _G
    end
    local orig = tbl[key]
    assertTrue(type(orig) == "function", "hooksecurefunc target must be a function: " .. tostring(key))
    tbl[key] = function(...)
        local r1, r2, r3 = orig(...)
        fn(...)
        return r1, r2, r3
    end
    hookRegistry[#hookRegistry + 1] = { tbl = tbl, key = key }
end

_G.C_Timer = {
    After = function(_, fn) fn() end,
    NewTicker = function()
        return {
            cancelled = false,
            Cancel = function(self) self.cancelled = true end,
        }
    end,
}

local function MakeRegion(kind, parent)
    local r = {
        _kind = kind,
        _parent = parent,
        _text = nil,
        _font = "Fonts\\FRIZQT__.TTF",
        _fontSize = 12,
        _fontFlags = "",
        _shown = true,
    }
    function r:IsObjectType(k) return self._kind == k end
    function r:SetPoint() end
    function r:ClearAllPoints() end
    function r:SetAllPoints() end
    function r:SetSize(w, h) self._w, self._h = w, h end
    function r:SetWidth(w) self._w = w end
    function r:SetHeight(h) self._h = h end
    function r:SetJustifyH() end
    function r:SetColorTexture() end
    function r:SetTexture() end
    function r:SetTextColor() end
    function r:SetShown(v) self._shown = v and true or false end
    function r:Show() self._shown = true end
    function r:Hide() self._shown = false end
    function r:IsShown() return self._shown end
    function r:SetText(t) self._text = t end
    function r:GetText() return self._text end
    function r:SetFont(path, size, flags)
        self._font, self._fontSize, self._fontFlags = path, size, flags
        return true
    end
    function r:GetFont() return self._font, self._fontSize, self._fontFlags end
    function r:GetStringWidth() return self._text and (#self._text * 6) or 0 end
    function r:GetStringHeight() return self._fontSize or 14 end
    return r
end

local function MakeFrame(kind, name, parent, template)
    local f = {
        _kind = kind,
        _name = name,
        _parent = parent,
        _template = template,
        _children = {},
        _regions = {},
        _scripts = {},
        _shown = true,
        _level = parent and ((parent._level or 1) + 1) or 1,
        _text = nil,
        _checked = false,
    }
    if name then _G[name] = f end
    if parent and parent._children then
        parent._children[#parent._children + 1] = f
    end
    function f:IsObjectType(k)
        if self._kind == k then return true end
        if self._kind == "CheckButton" and k == "Button" then return true end
        return false
    end
    function f:CreateFontString()
        local fs = MakeRegion("FontString", self)
        self._regions[#self._regions + 1] = fs
        return fs
    end
    function f:CreateTexture()
        local tex = MakeRegion("Texture", self)
        self._regions[#self._regions + 1] = tex
        return tex
    end
    function f:GetRegions() return unpack(self._regions) end
    function f:GetChildren() return unpack(self._children) end
    function f:GetNumChildren() return #self._children end
    function f:GetName() return self._name end
    function f:IsForbidden() return false end
    function f:SetSize(w, h) self._w, self._h = w, h end
    function f:GetSize() return self._w or 0, self._h or 0 end
    function f:SetWidth(w) self._w = w end
    function f:SetHeight(h) self._h = h end
    function f:SetPoint() end
    function f:ClearAllPoints() end
    function f:SetAllPoints() end
    function f:SetBackdrop() end
    function f:SetBackdropColor() end
    function f:SetFrameLevel(l) self._level = l end
    function f:GetFrameLevel() return self._level end
    function f:SetFrameStrata() end
    function f:EnableMouse() end
    function f:SetChecked(v) self._checked = v and true or false end
    function f:GetChecked() return self._checked end
    function f:SetText(t) self._text = t end
    function f:GetText() return self._text end
    function f:GetFontString() return nil end
    function f:Show()
        self._shown = true
        if self._scripts.OnShow then self._scripts.OnShow(self) end
    end
    function f:Hide()
        self._shown = false
        if self._scripts.OnHide then self._scripts.OnHide(self) end
    end
    function f:SetShown(v)
        if v then self:Show() else self:Hide() end
    end
    function f:IsShown() return self._shown end
    function f:RegisterEvent(evName)
        events[evName] = events[evName] or {}
        events[evName][#events[evName] + 1] = self
    end
    function f:SetScript(scriptName, fn)
        self._scripts[scriptName] = fn
    end
    function f:GetScript(scriptName)
        return self._scripts[scriptName]
    end
    function f:HookScript(scriptName, fn)
        local orig = self._scripts[scriptName]
        self._scripts[scriptName] = function(...)
            if orig then orig(...) end
            fn(...)
        end
    end
    function f:Click()
        if self._scripts.OnClick then self._scripts.OnClick(self) end
    end
    return f
end

_G.CreateFrame = MakeFrame
_G.UIParent = MakeFrame("Frame", "UIParent")
_G.Settings = {
    RegisterCanvasLayoutCategory = function(panel, name)
        local cat = { panel = panel, name = name }
        registeredCategories[#registeredCategories + 1] = cat
        return cat
    end,
    RegisterAddOnCategory = function() end,
}

-- Mock GameTooltip
local tooltipLines = {}
_G.GameTooltip = {
    _owner = nil,
    _shown = false,
    SetOwner = function(self, owner)
        self._owner = owner
        tooltipLines = {}
        for i = 1, 10 do _G["GameTooltipTextLeft" .. i] = nil end
    end,
    GetOwner = function(self) return self._owner end,
    SetText = function(self, text)
        local fs = MakeRegion("FontString", self)
        fs:SetText(text)
        tooltipLines = { fs }
        _G.GameTooltipTextLeft1 = fs
    end,
    AddLine = function(self, text)
        local fs = MakeRegion("FontString", self)
        fs:SetText(text)
        tooltipLines[#tooltipLines + 1] = fs
        _G["GameTooltipTextLeft" .. #tooltipLines] = fs
    end,
    NumLines = function() return #tooltipLines end,
    Show = function(self) self._shown = true end,
    Hide = function(self) self._shown = false end,
    IsShown = function(self) return self._shown end,
}
_G.GameTooltip_Hide = function() _G.GameTooltip:Hide() end

local function FireEvent(evName, ...)
    for _, f in ipairs(events[evName] or {}) do
        if f._scripts.OnEvent then
            f._scripts.OnEvent(f, evName, ...)
        end
    end
end

-- Mock ForeverTargetSupport frames & entry points
_G.BINDING_HEADER_FOREVERTARGETSUPPORT = "Forever Target Support"
_G.BINDING_NAME_FOREVERTARGETSUPPORT_MARK = "Friendly arrow on target (on / off)"

local mockOptions, mockPreview, mockCounter, mockShare, mockPopup
local function EnsureMockOptions()
    if mockOptions then return end
    mockOptions = MakeFrame("Frame", "ForeverTargetSupportOptions", _G.UIParent)
    mockOptions.title = mockOptions:CreateFontString()
    mockOptions.title:SetText("Forever Target Support")

    mockOptions.profileHeader = mockOptions:CreateFontString()
    mockOptions.profileHeader:SetText("Profile")

    mockOptions.dd = MakeFrame("Button", nil, mockOptions)
    mockOptions.dd.text = mockOptions.dd:CreateFontString()
    mockOptions.dd.text:SetText("Generic  |cff9d9d9d(default for everyone)|r")
    mockOptions.dd:SetScript("OnClick", function() end)

    mockOptions.row1Text = mockOptions:CreateFontString()
    mockOptions.row1Text:SetText("|cffffd100Personal 1|r")
    mockOptions.row1Tag = mockOptions:CreateFontString()
    mockOptions.row1Tag:SetText("|cff66ccff(empty - this character only)|r")

    mockOptions.renameBtn = MakeFrame("Button", nil, mockOptions)
    mockOptions.renameBtn:SetText("Rename")

    mockOptions.editBox = MakeFrame("EditBox", nil, mockOptions)
    mockOptions.editBox:SetText("FTS1:filter=all;targetColor=orange")

    mockOptions.sliderLabel = mockOptions:CreateFontString()
    mockOptions.sliderLabel:SetText("Size: |cffffd10066|r")

    mockOptions.infoBtn = MakeFrame("Button", nil, mockOptions)
    mockOptions.infoBtn:SetScript("OnEnter", function(self)
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:SetText("Current target")
        _G.GameTooltip:AddLine("The enemy you have selected right now.\n\nIf another player already tagged it, the arrow also gets a black X.")
        _G.GameTooltip:Show()
    end)

    mockOptions.colorBtn = MakeFrame("Button", nil, mockOptions)
    mockOptions.colorBtn:SetScript("OnEnter", function(self)
        _G.GameTooltip:SetOwner(self, "ANCHOR_TOP")
        _G.GameTooltip:SetText("Orange")
        _G.GameTooltip:Show()
    end)

    mockOptions.exportBtn = MakeFrame("Button", nil, mockOptions)
    mockOptions.exportBtn:SetText("Export")
    mockOptions.exportBtn:SetScript("OnClick", function()
        if not mockShare then
            mockShare = MakeFrame("Frame", "ForeverTargetSupportShare", _G.UIParent)
            mockShare.title = mockShare:CreateFontString()
            mockShare.hint = mockShare:CreateFontString()
            mockShare.status = mockShare:CreateFontString()
            mockShare.edit = MakeFrame("EditBox", nil, mockShare)
            mockShare.apply = MakeFrame("Button", nil, mockShare)
            mockShare.apply:SetText("Import")
        end
        mockShare.title:SetText("Export settings")
        mockShare.hint:SetText("Click the text, press Ctrl+C to copy it, and share it with other players.")
        mockShare.edit:SetText("FTS1:targetColor=orange")
        mockShare.status:SetText("|cff55ff55Imported 28 settings into the current profile.|r")
        mockShare:Show()
    end)

    mockOptions:SetScript("OnShow", function()
        if not mockPreview then
            mockPreview = MakeFrame("Frame", "ForeverTargetSupportPreview", _G.UIParent)
            mockPreview.title = mockPreview:CreateFontString()
            mockPreview.title:SetText("Preview")
            mockPreview.boar = mockPreview:CreateFontString()
            mockPreview.boar:SetText("Dummy Boar")
            mockPreview.caption = mockPreview:CreateFontString()
            mockPreview.caption:SetText("Your current target")
        end
        if not mockCounter then
            mockCounter = MakeFrame("Frame", "ForeverTargetSupportCounter", _G.UIParent)
            mockCounter.num = mockCounter:CreateFontString()
            mockCounter.num:SetText("3")
            mockCounter.text = mockCounter:CreateFontString()
            mockCounter.text:SetFont("Fonts\\FRIZQT__.TTF", 22, "THICKOUTLINE")
            mockCounter.text:SetText("attacking you (drag me)")
        end
    end)
end

local mockMinimap = MakeFrame("Button", "ForeverTargetSupportMinimapButton", _G.UIParent)
mockMinimap:SetScript("OnClick", function()
    EnsureMockOptions()
    mockOptions:Show()
end)

-- Mock anonymous target arrow created at ForeverTargetSupport load time (Arrows.lua:178)
local mockTargetArrow = MakeFrame("Frame", nil, _G.UIParent)
mockTargetArrow.tex = mockTargetArrow:CreateTexture()
mockTargetArrow.num = mockTargetArrow:CreateFontString()
mockTargetArrow.cross = mockTargetArrow:CreateTexture()
mockTargetArrow.line = mockTargetArrow:CreateTexture()
mockTargetArrow.quest = mockTargetArrow:CreateTexture()
mockTargetArrow.qtext = mockTargetArrow:CreateFontString()
mockTargetArrow.qtext:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
mockTargetArrow.qtext:SetText("8/10 已消灭鞭尾迅猛龙")
mockTargetArrow.yards = mockTargetArrow:CreateFontString()
mockTargetArrow.yards:SetFont("Fonts\\FRIZQT__.TTF", 16, "OUTLINE")
mockTargetArrow.yards:SetText("9-20 yd")
mockMinimap:SetScript("OnEnter", function(self)
    _G.GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    _G.GameTooltip:SetText("Forever Target Support")
    _G.GameTooltip:AddLine("Click: options")
    _G.GameTooltip:AddLine("Drag: move this button")
    _G.GameTooltip:Show()
end)

_G.SlashCmdList = {
    FOREVERTARGETSUPPORT = function(msg)
        EnsureMockOptions()
        mockOptions:Show()
    end,
}
_G.ForeverTargetSupport_OnCompartmentClick = function()
    EnsureMockOptions()
    mockOptions:Show()
end

---------------------------------------------------------------------------
-- Load Addon Files
---------------------------------------------------------------------------
local NS = {}
local function LoadAddonFile(relPath)
    local chunk, err = loadfile(addonDir .. "/" .. relPath)
    if not chunk then
        error("Failed to load " .. relPath .. ": " .. tostring(err))
    end
    chunk("ForeverTargetSupportLocale", NS)
end

LoadAddonFile("Locale.lua")
LoadAddonFile("Core.lua")
LoadAddonFile("UI.lua")

---------------------------------------------------------------------------
-- Test 1: Language normalization & auto-detection
---------------------------------------------------------------------------
assertEq(NS.NormalizeMode("auto"), "auto", "normalize auto")
assertEq(NS.NormalizeMode("自动"), "auto", "normalize 自动")
assertEq(NS.NormalizeMode("zh"), "zhCN", "normalize zh")
assertEq(NS.NormalizeMode("CN"), "zhCN", "normalize CN")
assertEq(NS.NormalizeMode("en"), "enUS", "normalize en")
assertEq(NS.NormalizeMode("invalid"), nil, "normalize invalid")

assertEq(NS.ResolveLanguage("auto", "zhCN"), "zhCN", "auto on zhCN -> zhCN")
assertEq(NS.ResolveLanguage("auto", "zhTW"), "zhCN", "auto on zhTW -> zhCN")
assertEq(NS.ResolveLanguage("auto", "enUS"), "enUS", "auto on enUS -> enUS")
assertEq(NS.ResolveLanguage("auto", "deDE"), "enUS", "auto on deDE -> enUS")
assertEq(NS.ResolveLanguage("zhCN", "enUS"), "zhCN", "forced zhCN on enUS -> zhCN")
assertEq(NS.ResolveLanguage("enUS", "zhCN"), "enUS", "forced enUS on zhCN -> enUS")

---------------------------------------------------------------------------
-- Test 2: Dynamic translation patterns
---------------------------------------------------------------------------
assertEq(NS.Translate("Size: |cffffd10066|r", "zhCN"), "大小: |cffffd10066|r", "slider label")
assertEq(NS.Translate("Nameplate range (yards, game setting): |cffffd10041|r", "zhCN"),
    "姓名板显示距离（码，游戏系统设置）: |cffffd10041|r", "nameplate slider")
assertEq(NS.Translate("Generic  |cff9d9d9d(default for everyone)|r", "zhCN"),
    "通用  |cff9d9d9d(全局默认)|r", "profile dropdown generic")
assertEq(NS.Translate("Personal 2  |cff66ccff(empty - this character only)|r", "zhCN"),
    "个人 2  |cff66ccff(空 - 仅当前角色)|r", "profile dropdown personal")
assertEq(NS.Translate("My Raid  |cff66ff66(all characters)|r", "zhCN"),
    "My Raid  |cff66ff66(所有角色)|r", "custom profile name preserved")
assertEq(NS.Translate("|cffffd100Shared 3|r", "zhCN"), "|cffffd100共享 3|r", "highlighted profile row")
assertEq(NS.Translate("|cff55ff55Imported 25 settings into the current profile.|r", "zhCN"),
    "|cff55ff55已成功导入 25 项设置到当前配置档。|r", "import success")
assertEq(NS.Translate("|cffff5555Pick a Personal or Shared profile first.|r", "zhCN"),
    "|cffff5555请先选择一个个人或共享配置档。|r", "import error")
assertEq(NS.Translate("Size: |cffffd10066|r", "enUS"), "Size: |cffffd10066|r", "english passthrough")
assertEq(NS.Translate("9-20 yd", "zhCN"), "9-20 码", "distance range zhCN")
assertEq(NS.Translate(">30 yd", "zhCN"), ">30 码", "distance >30 zhCN")
assertEq(NS.Translate("<5 yd", "zhCN"), "<5 码", "distance <5 zhCN")
assertEq(NS.Translate("9-20 yd", "enUS"), "9-20 yd", "distance range enUS")

---------------------------------------------------------------------------
-- Test 3: Addon lifecycle, auto zhCN on zhCN client, live UI hooking
---------------------------------------------------------------------------
FireEvent("ADDON_LOADED", "ForeverTargetSupportLocale")
assertEq(_G.ForeverTargetSupportLocaleDB.language, "auto", "default DB mode is auto")
assertEq(NS.GetActiveLanguage(), "zhCN", "zhCN client auto resolves to zhCN")
assertEq(_G.BINDING_HEADER_FOREVERTARGETSUPPORT, "Forever Target Support（目标指引）", "binding header zhCN")
assertEq(_G.BINDING_NAME_FOREVERTARGETSUPPORT_MARK, "在目标头顶开关友方箭头", "binding name zhCN")

FireEvent("PLAYER_LOGIN")
assertTrue(#registeredCategories == 1, "Blizzard settings canvas registered")
assertEq(NS.GetHookedArrowCount(), 1, "anonymous target arrow discovered on login")
assertEq(select(1, mockTargetArrow.qtext:GetFont()), "Fonts\\ARKai_T.ttf", "quest text switched to CJK font")
assertEq(mockTargetArrow.qtext:GetText(), "8/10 已消灭鞭尾迅猛龙", "quest text preserved")
assertEq(select(1, mockTargetArrow.yards:GetFont()), "Fonts\\ARKai_T.ttf", "yards switched to CJK font")
assertEq(mockTargetArrow.yards:GetText(), "9-20 码", "yards translated to 码")

-- Simulate Arrows.lua resetting yards font on distance tier change
mockTargetArrow.yards:SetFont("Fonts\\FRIZQT__.TTF", 20, "OUTLINE")
mockTargetArrow.yards:SetText("20-28 yd")
assertEq(select(1, mockTargetArrow.yards:GetFont()), "Fonts\\ARKai_T.ttf", "yards font guard re-applied CJK font")
assertEq(select(2, mockTargetArrow.yards:GetFont()), 20, "yards font size preserved")
assertEq(mockTargetArrow.yards:GetText(), "20-28 码", "yards dynamically translated")

-- Open options via /fts
_G.SlashCmdList.FOREVERTARGETSUPPORT("")

assertEq(mockOptions.title:GetText(), "Forever Target Support（目标指引）", "options title translated")
assertEq(mockOptions.profileHeader:GetText(), "配置档", "profile header translated")
assertEq(mockOptions.dd.text:GetText(), "通用  |cff9d9d9d(全局默认)|r", "profile dropdown translated")
assertEq(mockOptions.row1Text:GetText(), "|cffffd100个人 1|r", "profile row label translated")
assertEq(mockOptions.row1Tag:GetText(), "|cff66ccff(空 - 仅当前角色)|r", "profile row tag translated")
assertEq(mockOptions.renameBtn:GetText(), "重命名", "rename button translated")
assertEq(mockOptions.sliderLabel:GetText(), "大小: |cffffd10066|r", "slider translated")
assertEq(mockOptions.editBox:GetText(), "FTS1:filter=all;targetColor=orange", "EditBox untouched")
assertTrue(_G.ForeverTargetSupportLocaleDropdown ~= nil, "language dropdown injected into options")

-- Live dynamic SetText update from ForeverTargetSupport
mockOptions.renameBtn:SetText("Save")
assertEq(mockOptions.renameBtn:GetText(), "保存", "dynamic button SetText translated")
mockOptions.sliderLabel:SetText("Size: |cffffd10072|r")
assertEq(mockOptions.sliderLabel:GetText(), "大小: |cffffd10072|r", "dynamic slider SetText translated")

-- Preview & Counter checks (including CJK font switch!)
assertEq(mockPreview.boar:GetText(), "测试野猪", "preview boar translated")
assertEq(mockPreview.caption:GetText(), "你当前的目标", "preview caption translated")
mockPreview.caption:SetText("Tagged by another player\n(cross-out is turned off)")
assertEq(mockPreview.caption:GetText(), "已被其他玩家抢怪\n（已关闭叉号标记）", "preview tapped caption translated")

assertEq(mockCounter.text:GetText(), "个敌人正在攻击你（可拖动）", "counter text translated")
local counterFont = select(1, mockCounter.text:GetFont())
assertEq(counterFont, "Fonts\\ARKai_T.ttf", "counter switched to CJK font")

-- Export/Import dialog lazy hook via button click
mockOptions.exportBtn:Click()
assertEq(mockShare.title:GetText(), "导出配置", "share title translated")
assertEq(mockShare.apply:GetText(), "导入", "share apply button translated")
assertEq(mockShare.status:GetText(), "|cff55ff55已成功导入 28 项设置到当前配置档。|r", "share status translated")
assertEq(mockShare.edit:GetText(), "FTS1:targetColor=orange", "share editBox untouched")

-- Tooltip hooks (InfoIcon, ColorRow, MinimapButton)
mockOptions.infoBtn:GetScript("OnEnter")(mockOptions.infoBtn)
assertEq(_G.GameTooltipTextLeft1:GetText(), "当前目标", "info tooltip title translated")
assertEq(_G.GameTooltipTextLeft2:GetText(),
    "你当前选中的敌对目标。\n\n如果该目标已被其他玩家抢先开怪（灰名），箭头上会叠加一个黑色叉号。",
    "info tooltip body translated")

mockOptions.colorBtn:GetScript("OnEnter")(mockOptions.colorBtn)
assertEq(_G.GameTooltipTextLeft1:GetText(), "橙色", "color swatch tooltip translated")

mockMinimap:GetScript("OnEnter")(mockMinimap)
assertEq(_G.GameTooltipTextLeft1:GetText(), "Forever Target Support（目标指引）", "minimap tooltip title")
assertEq(_G.GameTooltipTextLeft2:GetText(), "点击：打开设置窗口", "minimap tooltip click")
assertEq(_G.GameTooltipTextLeft3:GetText(), "拖动：移动按钮位置", "minimap tooltip drag")
assertTrue(_G.GameTooltipTextLeft4 ~= nil, "minimap tooltip language hint appended")

---------------------------------------------------------------------------
-- Test 4: Live switching back to English and back to Auto
---------------------------------------------------------------------------
_G.SlashCmdList.FOREVERTARGETSUPPORT("lang en")
assertEq(NS.GetLanguageMode(), "enUS", "/fts lang en persisted")
assertEq(NS.GetActiveLanguage(), "enUS", "active language is enUS")
assertEq(mockOptions.title:GetText(), "Forever Target Support", "options title restored to English")
assertEq(mockOptions.renameBtn:GetText(), "Save", "dynamic button restored to latest English")
assertEq(mockOptions.sliderLabel:GetText(), "Size: |cffffd10072|r", "slider restored to latest English")
assertEq(mockCounter.text:GetText(), "attacking you (drag me)", "counter text restored to English")
assertEq(select(1, mockCounter.text:GetFont()), "Fonts\\FRIZQT__.TTF", "counter font restored to FRIZQT")
assertEq(_G.BINDING_NAME_FOREVERTARGETSUPPORT_MARK, "Friendly arrow on target (on / off)", "binding restored")
-- On zhCN client, quest objective text stays Chinese so qtext keeps CJK font even in English UI mode
assertEq(select(1, mockTargetArrow.qtext:GetFont()), "Fonts\\ARKai_T.ttf", "qtext keeps CJK font on zhCN client in English mode")
assertEq(select(1, mockTargetArrow.yards:GetFont()), "Fonts\\FRIZQT__.TTF", "yards font restored in English mode")
assertEq(mockTargetArrow.yards:GetText(), "20-28 yd", "yards text restored in English mode")

-- Switch back to auto via /ftsl auto
_G.SlashCmdList.FOREVERTARGETSUPPORTLOCALE("auto")
assertEq(NS.GetLanguageMode(), "auto", "/ftsl auto persisted")
assertEq(NS.GetActiveLanguage(), "zhCN", "auto on zhCN restored Chinese")
assertEq(mockOptions.title:GetText(), "Forever Target Support（目标指引）", "options title back to Chinese")

-- Simulate enUS client with auto mode -> English
mockLocale = "enUS"
NS.RefreshAll(false)
assertEq(NS.GetActiveLanguage(), "enUS", "auto on enUS client resolves to enUS")
assertEq(mockOptions.title:GetText(), "Forever Target Support", "auto on enUS shows English")

-- Force Chinese on enUS client -> Chinese
NS.SetLanguageMode("zhCN", true)
assertEq(NS.GetActiveLanguage(), "zhCN", "forced zhCN on enUS resolves to zhCN")
assertEq(mockOptions.title:GetText(), "Forever Target Support（目标指引）", "forced zhCN shows Chinese")

print("ALL ForeverTargetSupportLocale TESTS PASSED")
