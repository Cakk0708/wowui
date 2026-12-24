local _, NS = ...

local langLabel, langButton, langMenu
local langMenuRows = {}
local settingsPanel
local settingsWidgets = {}
local settingsRegistered = false

local DROPDOWN_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileSize = 16,
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function MarkOwned(obj)
    if obj then
        obj._ftsLocaleOwned = true
    end
    return obj
end

local function GetAutoDetectedShort(L)
    local detected = NS.ResolveLanguage("auto", NS.GetClientLocale())
    return (detected == "zhCN") and L.zhName or L.enName
end

local function GetButtonSummaryText()
    local lang = NS.GetActiveLanguage()
    local mode = NS.GetLanguageMode()
    local L = NS.L(lang)
    if mode == "auto" then
        return string.format(L.autoShort, GetAutoDetectedShort(L))
    elseif mode == "zhCN" then
        return L.zhOption
    else
        return L.enOption
    end
end

local function GetMenuOptionText(mode)
    local lang = NS.GetActiveLanguage()
    local L = NS.L(lang)
    if mode == "auto" then
        return string.format(L.autoOption, GetAutoDetectedShort(L))
    elseif mode == "zhCN" then
        return L.zhOption
    else
        return L.enOption
    end
end

function NS.CloseLanguageMenu()
    if langMenu then
        langMenu:Hide()
    end
end

function NS.RefreshLanguageUI()
    local lang = NS.GetActiveLanguage()
    local mode = NS.GetLanguageMode()
    local L = NS.L(lang)

    if langLabel then
        langLabel:SetText(L.langLabel)
    end
    if langButton and langButton.text then
        langButton.text:SetText(GetButtonSummaryText())
    end
    for _, row in ipairs(langMenuRows) do
        local text = GetMenuOptionText(row.mode)
        if row.mode == mode then
            row.text:SetText("|cffffd100" .. text .. "|r")
        else
            row.text:SetText(text)
        end
    end

    if settingsPanel then
        if settingsWidgets.title then
            settingsWidgets.title:SetText(L.settingsTitle)
        end
        if settingsWidgets.subtitle then
            settingsWidgets.subtitle:SetText(L.settingsSubtitle)
        end
        if settingsWidgets.info then
            settingsWidgets.info:SetText(string.format(
                L.settingsInfoFmt,
                NS.GetClientLocale(),
                NS.GetActiveDisplayName(lang)
            ))
        end
        if settingsWidgets.modeHeader then
            settingsWidgets.modeHeader:SetText(L.settingsModeHeader)
        end
        if settingsWidgets.radios then
            local labels = {
                auto = L.settingsAutoRadio,
                zhCN = L.settingsZhRadio,
                enUS = L.settingsEnRadio,
            }
            for _, item in ipairs(settingsWidgets.radios) do
                item.cb:SetChecked(mode == item.mode)
                item.label:SetText(labels[item.mode])
            end
        end
        if settingsWidgets.openBtn then
            settingsWidgets.openBtn:SetText(L.settingsOpenBtn)
        end
        if settingsWidgets.cmdHint then
            settingsWidgets.cmdHint:SetText(L.settingsCmdHint)
        end
    end
end

