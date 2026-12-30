local _, NS = ...

local DEFAULT_HUD_WIDTH = 343 -- 264 * 1.3
local STANDARD_BASE_HEIGHT = 166
local DRAWER_HEIGHT = 156
local MINI_EXTRA = 40
local MINI_HEIGHT = 28

local hudFrame

local function GetHUDWidth()
    local w = NS.db and NS.db.width or DEFAULT_HUD_WIDTH
    return math.max(220, math.min(600, w))
end
local detailFrame
local confirmDialog
local confirmBindingHandler
local confirmBindingsActive = false

local function IsGamePadEnabled()
    return NS.IsGamePadEnabled and NS.IsGamePadEnabled() or false
end

local function CreateConfirmPadProxy(name, onClick)
    local btn = CreateFrame("Button", name, UIParent)
    btn:RegisterForClicks("AnyDown")
    btn:SetScript("OnClick", onClick)
    return btn
end

local function ClearConfirmGamepadBindings()
    confirmBindingsActive = false
    if not confirmBindingHandler then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        return
    end
    confirmBindingHandler:Execute([[self:ClearBindings()]])
end

-- Keep confirmation and dismissal local to the addon.
local function CloseConfirmDialog(f, callback)
    if not f then
        return
    end
    f._mode = nil
    f._onAccept = nil
    f._onCancel = nil
    f._cancelHint = nil
    ClearConfirmGamepadBindings()
    f:Hide()
    if callback then
        callback()
    end
end

local function UpdateConfirmDialogLayout(f)
    if not f then
        return
    end
    local gpEnabled = IsGamePadEnabled()
    local inCombat = InCombatLockdown and InCombatLockdown() or false
    local textHeight = f.msg:GetStringHeight() or 36

    f.btnAccept:ClearAllPoints()
    f.btnCancel:ClearAllPoints()

    if gpEnabled then
        f.btnAccept:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -8, 32)
        f.btnCancel:SetPoint("BOTTOMLEFT", f, "BOTTOM", 8, 32)
        f:SetHeight(math.max(164, math.ceil(textHeight) + 120))
        if inCombat then
            f.focusBorder:Hide()
            f.gamepadHint:SetText("|cffffaa44战斗中：手柄按键已归还战斗，脱战后自动恢复选择|r")
        else
            local targetBtn = (f._selectedIndex == 2) and f.btnCancel or f.btnAccept
            f.focusBorder:ClearAllPoints()
            f.focusBorder:SetPoint("TOPLEFT", targetBtn, "TOPLEFT", -4, 4)
            f.focusBorder:SetPoint("BOTTOMRIGHT", targetBtn, "BOTTOMRIGHT", 4, -4)
            f.focusBorder:Show()
            f.gamepadHint:SetText(
                "|cff44ddff[←/→]|r 切换   |cff44ff88[A]|r 确认   |cffffaa44[B]|r " .. (f._cancelHint or "取消")
            )
        end
        f.gamepadHint:Show()
    else
        f.btnAccept:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -8, 14)
        f.btnCancel:SetPoint("BOTTOMLEFT", f, "BOTTOM", 8, 14)
        f:SetHeight(math.max(142, math.ceil(textHeight) + 98))
        f.focusBorder:Hide()
        f.gamepadHint:Hide()
    end
end

local function SetConfirmSelection(f, index, silent)
    if not f then
        return
    end
    local newIndex = (index == 2) and 2 or 1
    local changed = (f._selectedIndex ~= newIndex)
    f._selectedIndex = newIndex
    UpdateConfirmDialogLayout(f)
    if changed and not silent and PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
        pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end
end

local function InitConfirmGamepadHandler()
    if confirmBindingHandler then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        return
    end

    CreateConfirmPadProxy("ForeverGrindConfirmPadLeft", function()
        if confirmDialog and confirmDialog:IsShown() then
            SetConfirmSelection(confirmDialog, 1, false)
        end
    end)

    CreateConfirmPadProxy("ForeverGrindConfirmPadRight", function()
        if confirmDialog and confirmDialog:IsShown() then
            SetConfirmSelection(confirmDialog, 2, false)
        end
    end)

    CreateConfirmPadProxy("ForeverGrindConfirmPadConfirm", function()
        if confirmDialog and confirmDialog:IsShown() then
            if confirmDialog._selectedIndex == 2 then
                CloseConfirmDialog(confirmDialog, confirmDialog._onCancel)
            else
                CloseConfirmDialog(confirmDialog, confirmDialog._onAccept)
            end
        end
    end)

    CreateConfirmPadProxy("ForeverGrindConfirmPadCancel", function()
        if confirmDialog and confirmDialog:IsShown() then
            CloseConfirmDialog(confirmDialog, confirmDialog._onCancel)
        end
    end)

    -- Secure handler ensures all GamePad bindings are cleared atomically upon entering combat.
    confirmBindingHandler = CreateFrame("Frame", "ForeverGrindConfirmBindingHandler", UIParent, "SecureHandlerStateTemplate")
    confirmBindingHandler:SetAttribute("_onstate-combat", [[
        if newstate == "on" then
            self:ClearBindings()
        end
    ]])
    RegisterStateDriver(confirmBindingHandler, "combat", "[combat] on; off")
end

local function ApplyConfirmGamepadBindings()
    InitConfirmGamepadHandler()
    if not confirmBindingHandler then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        confirmBindingsActive = false
        return
    end
    if not confirmDialog or not confirmDialog:IsShown() or not IsGamePadEnabled() then
        confirmBindingHandler:Execute([[self:ClearBindings()]])
        confirmBindingsActive = false
        return
    end

    confirmBindingHandler:Execute([[
        self:ClearBindings()
        self:SetBindingClick(true, "PADDLEFT", "ForeverGrindConfirmPadLeft", "LeftButton")
        self:SetBindingClick(true, "PADDRIGHT", "ForeverGrindConfirmPadRight", "LeftButton")
        self:SetBindingClick(true, "PAD1", "ForeverGrindConfirmPadConfirm", "LeftButton")
        self:SetBindingClick(true, "PAD2", "ForeverGrindConfirmPadCancel", "LeftButton")
    ]])
    confirmBindingsActive = true
end

