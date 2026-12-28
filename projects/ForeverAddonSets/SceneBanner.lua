local _, NS = ...

-- Non-blocking, draggable scene switch notification banner

local bannerFrame = nil
local currentPrompt = nil

local function ApplySavedBannerPosition(f)
    local pos = NS.db and NS.db.bannerPos
    f:ClearAllPoints()
    if type(pos) == "table" and pos.point then
        f:SetPoint(pos.point, UIParent, pos.point, pos.x or 0, pos.y or -110)
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -110)
    end
end

local function CreateSceneBanner()
    if bannerFrame then
        return bannerFrame
    end

    local f = CreateFrame("Frame", "ForeverAddonSetsSceneBanner", UIParent, "BackdropTemplate")
    f:SetSize(530, 82)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(35)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 14,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.05, 0.08, 0.12, 0.95)
    f:SetBackdropBorderColor(0.32, 0.72, 0.92, 0.95)
    f:Hide()

    f:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        if NS.db and point then
            NS.db.bannerPos = {
                point = point,
                x = math.floor((x or 0) + 0.5),
                y = math.floor((y or 0) + 0.5),
            }
        end
    end)

    -- Accent bar on left edge
    local accent = f:CreateTexture(nil, "ARTWORK")
    accent:SetWidth(4)
    accent:SetPoint("TOPLEFT", f, "TOPLEFT", 5, -5)
    accent:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 5, 5)
    accent:SetColorTexture(0.28, 0.82, 1.0, 0.9)

    local headline = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    headline:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -12)
    headline:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, -12)
    headline:SetJustifyH("LEFT")
    headline:SetWordWrap(false)
    f.headline = headline

    local subline = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    subline:SetPoint("TOPLEFT", headline, "BOTTOMLEFT", 0, -4)
    subline:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -32)
    subline:SetJustifyH("LEFT")
    subline:SetWordWrap(false)
    f.subline = subline

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    local switchBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    switchBtn:SetSize(156, 24)
    switchBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 10)
    switchBtn:SetText("一键切换并重载")
    switchBtn:SetScript("OnClick", function()
        if not currentPrompt then
            return
        end
        if InCombatLockdown and InCombatLockdown() then
            NS.Print("战斗中无法重载界面，请脱战后点击。")
            return
        end
        f:Hide()
        NS.ApplySetAction(currentPrompt.setObj, currentPrompt.action, {
            reload = true,
            save = true,
            forcePlayerScope = true,
        })
    end)
    f.switchBtn = switchBtn

    local previewBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    previewBtn:SetSize(154, 24)
    previewBtn:SetPoint("LEFT", switchBtn, "RIGHT", 10, 0)
    previewBtn:SetText("在插件列表中预览")
    previewBtn:SetScript("OnClick", function()
        if not currentPrompt then
            return
        end
        local openOk, openErr = NS.AddonAPI.OpenNativeAddonList()
        if not openOk then
            NS.Print(openErr or "无法打开插件列表。")
            return
        end
        NS.ApplySetAction(currentPrompt.setObj, currentPrompt.action, {
            reload = false,
            save = false,
            forcePlayerScope = true,
        })
        f:Hide()
    end)

    local ignoreBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    ignoreBtn:SetSize(104, 24)
    ignoreBtn:SetPoint("LEFT", previewBtn, "RIGHT", 10, 0)
    ignoreBtn:SetText("本次忽略")
    ignoreBtn:SetScript("OnClick", function()
        if NS.IgnoreCurrentScenePrompt then
            NS.IgnoreCurrentScenePrompt()
        else
            f:Hide()
        end
    end)

    local dragHint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    dragHint:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 14)
    dragHint:SetText("|cff667788可拖动|r")

    -- Hover tooltip displaying exact addon diff
    f:SetScript("OnEnter", function(self)
        if not GameTooltip or not currentPrompt then
            return
        end
        local plan = currentPrompt.plan
        local catalog = currentPrompt.catalog
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(string.format("|cff44ddff[%s]|r 目标方案：%s",
            currentPrompt.scene.label, currentPrompt.setObj.name))

        if #plan.toEnable > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format("将启用 (+%d)：", #plan.toEnable), 0.3, 1.0, 0.5)
            local lines = NS.Engine.SummarizeAddonNames(plan.toEnable, catalog, 10)
            for i = 1, #lines do
                GameTooltip:AddLine("  + " .. lines[i], 0.75, 1.0, 0.8)
            end
        end
        if #plan.toDisable > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format("将禁用 (-%d)：", #plan.toDisable), 1.0, 0.45, 0.4)
            local lines = NS.Engine.SummarizeAddonNames(plan.toDisable, catalog, 10)
            for i = 1, #lines do
                GameTooltip:AddLine("  - " .. lines[i], 1.0, 0.75, 0.75)
            end
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("拖动提示条可调整位置，点击「本次忽略」在离开当前区域前不再提醒。", 0.7, 0.8, 0.9, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    ApplySavedBannerPosition(f)
    bannerFrame = f
    return f
end

function NS.ShowSceneBanner(promptInfo)
    if not promptInfo or not promptInfo.setObj or not promptInfo.plan then
        return
    end
    local f = CreateSceneBanner()
    currentPrompt = promptInfo

    local actionVerb = (promptInfo.action == "add") and "叠加启用" or "切换至"
    f.headline:SetText(string.format("|cff44ddff[%s]|r 建议%s |cffffcc44【%s】|r",
        promptInfo.scene.label, actionVerb, promptInfo.setObj.name))

    local plan = promptInfo.plan
    f.subline:SetText(string.format("预计变更：|cff44ff88+%d 启用|r / |cffff6655-%d 禁用|r（鼠标悬停查看具体插件明细）",
        plan.enableCount, plan.disableCount))

    f.switchBtn:SetText(promptInfo.action == "add" and "一键叠加并重载" or "一键切换并重载")

    ApplySavedBannerPosition(f)
    f:Show()
    f:Raise()
end

function NS.HideSceneBanner()
    currentPrompt = nil
    if bannerFrame and bannerFrame:IsShown() then
        bannerFrame:Hide()
    end
end

function NS.ResetSceneBannerPosition()
    if bannerFrame then
        ApplySavedBannerPosition(bannerFrame)
    end
end