---------------------------------------------------------------------------
-- Embedded Language Selector in ForeverTargetSupportOptions
---------------------------------------------------------------------------
function NS.AttachOptionsLanguageSelector(optionsFrame)
    if not optionsFrame or langButton then
        NS.RefreshLanguageUI()
        return
    end

    -- Top-right of the Profile bar (x = 598..776, y = -28, above the Generic lock at y = -96)
    langLabel = MarkOwned(optionsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
    langLabel:SetPoint("TOPLEFT", optionsFrame, "TOPLEFT", 596, -34)

    langButton = MarkOwned(CreateFrame("Button", "ForeverTargetSupportLocaleDropdown", optionsFrame, "BackdropTemplate"))
    langButton:SetSize(138, 26)
    langButton:SetPoint("TOPLEFT", optionsFrame, "TOPLEFT", 638, -28)
    langButton:SetFrameLevel(optionsFrame:GetFrameLevel() + 10)
    if langButton.SetBackdrop then
        langButton:SetBackdrop(DROPDOWN_BACKDROP)
        langButton:SetBackdropColor(0, 0, 0, 0.8)
    end

    langButton.text = MarkOwned(langButton:CreateFontString(nil, "OVERLAY", "GameFontHighlight"))
    langButton.text:SetPoint("LEFT", 8, 0)
    langButton.text:SetPoint("RIGHT", -22, 0)
    langButton.text:SetJustifyH("LEFT")

    local arrow = MarkOwned(langButton:CreateTexture(nil, "OVERLAY"))
    arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    arrow:SetSize(20, 20)
    arrow:SetPoint("RIGHT", -3, 0)

    local hl = MarkOwned(langButton:CreateTexture(nil, "HIGHLIGHT"))
    hl:SetPoint("TOPLEFT", 3, -3)
    hl:SetPoint("BOTTOMRIGHT", -3, 3)
    hl:SetColorTexture(1, 1, 1, 0.1)

    -- Popup dropdown menu (right-aligned to stay inside the 790px options window)
    langMenu = MarkOwned(CreateFrame("Frame", "ForeverTargetSupportLocaleMenu", optionsFrame, "BackdropTemplate"))
    langMenu:SetPoint("TOPRIGHT", langButton, "BOTTOMRIGHT", 0, 2)
    langMenu:SetSize(196, #NS.LOCALE_MODES * 24 + 14)
    if langMenu.SetBackdrop then
        langMenu:SetBackdrop(DROPDOWN_BACKDROP)
        langMenu:SetBackdropColor(0, 0, 0, 0.96)
    end
    langMenu:SetFrameLevel(optionsFrame:GetFrameLevel() + 60)
    langMenu:EnableMouse(true)
    langMenu:Hide()

    langMenuRows = {}
    local y = -7
    for _, mode in ipairs(NS.LOCALE_MODES) do
        local row = MarkOwned(CreateFrame("Button", nil, langMenu))
        row:SetSize(182, 22)
        row:SetPoint("TOPLEFT", 7, y)
        row.mode = mode

        row.text = MarkOwned(row:CreateFontString(nil, "OVERLAY", "GameFontHighlight"))
        row.text:SetPoint("LEFT", 8, 0)
        row.text:SetPoint("RIGHT", -8, 0)
        row.text:SetJustifyH("LEFT")

        local rh = MarkOwned(row:CreateTexture(nil, "HIGHLIGHT"))
        rh:SetAllPoints()
        rh:SetColorTexture(1, 0.82, 0, 0.2)

        row:SetScript("OnClick", function()
            langMenu:Hide()
            NS.SetLanguageMode(mode, false)
        end)

        langMenuRows[#langMenuRows + 1] = row
        y = y - 24
    end

    langButton:SetScript("OnClick", function()
        langMenu:SetShown(not langMenu:IsShown())
    end)

    langButton:SetScript("OnEnter", function(self)
        local tooltip = _G.GameTooltip
        if not tooltip then
            return
        end
        local lang = NS.GetActiveLanguage()
        local L = NS.L(lang)
        tooltip:SetOwner(self, "ANCHOR_TOP")
        tooltip:SetText(L.tooltipTitle, 1, 0.82, 0)
        tooltip:AddLine(L.tooltipAuto, 1, 1, 1, true)
        tooltip:AddLine(string.format(L.tooltipCurrent, NS.GetClientLocale(), NS.GetActiveDisplayName(lang)), 0.6, 0.9, 1, true)
        tooltip:AddLine(L.tooltipTip, 0.75, 0.75, 0.75, true)
        tooltip:Show()
    end)
    langButton:SetScript("OnLeave", function()
        if _G.GameTooltip_Hide then
            _G.GameTooltip_Hide()
        elseif _G.GameTooltip then
            _G.GameTooltip:Hide()
        end
    end)

    NS.RefreshLanguageUI()
end

---------------------------------------------------------------------------
-- Blizzard ESC -> Options -> AddOns Canvas
---------------------------------------------------------------------------
function NS.RegisterBlizzardSettings()
    if settingsRegistered then
        return
    end
    if not (_G.Settings and _G.Settings.RegisterCanvasLayoutCategory and _G.Settings.RegisterAddOnCategory) then
        return
    end

    local panel = CreateFrame("Frame", "ForeverTargetSupportLocaleSettingsPanel")
    panel:Hide()
    settingsPanel = panel

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    settingsWidgets.title = title

    local subtitle = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    subtitle:SetWidth(600)
    subtitle:SetJustifyH("LEFT")
    settingsWidgets.subtitle = subtitle

    local info = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    info:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -14)
    settingsWidgets.info = info

    local modeHeader = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    modeHeader:SetPoint("TOPLEFT", info, "BOTTOMLEFT", 0, -20)
    settingsWidgets.modeHeader = modeHeader

    local divider = panel:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(1, 0.82, 0, 0.35)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", modeHeader, "BOTTOMLEFT", 0, -4)
    divider:SetWidth(580)

    settingsWidgets.radios = {}
    local prevAnchor = divider
    for i, mode in ipairs(NS.LOCALE_MODES) do
        local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        cb:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 0, i == 1 and -10 or -6)
        local label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", cb, "RIGHT", 6, 0)
        cb:SetScript("OnClick", function()
            NS.SetLanguageMode(mode, false)
        end)
        settingsWidgets.radios[#settingsWidgets.radios + 1] = { mode = mode, cb = cb, label = label }
        prevAnchor = cb
    end

    local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBtn:SetSize(270, 28)
    openBtn:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 0, -20)
    openBtn:SetScript("OnClick", function()
        if _G.SettingsPanel and _G.SettingsPanel.IsShown and _G.SettingsPanel:IsShown() then
            if _G.HideUIPanel and not (InCombatLockdown and InCombatLockdown()) then
                pcall(_G.HideUIPanel, _G.SettingsPanel)
            elseif _G.SettingsPanel.Hide and not (InCombatLockdown and InCombatLockdown()) then
                pcall(_G.SettingsPanel.Hide, _G.SettingsPanel)
            end
        end
        NS.OpenTargetSupportOptions()
    end)
    settingsWidgets.openBtn = openBtn

    local cmdHint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    cmdHint:SetPoint("TOPLEFT", openBtn, "BOTTOMLEFT", 0, -14)
    cmdHint:SetWidth(600)
    cmdHint:SetJustifyH("LEFT")
    settingsWidgets.cmdHint = cmdHint

    panel:SetScript("OnShow", function()
        NS.RefreshLanguageUI()
    end)

    NS.RefreshLanguageUI()

    local categoryName = NS.L(NS.GetActiveLanguage()).settingsCategoryName
    local ok, category = pcall(_G.Settings.RegisterCanvasLayoutCategory, panel, categoryName)
    if ok and category then
        pcall(_G.Settings.RegisterAddOnCategory, category)
        settingsRegistered = true
    end
end