function NS.OnConfirmDialogCombatChanged(inCombat)
    if inCombat then
        confirmBindingsActive = false
        if confirmDialog and confirmDialog:IsShown() then
            UpdateConfirmDialogLayout(confirmDialog)
        end
        return
    end

    if confirmDialog and confirmDialog:IsShown() then
        ApplyConfirmGamepadBindings()
        UpdateConfirmDialogLayout(confirmDialog)
    else
        ClearConfirmGamepadBindings()
    end
end

function NS.OnConfirmDialogGamePadChanged()
    if confirmDialog and confirmDialog:IsShown() then
        ApplyConfirmGamepadBindings()
        UpdateConfirmDialogLayout(confirmDialog)
    elseif confirmBindingsActive then
        ClearConfirmGamepadBindings()
    end
end

local function GetOrCreateConfirmDialog()
    if confirmDialog then
        return confirmDialog
    end

    local f = CreateFrame("Frame", "ForeverGrindConfirmDialog", UIParent, "BackdropTemplate")
    f:SetSize(420, 148)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(100)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.06, 0.08, 0.11, 0.96)
    f:SetBackdropBorderColor(0.35, 0.55, 0.72, 0.95)
    f:Hide()

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -12)
    title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, -12)
    title:SetJustifyH("LEFT")
    f.title = title

    local closeX = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeX:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    closeX:SetScript("OnClick", function()
        CloseConfirmDialog(f, f._onCancel)
    end)

    local div = f:CreateTexture(nil, "ARTWORK")
    div:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -32)
    div:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -32)
    div:SetHeight(1)
    div:SetColorTexture(0.28, 0.45, 0.58, 0.45)

    local msg = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    msg:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -42)
    msg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -42)
    msg:SetJustifyH("CENTER")
    msg:SetJustifyV("TOP")
    msg:SetSpacing(4)
    f.msg = msg

    local btnAccept = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnAccept:SetSize(156, 26)
    btnAccept:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -8, 14)
    btnAccept:SetScript("OnClick", function()
        CloseConfirmDialog(f, f._onAccept)
    end)
    btnAccept:SetScript("OnEnter", function()
        if IsGamePadEnabled() and not (InCombatLockdown and InCombatLockdown()) then
            SetConfirmSelection(f, 1, true)
        end
    end)
    f.btnAccept = btnAccept

    local btnCancel = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnCancel:SetSize(156, 26)
    btnCancel:SetPoint("BOTTOMLEFT", f, "BOTTOM", 8, 14)
    btnCancel:SetScript("OnClick", function()
        CloseConfirmDialog(f, f._onCancel)
    end)
    btnCancel:SetScript("OnEnter", function()
        if IsGamePadEnabled() and not (InCombatLockdown and InCombatLockdown()) then
            SetConfirmSelection(f, 2, true)
        end
    end)
    f.btnCancel = btnCancel

    local focusBorder = CreateFrame("Frame", nil, f, "BackdropTemplate")
    focusBorder:EnableMouse(false)
    focusBorder:SetFrameLevel(btnAccept:GetFrameLevel() + 5)
    focusBorder:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
    })
    focusBorder:SetBackdropBorderColor(1.0, 0.85, 0.2, 1.0)
    local focusGlow = focusBorder:CreateTexture(nil, "OVERLAY")
    focusGlow:SetPoint("TOPLEFT", focusBorder, "TOPLEFT", 3, -3)
    focusGlow:SetPoint("BOTTOMRIGHT", focusBorder, "BOTTOMRIGHT", -3, 3)
    focusGlow:SetColorTexture(1.0, 0.85, 0.25, 0.14)
    focusGlow:SetBlendMode("ADD")
    focusBorder:Hide()
    f.focusBorder = focusBorder

    local gamepadHint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    gamepadHint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 10)
    gamepadHint:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 10)
    gamepadHint:SetJustifyH("CENTER")
    gamepadHint:SetTextColor(0.75, 0.84, 0.92, 1)
    gamepadHint:Hide()
    f.gamepadHint = gamepadHint

    f:SetScript("OnHide", function()
        ClearConfirmGamepadBindings()
    end)

    confirmDialog = f
    return f
end

local function ShowConfirmDialog(mode, titleText, bodyText, acceptLabel, cancelLabel, onAccept, onCancel)
    local f = GetOrCreateConfirmDialog()
    f._mode = mode
    f._onAccept = onAccept
    f._onCancel = onCancel
    f._cancelHint = cancelLabel or "取消"
    f._selectedIndex = 1
    f.title:SetText("|cff44ddffForeverGrind|r - " .. (titleText or "提示"))
    f.msg:SetText(bodyText or "")
    f.btnAccept:SetText(acceptLabel or "确定")
    f.btnCancel:SetText(cancelLabel or "取消")
    UpdateConfirmDialogLayout(f)
    f:Show()
    ApplyConfirmGamepadBindings()
end

function NS.ShowStaleSessionPrompt(gapSeconds, oldKills, oldXP)
    local gapText = NS.FormatGapDuration and NS.FormatGapDuration(gapSeconds) or "较长时间"
    local summary = string.format("%s 击杀 / +%s XP", NS.FormatNumber(oldKills), NS.FormatCompactNumber(oldXP))
    local body = string.format(
        "距离上次获取经验已过去 %s。\n当前仍保留旧统计（%s），是否清除旧数据并从本次击杀重新开始？",
        gapText,
        summary
    )
    ShowConfirmDialog(
        "stale",
        "旧统计数据过期提示",
        body,
        "清除并重新开始",
        "保留旧数据",
        function()
            if NS.AcceptStaleSessionReset then
                NS.AcceptStaleSessionReset()
            end
        end,
        function()
            if NS.DismissStaleSessionReset then
                NS.DismissStaleSessionReset()
            end
        end
    )
end

function NS.HideStaleSessionPrompt()
    if confirmDialog and confirmDialog:IsShown() and confirmDialog._mode == "stale" then
        CloseConfirmDialog(confirmDialog)
    end
end

function NS.ShowTestResetPrompt()
    if confirmDialog and confirmDialog:IsShown() and confirmDialog._mode == "stale" then
        NS.Print("当前已有未处理的旧统计提示，请先完成选择")
        return
    end
    ShowConfirmDialog(
        "test",
        "旧统计数据过期提示（测试预览）",
        "距离上次获取经验已过去 45 分钟。\n此为手柄选择测试弹窗，不会修改你当前的刷怪统计数据。",
        "清除并重新开始",
        "保留旧数据",
        function()
            NS.Print("测试弹窗：已选择「清除并重新开始」（未清除实际数据）")
        end,
        function()
            NS.Print("测试弹窗：已选择「保留旧数据」")
        end
    )
end

local function RequestResetSession()
    if NS.db and NS.db.confirmReset and not IsShiftKeyDown() then
        -- Never overwrite an unanswered stale prompt and orphan its event buffer.
        if confirmDialog and confirmDialog._mode == "stale" then
            NS.Print("请先选择清除或保留旧统计数据")
            return
        end
        ShowConfirmDialog(
            "reset",
            "确认重置统计",
            "确定要重置本次刷怪统计数据吗？\n（时长、击杀、经验和掉落汇总将被清空）",
            "确定重置",
            "取消",
            function()
                NS.ResetSession()
                NS.Print("已重置本次刷怪统计")
            end,
            nil
        )
    else
        NS.ResetSession()
        NS.Print("已重置本次刷怪统计")
    end
end

local function CreateMiniIconButton(parent, label, tooltipTitle, tooltipDesc, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(20, 18)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0)
    btn.bg = bg

    local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER", 0, 0)
    txt:SetText(label)
    txt:SetTextColor(0.72, 0.78, 0.86, 1)
    btn.text = txt

    btn:SetScript("OnEnter", function(self)
        bg:SetColorTexture(0.28, 0.45, 0.62, 0.45)
        txt:SetTextColor(1, 1, 1, 1)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(tooltipTitle, 0.27, 0.87, 1)
        if tooltipDesc then
            GameTooltip:AddLine(tooltipDesc, 0.9, 0.9, 0.9, true)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        bg:SetColorTexture(1, 1, 1, 0)
        txt:SetTextColor(0.72, 0.78, 0.86, 1)
        GameTooltip:Hide()
    end)
    btn:SetScript("OnClick", function(_, mouseBtn)
        if onClick then
            onClick(mouseBtn)
        end
    end)
    return btn
end

local function GetStateBadge(state)
    if state == "running" then
        return "|cff33ee66●|r", "计时中"
    elseif state == "auto_paused" then
        return "|cffffcc33●|r", "空闲暂停"
    elseif state == "paused" then
        return "|cff999999●|r", "已暂停"
    end
    return "|cff667788●|r", "待机"
end

--------------------------------------------------------------------------------
-- HUD Position & Appearance
--------------------------------------------------------------------------------
function NS.ResetHUDPosition()
    if not NS.db then
        return
    end
    NS.db.point = NS.DEFAULTS.point
    NS.db.relPoint = NS.DEFAULTS.relPoint
    NS.db.x = NS.DEFAULTS.x
    NS.db.y = NS.DEFAULTS.y
    if hudFrame then
        hudFrame:ClearAllPoints()
        hudFrame:SetPoint(NS.db.point, UIParent, NS.db.relPoint, NS.db.x, NS.db.y)
    end
end

function NS.ApplyHUDAppearance()
    if not hudFrame or not NS.db then
        return
    end
    local db = NS.db
    hudFrame:SetScale(db.scale or 1.0)
    hudFrame:SetBackdropColor(0.05, 0.07, 0.10, db.bgAlpha or 0.85)

    local shouldShow = NS.ShouldShowHUD and NS.ShouldShowHUD() or (db.enabled and db.shown)
    hudFrame:SetShown(shouldShow)

    if db.miniMode then
        hudFrame:SetSize(GetHUDWidth() + MINI_EXTRA, MINI_HEIGHT)
        hudFrame.standardContainer:Hide()
        hudFrame.miniContainer:Show()
    else
        hudFrame.miniContainer:Hide()
        hudFrame.standardContainer:Show()
        local totalH = STANDARD_BASE_HEIGHT + (db.lootExpanded and DRAWER_HEIGHT or 0)
        hudFrame:SetSize(GetHUDWidth(), totalH)
        hudFrame.drawerChild:SetWidth(GetHUDWidth() - 40)
        for _, r in ipairs(hudFrame.drawerRows or {}) do
            r:SetWidth(GetHUDWidth() - 42)
        end
        hudFrame.drawer:SetShown(db.lootExpanded and true or false)
    end

    if db.fadeOnLeave and not hudFrame:IsMouseOver() then
        hudFrame:SetAlpha(0.62)
    else
        hudFrame:SetAlpha(1.0)
    end
end

--------------------------------------------------------------------------------
-- Main HUD Creation
--------------------------------------------------------------------------------
function NS.CreateHUD()
    InitConfirmGamepadHandler()
    if hudFrame then
        return hudFrame
    end
    local db = NS.db or NS.DEFAULTS

    local f = CreateFrame("Frame", "ForeverGrindHUD", UIParent, "BackdropTemplate")
    f:SetSize(GetHUDWidth(), STANDARD_BASE_HEIGHT)
    f:SetPoint(db.point or "TOPRIGHT", UIParent, db.relPoint or "TOPRIGHT", db.x or -40, db.y or -210)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    f:SetBackdropColor(0.05, 0.07, 0.10, db.bgAlpha or 0.85)
    f:SetBackdropBorderColor(0.28, 0.42, 0.56, 0.85)

    f:SetScript("OnDragStart", function(self)
        if NS.db and not NS.db.locked then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if NS.db then
            local point, _, relPoint, x, y = self:GetPoint()
            NS.db.point = point or "TOPRIGHT"
            NS.db.relPoint = relPoint or "TOPRIGHT"
            NS.db.x = math.floor((x or 0) + 0.5)
            NS.db.y = math.floor((y or 0) + 0.5)
        end
    end)

    f:SetScript("OnEnter", function(self)
        if NS.db and NS.db.fadeOnLeave then
            self:SetAlpha(1.0)
        end
    end)
    f:SetScript("OnLeave", function(self)
        if NS.db and NS.db.fadeOnLeave and not self:IsMouseOver() then
            self:SetAlpha(0.62)
        end
    end)

    ----------------------------------------------------------------------------
    -- Standard Container
    ----------------------------------------------------------------------------
    local std = CreateFrame("Frame", nil, f)
    std:SetAllPoints()
    f.standardContainer = std

    -- Header bar (supports double-click to toggle mini mode)
    local header = CreateFrame("Frame", nil, std)
    header:SetPoint("TOPLEFT", std, "TOPLEFT", 6, -5)
    header:SetPoint("TOPRIGHT", std, "TOPRIGHT", -6, -5)
    header:SetHeight(22)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if NS.db and not NS.db.locked then
            f:StartMoving()
        end
    end)
    header:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        if NS.db then
            local point, _, relPoint, x, y = f:GetPoint()
            NS.db.point = point or "TOPRIGHT"
            NS.db.relPoint = relPoint or "TOPRIGHT"
            NS.db.x = math.floor((x or 0) + 0.5)
            NS.db.y = math.floor((y or 0) + 0.5)
        end
    end)

    local lastHeaderClick = 0
    header:SetScript("OnMouseUp", function(_, btn)
        if btn == "LeftButton" then
            local now = GetTime()
            if (now - lastHeaderClick) < 0.35 then
                NS.SetOption("miniMode", true)
                lastHeaderClick = 0
            else
                lastHeaderClick = now
            end
        end
    end)

    local titleText = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    titleText:SetPoint("LEFT", header, "LEFT", 2, 0)
    titleText:SetText("|cff667788●|r 刷怪统计")
    f.titleText = titleText

    -- Right-side header controls
    local optBtn = CreateMiniIconButton(header, "设", "打开设置窗口", "配置经验算法、外观与任务栏互斥", function()
        if NS.ToggleConfigWindow then
            NS.ToggleConfigWindow()
        end
    end)
    optBtn:SetPoint("RIGHT", header, "RIGHT", 0, 0)

    local detailBtn = CreateMiniIconButton(header, "详", "本次统计详情", "查看完整掉落清单与击杀怪物分布", function()
        NS.ToggleDetailWindow()
    end)
    detailBtn:SetPoint("RIGHT", optBtn, "LEFT", -2, 0)

    local resetBtn = CreateMiniIconButton(header, "重", "重置本次会话", "左键重置（按住 Shift 可跳过确认）", function()
        RequestResetSession()
    end)
    resetBtn:SetPoint("RIGHT", detailBtn, "LEFT", -2, 0)

    local pauseBtn = CreateMiniIconButton(header, "停", "暂停 / 继续计时", "手动暂停或恢复刷怪计时器", function()
        NS.TogglePauseSession()
    end)
    pauseBtn:SetPoint("RIGHT", resetBtn, "LEFT", -2, 0)
    f.pauseBtn = pauseBtn

    local div1 = std:CreateTexture(nil, "ARTWORK")
    div1:SetPoint("TOPLEFT", std, "TOPLEFT", 8, -28)
    div1:SetPoint("TOPRIGHT", std, "TOPRIGHT", -8, -28)
    div1:SetHeight(1)
    div1:SetColorTexture(0.28, 0.45, 0.58, 0.45)

    -- Hero XP Area
    local mobsHeadline = std:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    mobsHeadline:SetPoint("TOPLEFT", std, "TOPLEFT", 10, -35)
    mobsHeadline:SetText("|cffffd100等待击杀...|r")
    f.mobsHeadline = mobsHeadline

    local ttlText = std:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ttlText:SetPoint("TOPRIGHT", std, "TOPRIGHT", -10, -39)
    ttlText:SetTextColor(0.75, 0.85, 0.95)
    ttlText:SetText("预计 --")
    f.ttlText = ttlText

    -- XP Bar
    local barBg = CreateFrame("Frame", nil, std, "BackdropTemplate")
    barBg:SetPoint("TOPLEFT", std, "TOPLEFT", 10, -58)
    barBg:SetPoint("TOPRIGHT", std, "TOPRIGHT", -10, -58)
    barBg:SetHeight(14)
    barBg:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    barBg:SetBackdropColor(0.08, 0.10, 0.14, 0.95)
    barBg:SetBackdropBorderColor(0.25, 0.35, 0.46, 0.85)

    local restedBar = barBg:CreateTexture(nil, "ARTWORK", nil, 1)
    restedBar:SetPoint("TOPLEFT", barBg, "TOPLEFT", 1, -1)
    restedBar:SetPoint("BOTTOMLEFT", barBg, "BOTTOMLEFT", 1, 1)
    restedBar:SetWidth(1)
    restedBar:SetColorTexture(0.18, 0.42, 0.72, 0.45)
    restedBar:Hide()
    f.restedBar = restedBar

    local xpFill = barBg:CreateTexture(nil, "ARTWORK", nil, 2)
    xpFill:SetPoint("TOPLEFT", barBg, "TOPLEFT", 1, -1)
    xpFill:SetPoint("BOTTOMLEFT", barBg, "BOTTOMLEFT", 1, 1)
    xpFill:SetWidth(1)
    xpFill:SetColorTexture(0.54, 0.24, 0.82, 0.92)
    f.xpFill = xpFill
    f.barBg = barBg

    local flashTex = barBg:CreateTexture(nil, "OVERLAY")
    flashTex:SetAllPoints()
    flashTex:SetColorTexture(1, 1, 1, 0)
    f.flashTex = flashTex

    local barLabel = barBg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    barLabel:SetPoint("CENTER", barBg, "CENTER", 0, 0)
    barLabel:SetText("0.0%")
    f.barLabel = barLabel

    local avgText = std:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    avgText:SetPoint("TOPLEFT", barBg, "BOTTOMLEFT", 0, -5)
    avgText:SetTextColor(0.75, 0.80, 0.86)
    avgText:SetText("单怪均 -- XP")
    f.avgText = avgText

    local remText = std:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    remText:SetPoint("TOPRIGHT", barBg, "BOTTOMRIGHT", 0, -5)
    remText:SetTextColor(0.75, 0.80, 0.86)
    remText:SetText("剩 0 XP")
    f.remText = remText

    local div2 = std:CreateTexture(nil, "ARTWORK")
    div2:SetPoint("TOPLEFT", std, "TOPLEFT", 8, -93)
    div2:SetPoint("TOPRIGHT", std, "TOPRIGHT", -8, -93)
    div2:SetHeight(1)
    div2:SetColorTexture(0.28, 0.45, 0.58, 0.35)

    -- 2x2 Session Stats Grid
    local statDuration = std:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statDuration:SetPoint("TOPLEFT", std, "TOPLEFT", 10, -100)
    f.statDuration = statDuration

    local statKills = std:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statKills:SetPoint("TOPLEFT", std, "TOPLEFT", 136, -100)
    f.statKills = statKills

    local statTotalXP = std:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statTotalXP:SetPoint("TOPLEFT", std, "TOPLEFT", 10, -118)
    f.statTotalXP = statTotalXP

    local statXPH = std:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statXPH:SetPoint("TOPLEFT", std, "TOPLEFT", 136, -118)
    f.statXPH = statXPH

    local div3 = std:CreateTexture(nil, "ARTWORK")
    div3:SetPoint("TOPLEFT", std, "TOPLEFT", 8, -137)
    div3:SetPoint("TOPRIGHT", std, "TOPRIGHT", -8, -137)
    div3:SetHeight(1)
    div3:SetColorTexture(0.28, 0.45, 0.58, 0.45)

    -- Clickable Loot Summary Bar
    local lootBar = CreateFrame("Button", nil, std)
    lootBar:SetPoint("TOPLEFT", std, "TOPLEFT", 6, -140)
    lootBar:SetPoint("TOPRIGHT", std, "TOPRIGHT", -6, -140)
    lootBar:SetHeight(22)

    local lootBarBg = lootBar:CreateTexture(nil, "BACKGROUND")
    lootBarBg:SetAllPoints()
    lootBarBg:SetColorTexture(1, 1, 1, 0)

    local moneyText = lootBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    moneyText:SetPoint("LEFT", lootBar, "LEFT", 4, 0)
    f.moneyText = moneyText

    local lootRightText = lootBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lootRightText:SetPoint("RIGHT", lootBar, "RIGHT", -4, 0)
    f.lootRightText = lootRightText

    lootBar:SetScript("OnEnter", function(self)
        lootBarBg:SetColorTexture(0.22, 0.36, 0.50, 0.35)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("本次掉落汇总", 0.27, 0.87, 1)
        local m = NS.GetMetrics()
        GameTooltip:AddDoubleLine("拾取金币：", NS.FormatMoney(m.moneyCopper, true), 0.9, 0.9, 0.9, 1, 1, 1)
        if m.ahActive and m.ahValueCopper > 0 then
            GameTooltip:AddDoubleLine("物品估值 (含AH)：", NS.FormatMoney(m.itemValueCopper, true), 0.9, 0.9, 0.9, 1, 1, 1)
            GameTooltip:AddDoubleLine("  ├ 拍卖行估值：", NS.FormatMoney(m.ahValueCopper, true), 0.55, 0.85, 1.0, 1, 1, 1)
            GameTooltip:AddDoubleLine("  └ 卖店估值：", NS.FormatMoney(m.vendorOnlyCopper, true), 0.72, 0.78, 0.82, 1, 1, 1)
        else
            GameTooltip:AddDoubleLine("物品卖店估值：", NS.FormatMoney(m.itemValueCopper, true), 0.9, 0.9, 0.9, 1, 1, 1)
        end
        GameTooltip:AddDoubleLine("预计总收益：", NS.FormatMoney(m.moneyCopper + m.itemValueCopper, true), 1, 0.85, 0.3, 1, 1, 1)
        GameTooltip:AddLine("点击展开/收起掉落抽屉", 0.65, 0.82, 1)
        GameTooltip:Show()
    end)
    lootBar:SetScript("OnLeave", function()
        lootBarBg:SetColorTexture(1, 1, 1, 0)
        GameTooltip:Hide()
    end)
    lootBar:SetScript("OnClick", function()
        NS.SetOption("lootExpanded", not NS.db.lootExpanded)
    end)

    ----------------------------------------------------------------------------
    -- Collapsible Loot Drawer
    ----------------------------------------------------------------------------
    local drawer = CreateFrame("Frame", nil, std)
    drawer:SetPoint("TOPLEFT", std, "TOPLEFT", 8, -165)
    drawer:SetPoint("TOPRIGHT", std, "TOPRIGHT", -8, -165)
    drawer:SetHeight(DRAWER_HEIGHT - 6)
    drawer:Hide()
    f.drawer = drawer

    local drawerDiv = drawer:CreateTexture(nil, "ARTWORK")
    drawerDiv:SetPoint("TOPLEFT", drawer, "TOPLEFT", 0, 0)
    drawerDiv:SetPoint("TOPRIGHT", drawer, "TOPRIGHT", 0, 0)
    drawerDiv:SetHeight(1)
    drawerDiv:SetColorTexture(0.25, 0.38, 0.50, 0.4)

    f.drawerFilterGreen = false

    local filterBtn = CreateFrame("Button", nil, drawer, "UIPanelButtonTemplate")
    filterBtn:SetSize(64, 18)
    filterBtn:SetPoint("TOPLEFT", drawer, "TOPLEFT", 0, -4)
    filterBtn:SetText("全部品质")
    filterBtn:GetFontString():SetFont(GameFontHighlightSmall:GetFont())
    filterBtn:SetScript("OnClick", function(self)
        f.drawerFilterGreen = not f.drawerFilterGreen
        self:SetText(f.drawerFilterGreen and "绿装以上" or "全部品质")
        NS.UpdateHUD(false)
    end)

    local openDetailBtn = CreateFrame("Button", nil, drawer, "UIPanelButtonTemplate")
    openDetailBtn:SetSize(68, 18)
    openDetailBtn:SetPoint("TOPRIGHT", drawer, "TOPRIGHT", 0, -4)
    openDetailBtn:SetText("完整明细")
    openDetailBtn:GetFontString():SetFont(GameFontHighlightSmall:GetFont())
    openDetailBtn:SetScript("OnClick", function()
        NS.ToggleDetailWindow()
    end)

    local drawerScroll = CreateFrame("ScrollFrame", "ForeverGrindDrawerScroll", drawer, "UIPanelScrollFrameTemplate")
    drawerScroll:SetPoint("TOPLEFT", drawer, "TOPLEFT", 0, -26)
    drawerScroll:SetPoint("BOTTOMRIGHT", drawer, "BOTTOMRIGHT", -22, 2)

    local drawerChild = CreateFrame("Frame", nil, drawerScroll)
    drawerChild:SetSize(GetHUDWidth() - 40, 100)
    drawerScroll:SetScrollChild(drawerChild)
    f.drawerChild = drawerChild
    f.drawerRows = {}

    local drawerEmpty = drawer:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    drawerEmpty:SetPoint("CENTER", drawerScroll, "CENTER", 0, 0)
    drawerEmpty:SetText("暂无符合条件的掉落物品")
    f.drawerEmpty = drawerEmpty

    ----------------------------------------------------------------------------
    -- Mini Mode Container
    ----------------------------------------------------------------------------
    local mini = CreateFrame("Frame", nil, f)
    mini:SetAllPoints()
    mini:Hide()
    f.miniContainer = mini

    local miniClickArea = CreateFrame("Button", nil, mini)
    miniClickArea:SetPoint("TOPLEFT", mini, "TOPLEFT", 4, -2)
    miniClickArea:SetPoint("BOTTOMRIGHT", mini, "BOTTOMRIGHT", -28, 2)
    miniClickArea:RegisterForDrag("LeftButton")
    miniClickArea:SetScript("OnDragStart", function()
        if NS.db and not NS.db.locked then
            f:StartMoving()
        end
    end)
    miniClickArea:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        if NS.db then
            local point, _, relPoint, x, y = f:GetPoint()
            NS.db.point = point or "TOPRIGHT"
            NS.db.relPoint = relPoint or "TOPRIGHT"
            NS.db.x = math.floor((x or 0) + 0.5)
            NS.db.y = math.floor((y or 0) + 0.5)
        end
    end)

    local lastMiniClick = 0
    miniClickArea:SetScript("OnClick", function()
        local now = GetTime()
        if (now - lastMiniClick) < 0.35 then
            NS.SetOption("miniMode", false)
            lastMiniClick = 0
        else
            lastMiniClick = now
        end
    end)

    local miniText = miniClickArea:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    miniText:SetPoint("LEFT", miniClickArea, "LEFT", 6, 0)
    miniText:SetPoint("RIGHT", miniClickArea, "RIGHT", -2, 0)
    miniText:SetJustifyH("LEFT")
    miniText:SetWordWrap(false)
    f.miniText = miniText

    local expandBtn = CreateMiniIconButton(mini, "▼", "展开标准面板", "双击迷你条也可切回标准模式", function()
        NS.SetOption("miniMode", false)
    end)
    expandBtn:SetPoint("RIGHT", mini, "RIGHT", -6, 0)

    hudFrame = f
    NS.ApplyHUDAppearance()
    NS.UpdateHUD(false)
    return f
end

local function GetOrCreateDrawerRow(idx)
    local row = hudFrame.drawerRows[idx]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, hudFrame.drawerChild)
    row:SetSize(GetHUDWidth() - 42, 20)
    row:SetPoint("TOPLEFT", hudFrame.drawerChild, "TOPLEFT", 0, -(idx - 1) * 21)

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.25, 0.45, 0.65, 0.25)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", row, "LEFT", 2, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local countTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countTxt:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    countTxt:SetJustifyH("RIGHT")
    row.countTxt = countTxt

    local nameTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameTxt:SetPoint("LEFT", icon, "RIGHT", 5, 0)
    nameTxt:SetPoint("RIGHT", countTxt, "LEFT", -6, 0)
    nameTxt:SetJustifyH("LEFT")
    nameTxt:SetWordWrap(false)
    row.nameTxt = nameTxt

    row:SetScript("OnEnter", function(self)
        if self.itemLink then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetHyperlink(self.itemLink)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    hudFrame.drawerRows[idx] = row
    return row
end

--------------------------------------------------------------------------------
-- HUD Refresh
--------------------------------------------------------------------------------
local flashAlpha = 0
local flashFrame

local function TriggerXPFlash()
    if not hudFrame or not hudFrame.flashTex then
        return
    end
    flashAlpha = 0.45
    hudFrame.flashTex:SetColorTexture(0.85, 0.95, 1.0, flashAlpha)
    if not flashFrame then
        flashFrame = CreateFrame("Frame")
    end
    flashFrame:SetScript("OnUpdate", function(self, dt)
        flashAlpha = flashAlpha - dt * 1.3
        if flashAlpha <= 0 then
            flashAlpha = 0
            hudFrame.flashTex:SetColorTexture(1, 1, 1, 0)
            self:SetScript("OnUpdate", nil)
        else
            hudFrame.flashTex:SetColorTexture(0.85, 0.95, 1.0, flashAlpha)
        end
    end)
end

function NS.UpdateHUD(flashXP)
    if not hudFrame or not NS.db then
        return
    end

    local m = NS.GetMetrics()
    local dot, stateLabel = GetStateBadge(m.state)

    -- Header
    hudFrame.titleText:SetText(string.format("%s 刷怪统计 · Lv.%d |cff8899aa(%s)|r", dot, m.level, stateLabel))
    hudFrame.pauseBtn.text:SetText((m.state == "running") and "停" or "续")

    -- Hero headline
    if m.mobsToLevel then
        hudFrame.mobsHeadline:SetText(string.format("|cffffd100还差 %s 只|r |cffd8e4f0升级|r", NS.FormatNumber(m.mobsToLevel)))
    else
        hudFrame.mobsHeadline:SetText("|cff99aabb等待首次击杀...|r")
    end
    hudFrame.ttlText:SetText("预计 " .. NS.FormatShortTTL(m.ttlSeconds))

    -- XP bar
    local barInnerW = math.max(1, (hudFrame.barBg:GetWidth() or (GetHUDWidth() - 20)) - 2)
    local fillW = math.max(1, math.min(barInnerW, barInnerW * (m.xpPct / 100)))
    hudFrame.xpFill:SetWidth(fillW)
    if m.isRested then
        hudFrame.xpFill:SetColorTexture(0.18, 0.56, 0.94, 0.95)
        local restW = math.max(fillW, math.min(barInnerW, barInnerW * (m.restedEndPct / 100)))
        hudFrame.restedBar:SetWidth(restW)
        hudFrame.restedBar:Show()
        hudFrame.barLabel:SetText(string.format("%.1f%% (双倍)", m.xpPct))
    else
        hudFrame.xpFill:SetColorTexture(0.56, 0.25, 0.84, 0.95)
        hudFrame.restedBar:Hide()
        hudFrame.barLabel:SetText(string.format("%.1f%%", m.xpPct))
    end

    if m.avgMobXP > 0 then
        hudFrame.avgText:SetText(string.format("单怪均 %s XP", NS.FormatNumber(m.avgMobXP)))
    else
        hudFrame.avgText:SetText("单怪均 -- XP")
    end
    hudFrame.remText:SetText("剩 " .. NS.FormatNumber(m.remXP) .. " XP")

    -- Session stats 2x2
    hudFrame.statDuration:SetText("|cff8899aa时长|r " .. NS.FormatDuration(m.elapsed))
    hudFrame.statKills:SetText("|cff8899aa击杀|r " .. NS.FormatNumber(m.totalKills) .. " 只")
    hudFrame.statTotalXP:SetText("|cff8899aa累计|r +" .. NS.FormatCompactNumber(m.totalXP))
    hudFrame.statXPH:SetText("|cff8899aa效率|r " .. NS.FormatCompactNumber(m.xph) .. "/h")

    -- Loot summary bar
    local moneyStr = NS.FormatMoney(m.moneyCopper, true)
    if NS.db.includeVendorValue and m.itemValueCopper > 0 then
        moneyStr = moneyStr .. " |cff90b890(+" .. NS.FormatMoney(m.itemValueCopper, false) .. ")|r"
    end
    hudFrame.moneyText:SetText(moneyStr)

    local qc = m.qualityCounts
    local badges = {}
    if (qc[4] or 0) > 0 then table.insert(badges, "|cffa335ee紫" .. qc[4] .. "|r") end
    if (qc[3] or 0) > 0 then table.insert(badges, "|cff0070dd蓝" .. qc[3] .. "|r") end
    if (qc[2] or 0) > 0 then table.insert(badges, "|cff1eff00绿" .. qc[2] .. "|r") end
    if #badges == 0 then
        table.insert(badges, "|cff99aabb" .. (m.totalItems or 0) .. "件|r")
    end
    local arrow = NS.db.lootExpanded and " ▲" or " ▼"
    hudFrame.lootRightText:SetText(table.concat(badges, " ") .. "|cff66aadd" .. arrow .. "|r")

    -- Mini Mode Text
    local miniMob = m.mobsToLevel and ("|cffffd100差 " .. m.mobsToLevel .. " 只|r") or "|cff99aabb待机|r"
    hudFrame.miniText:SetText(string.format(
        "%s %s | %d杀 | %s/h | %s",
        dot,
        miniMob,
        m.totalKills,
        NS.FormatCompactNumber(m.xph),
        NS.FormatMoney(m.totalValueCopper, false)
    ))

    -- Collapsible Drawer Rows
    if NS.db.lootExpanded and not NS.db.miniMode then
        local minQ = hudFrame.drawerFilterGreen and 2 or (NS.db.minLootQuality or 0)
        local items = NS.GetSortedLootList(minQ, "quality")
        hudFrame.drawerEmpty:SetShown(#items == 0)
        for i, item in ipairs(items) do
            local row = GetOrCreateDrawerRow(i)
            row.itemLink = item.link
            row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local r, g, b = NS.GetQualityColor(item.quality)
            row.nameTxt:SetText(item.name or ("物品 #" .. item.itemID))
            row.nameTxt:SetTextColor(r, g, b)

            local valStr = ""
            local unitVal, source = NS.GetItemUnitValue(item)
            local subVal = unitVal * (item.count or 1)
            if subVal > 0 then
                local ahTag = (source == "ah") and "|cff44ddff[AH]|r" or ""
                valStr = " " .. ahTag .. NS.FormatMoney(subVal, false)
            end
            row.countTxt:SetText(string.format("|cffffffffx%d|r%s", item.count or 1, valStr))
            row:Show()
        end
        for i = #items + 1, #hudFrame.drawerRows do
            hudFrame.drawerRows[i]:Hide()
        end
        hudFrame.drawerChild:SetHeight(math.max(100, #items * 21 + 4))
    end

    if flashXP then
        TriggerXPFlash()
    end
end

--------------------------------------------------------------------------------
-- Independent Session Detail Window (Loot List + Mob Breakdown)
--------------------------------------------------------------------------------
local function GetOrCreateDetailRow(idx)
    local row = detailFrame.rows[idx]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, detailFrame.scrollChild)
    row:SetSize(454, 24)
    row:SetPoint("TOPLEFT", detailFrame.scrollChild, "TOPLEFT", 0, -(idx - 1) * 25)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if idx % 2 == 0 then
        bg:SetColorTexture(1, 1, 1, 0.03)
    else
        bg:SetColorTexture(0, 0, 0, 0)
    end

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.25, 0.45, 0.65, 0.25)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local col1 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    col1:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    col1:SetWidth(192)
    col1:SetJustifyH("LEFT")
    col1:SetWordWrap(false)
    row.col1 = col1

    local col2 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    col2:SetPoint("LEFT", col1, "RIGHT", 8, 0)
    col2:SetWidth(76)
    col2:SetJustifyH("RIGHT")
    row.col2 = col2

    local col3 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    col3:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    col3:SetWidth(136)
    col3:SetJustifyH("RIGHT")
    row.col3 = col3

    row:SetScript("OnEnter", function(self)
        if self.itemLink then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(self.itemLink)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    detailFrame.rows[idx] = row
    return row
end

local function CreateDetailWindow()
    if detailFrame then
        return detailFrame
    end

    local f = CreateFrame("Frame", "ForeverGrindDetailFrame", UIParent, "BackdropTemplate")
    f:SetSize(520, 440)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.06, 0.08, 0.11, 0.96)
    f:SetBackdropBorderColor(0.35, 0.55, 0.72, 0.95)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "ForeverGrindDetailFrame")
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    title:SetText("|cff44ddffForeverGrind|r - 本次刷怪统计详情")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    -- Tab buttons
    f.activeTab = "loot" -- "loot" | "mobs"
    f.sortBy = "quality" -- "quality" | "value" | "count"
    f.onlyGreenPlus = false

    local tabLoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabLoot:SetSize(110, 24)
    tabLoot:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -44)
    tabLoot:SetText("掉落清单")

    local tabMobs = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabMobs:SetSize(110, 24)
    tabMobs:SetPoint("LEFT", tabLoot, "RIGHT", 8, 0)
    tabMobs:SetText("击杀分布")

    local filterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    filterBtn:SetSize(84, 24)
    filterBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -44)
    filterBtn:SetText("全部品质")

    local sortBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    sortBtn:SetSize(88, 24)
    sortBtn:SetPoint("RIGHT", filterBtn, "LEFT", -6, 0)
    sortBtn:SetText("按品质排序")

    f.tabLoot = tabLoot
    f.tabMobs = tabMobs
    f.filterBtn = filterBtn
    f.sortBtn = sortBtn

    tabLoot:SetScript("OnClick", function()
        f.activeTab = "loot"
        NS.UpdateDetailWindow()
    end)
    tabMobs:SetScript("OnClick", function()
        f.activeTab = "mobs"
        NS.UpdateDetailWindow()
    end)
    filterBtn:SetScript("OnClick", function()
        f.onlyGreenPlus = not f.onlyGreenPlus
        filterBtn:SetText(f.onlyGreenPlus and "绿装以上" or "全部品质")
        NS.UpdateDetailWindow()
    end)
    sortBtn:SetScript("OnClick", function()
        if f.sortBy == "quality" then
            f.sortBy = "value"
            sortBtn:SetText("按价值排序")
        elseif f.sortBy == "value" then
            f.sortBy = "count"
            sortBtn:SetText("按数量排序")
        else
            f.sortBy = "quality"
            sortBtn:SetText("按品质排序")
        end
        NS.UpdateDetailWindow()
    end)

    -- Summary bar
    local summaryText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryText:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -76)
    summaryText:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, -76)
    summaryText:SetJustifyH("LEFT")
    f.summaryText = summaryText

    -- Scroll box
    local listBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    listBox:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -98)
    listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 46)
    listBox:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    listBox:SetBackdropColor(0.03, 0.04, 0.06, 0.85)
    listBox:SetBackdropBorderColor(0.25, 0.35, 0.45, 0.9)

    local scrollFrame = CreateFrame("ScrollFrame", "ForeverGrindDetailScroll", listBox, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", listBox, "TOPLEFT", 6, -6)
    scrollFrame:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 6)

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(454, 240)
    scrollFrame:SetScrollChild(scrollChild)
    f.scrollChild = scrollChild
    f.rows = {}

    local emptyText = listBox:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("CENTER", listBox, "CENTER", 0, 0)
    emptyText:SetText("暂无记录")
    f.emptyText = emptyText

    -- Footer buttons
    local resetBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    resetBtn:SetSize(116, 26)
    resetBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 12)
    resetBtn:SetText("重置本次会话")
    resetBtn:SetScript("OnClick", RequestResetSession)

    local closeFooter = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeFooter:SetSize(92, 26)
    closeFooter:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 12)
    closeFooter:SetText("关闭")
    closeFooter:SetScript("OnClick", function()
        f:Hide()
    end)

    f:SetScript("OnShow", function()
        NS.UpdateDetailWindow()
    end)

    detailFrame = f
    return f
end

function NS.UpdateDetailWindow()
    if not detailFrame or not detailFrame:IsShown() then
        return
    end
    local m = NS.GetMetrics()
    local isLoot = (detailFrame.activeTab == "loot")
    detailFrame.filterBtn:SetShown(isLoot)
    detailFrame.sortBtn:SetShown(isLoot)
    detailFrame.tabLoot:SetEnabled(not isLoot)
    detailFrame.tabMobs:SetEnabled(isLoot)

    if isLoot then
        local valLabel = (m.ahActive and m.ahValueCopper > 0) and "物品估值(含AH)" or "卖店估值"
        detailFrame.summaryText:SetText(string.format(
            "纯金币: %s   |   %s: %s   |   总计: %s   |   物品数: %d",
            NS.FormatMoney(m.moneyCopper, true),
            valLabel,
            NS.FormatMoney(m.itemValueCopper, true),
            NS.FormatMoney(m.moneyCopper + m.itemValueCopper, true),
            m.totalItems
        ))

        local minQ = detailFrame.onlyGreenPlus and 2 or 0
        local items = NS.GetSortedLootList(minQ, detailFrame.sortBy)
        detailFrame.emptyText:SetShown(#items == 0)
        detailFrame.emptyText:SetText("本次会话暂无掉落物品")

        for i, item in ipairs(items) do
            local row = GetOrCreateDetailRow(i)
            row.itemLink = item.link
            row.icon:Show()
            row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.col1:ClearAllPoints()
            row.col1:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
            local r, g, b = NS.GetQualityColor(item.quality)
            row.col1:SetText(item.name or ("物品 #" .. item.itemID))
            row.col1:SetTextColor(r, g, b)
            row.col2:SetText("x" .. tostring(item.count or 1))
            local unitVal, source = NS.GetItemUnitValue(item)
            local subVal = unitVal * (item.count or 1)
            if subVal > 0 then
                local ahPrefix = (source == "ah") and "|cff44ddff[AH]|r " or ""
                row.col3:SetText(ahPrefix .. NS.FormatMoney(subVal, true))
            else
                row.col3:SetText("|cff667788无估值|r")
            end
            row:Show()
        end
        for i = #items + 1, #detailFrame.rows do
            detailFrame.rows[i]:Hide()
        end
        detailFrame.scrollChild:SetHeight(math.max(240, #items * 25 + 6))
    else
        detailFrame.summaryText:SetText(string.format(
            "总击杀: %s 只   |   累计经验: +%s XP   |   时长: %s   |   效率: %s XP/h",
            NS.FormatNumber(m.totalKills),
            NS.FormatNumber(m.totalXP),
            NS.FormatDuration(m.elapsed),
            NS.FormatCompactNumber(m.xph)
        ))

        local mobs = NS.GetSortedMobList()
        detailFrame.emptyText:SetShown(#mobs == 0)
        detailFrame.emptyText:SetText("本次会话暂无击杀记录")

        for i, mob in ipairs(mobs) do
            local row = GetOrCreateDetailRow(i)
            row.itemLink = nil
            row.icon:Hide()
            row.col1:ClearAllPoints()
            row.col1:SetPoint("LEFT", row, "LEFT", 10, 0)
            row.col1:SetText(mob.name)
            row.col1:SetTextColor(1, 0.92, 0.65)
            row.col2:SetText(string.format("%d 只", mob.kills))
            row.col3:SetText(string.format("均 %s · 总 +%s", NS.FormatNumber(mob.avgXP), NS.FormatCompactNumber(mob.totalXP)))
            row:Show()
        end
        for i = #mobs + 1, #detailFrame.rows do
            detailFrame.rows[i]:Hide()
        end
        detailFrame.scrollChild:SetHeight(math.max(240, #mobs * 25 + 6))
    end
end

function NS.ToggleDetailWindow()
    local f = CreateDetailWindow()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
    end
end
