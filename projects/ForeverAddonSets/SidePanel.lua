local _, NS = ...

-- Right-docked collapsible Side Panel attached to Blizzard's native AddonList
-- Plus zero-taint per-row protection lock pin overlay on native AddonList rows.

local attached = false
local sidePanel = nil
local expandTab = nil
local contextMenu = nil
local promptDialog = nil
local activeTab = "sets" -- "sets" | "protected" | "scenes"
local protectedSearchText = ""
local pendingSync = false
local lastStatusMessage = ""

-- Weak-key map: [blizzardRowFrame] = pinButton (NEVER mutates fields on Blizzard row frames!)
local rowPinButtons = setmetatable({}, { __mode = "k" })

local setCardPool = {}
local protRowPool = {}
local sceneRowWidgets = {}
local ui = {}

local LOCKED_TEX = "Interface\\Buttons\\LockButton-Locked-Up"
local UNLOCKED_TEX = "Interface\\Buttons\\LockButton-Unlocked-Up"

--------------------------------------------------------------------------------
-- Shared Small Widget Helpers
--------------------------------------------------------------------------------
local function MakeButton(parent, text, w, h, onClick)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetSize(w, h or 22)
    btn:SetText(text)
    btn:SetScript("OnClick", function(self, mouseBtn)
        if onClick then
            onClick(self, mouseBtn)
        end
    end)
    return btn
end

local function MakeCheckbox(parent, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    local txt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    txt:SetText(label)
    cb.label = txt
    cb:SetScript("OnClick", function(self)
        if onClick then
            onClick(self:GetChecked() and true or false, self)
        end
    end)
    return cb
end

--------------------------------------------------------------------------------
-- Tooltip Builder for Set Cards
--------------------------------------------------------------------------------
local function ShowSetTooltip(anchor, setObj, plan, catalog)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(anchor, "ANCHOR_RIGHT")
    local kindLabel = (setObj.mode == "pack") and "|cff88ccff[叠加组合包]|r" or "|cffffcc44[完整方案]|r"
    GameTooltip:AddLine(setObj.name .. "  " .. kindLabel, 1, 1, 1)
    GameTooltip:AddLine(string.format("方案收录：%d 个插件（当前已安装 %d 个）",
        NS.Engine.CountMap(setObj.addons), plan.setInstalledCount), 0.8, 0.85, 0.9)

    if plan.isMatched then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("✓ 当前勾选状态与本方案完全一致", 0.25, 1.0, 0.55)
    else
        if #plan.toEnable > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format("切换后将启用 (+%d)：", #plan.toEnable), 0.3, 1.0, 0.5)
            local lines = NS.Engine.SummarizeAddonNames(plan.toEnable, catalog, 10)
            for i = 1, #lines do
                GameTooltip:AddLine("  + " .. lines[i], 0.75, 1.0, 0.8)
            end
        end
        if #plan.toDisable > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format("切换后将禁用 (-%d)：", #plan.toDisable), 1.0, 0.45, 0.4)
            local lines = NS.Engine.SummarizeAddonNames(plan.toDisable, catalog, 10)
            for i = 1, #lines do
                GameTooltip:AddLine("  - " .. lines[i], 1.0, 0.75, 0.75)
            end
        end
    end

    if #plan.depAdditions > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format("↪ 自动补全前置依赖 (%d)：", #plan.depAdditions), 0.45, 0.85, 1.0)
        local lines = NS.Engine.SummarizeAddonNames(plan.depAdditions, catalog, 5)
        for i = 1, #lines do
            GameTooltip:AddLine("  • " .. lines[i], 0.75, 0.92, 1.0)
        end
    end

    if #plan.keptProtected > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format("🔒 常驻保护保留 (%d)：", #plan.keptProtected), 1.0, 0.85, 0.35)
        local lines = NS.Engine.SummarizeAddonNames(plan.keptProtected, catalog, 6)
        for i = 1, #lines do
            GameTooltip:AddLine("  • " .. lines[i], 0.9, 0.85, 0.65)
        end
    end

    if #plan.missing > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format("⚠ 未安装 / 已删除 (%d)：", #plan.missing), 1.0, 0.65, 0.2)
        for i = 1, math.min(5, #plan.missing) do
            GameTooltip:AddLine("  ? " .. plan.missing[i], 0.95, 0.75, 0.5)
        end
        if #plan.missing > 5 then
            GameTooltip:AddLine(string.format("  ... 以及另外 %d 项", #plan.missing - 5), 0.95, 0.75, 0.5)
        end
    end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("提示：点击按钮会立即预览勾选结果，点原生「重载界面」或右下「一键保存并重载」生效。", 0.65, 0.75, 0.85, true)
    GameTooltip:Show()
end

--------------------------------------------------------------------------------
-- Reusable Lightweight Modal Dialog (Save-As / Rename / Confirm Delete)
--------------------------------------------------------------------------------
local function GetOrCreatePromptDialog()
    if promptDialog then
        return promptDialog
    end

    local d = CreateFrame("Frame", "ForeverAddonSetsPromptFrame", UIParent, "BackdropTemplate")
    d:SetSize(360, 196)
    d:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    d:SetFrameStrata("FULLSCREEN_DIALOG")
    d:SetFrameLevel(50)
    d:SetClampedToScreen(true)
    d:SetMovable(true)
    d:EnableMouse(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    d:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    d:SetBackdropColor(0.06, 0.08, 0.12, 0.98)
    d:SetBackdropBorderColor(0.4, 0.65, 0.85, 0.95)
    d:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "ForeverAddonSetsPromptFrame")
    end

    local title = d:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", d, "TOPLEFT", 16, -14)
    d.title = title

    local msg = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    msg:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    msg:SetWidth(328)
    msg:SetJustifyH("LEFT")
    d.msg = msg

    local input = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
    input:SetSize(320, 24)
    input:SetPoint("TOPLEFT", d, "TOPLEFT", 22, -70)
    input:SetAutoFocus(false)
    input:SetMaxLetters(40)
    input:SetScript("OnEscapePressed", function() d:Hide() end)
    d.input = input

    local modeProfileBtn = MakeButton(d, "完整方案", 156, 22)
    modeProfileBtn:SetPoint("TOPLEFT", d, "TOPLEFT", 18, -102)
    d.modeProfileBtn = modeProfileBtn

    local modePackBtn = MakeButton(d, "叠加组合包", 156, 22)
    modePackBtn:SetPoint("LEFT", modeProfileBtn, "RIGHT", 12, 0)
    d.modePackBtn = modePackBtn

    local excludeProtCb = MakeCheckbox(d, "排除常驻保护插件（适合做纯增量组合包）")
    excludeProtCb:SetPoint("TOPLEFT", d, "TOPLEFT", 16, -130)
    d.excludeProtCb = excludeProtCb

    local errTxt = d:CreateFontString(nil, "OVERLAY", "GameFontRedSmall")
    errTxt:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 18, 42)
    errTxt:SetWidth(324)
    errTxt:SetJustifyH("LEFT")
    d.errTxt = errTxt

    local cancelBtn = MakeButton(d, "取消", 96, 24, function() d:Hide() end)
    cancelBtn:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -16, 12)
    d.cancelBtn = cancelBtn

    local confirmBtn = MakeButton(d, "确定", 112, 24)
    confirmBtn:SetPoint("RIGHT", cancelBtn, "LEFT", -8, 0)
    d.confirmBtn = confirmBtn

    promptDialog = d
    return d
end

local function OpenSaveCurrentDialog()
    local d = GetOrCreatePromptDialog()
    local selectedMode = "profile"

    local function syncModeVisuals()
        if selectedMode == "profile" then
            d.modeProfileBtn:SetText("|cff44ff88● 完整方案|r")
            d.modePackBtn:SetText("○ 叠加组合包")
        else
            d.modeProfileBtn:SetText("○ 完整方案")
            d.modePackBtn:SetText("|cff44ff88● 叠加组合包|r")
        end
    end

    d:SetHeight(204)
    d.title:SetText("|cff44ddff将当前勾选保存为新方案|r")
    d.msg:SetText("输入方案名称，并选择默认卡片形态：")
    d.errTxt:SetText("")
    d.input:Show()
    d.input:SetText("")
    d.modeProfileBtn:Show()
    d.modePackBtn:Show()
    d.excludeProtCb:Show()
    d.excludeProtCb:SetChecked(false)
    syncModeVisuals()

    d.modeProfileBtn:SetScript("OnClick", function()
        selectedMode = "profile"
        syncModeVisuals()
    end)
    d.modePackBtn:SetScript("OnClick", function()
        selectedMode = "pack"
        d.excludeProtCb:SetChecked(true)
        syncModeVisuals()
    end)

    local function doSave()
        local name = NS.AddonAPI.Trim(d.input:GetText() or "")
        if name == "" then
            d.errTxt:SetText("方案名称不能为空。")
            return
        end
        local scopeChar = select(1, NS.AddonAPI.GetAddonListScope())
        local catalog = NS.AddonAPI.BuildCatalog(scopeChar)
        local excludeProt = d.excludeProtCb:GetChecked() and true or false
        local snap = NS.Engine.CaptureEnabledMap(catalog, {
            excludeProtected = excludeProt,
            db = NS.db,
        })
        local created, err = NS.Engine.CreateSet(NS.db, name, snap, selectedMode)
        if not created then
            d.errTxt:SetText(err or "保存失败。")
            return
        end
        d:Hide()
        NS.NotifyAllUI(string.format("已保存【%s】（%d 个插件）", created.name, NS.Engine.CountMap(snap)))
    end

    d.confirmBtn:SetText("保存方案")
    d.confirmBtn:SetScript("OnClick", doSave)
    d.input:SetScript("OnEnterPressed", doSave)

    d:Show()
    d:Raise()
    d.input:SetFocus()
end

local function OpenRenameDialog(setObj)
    local d = GetOrCreatePromptDialog()
    d:SetHeight(148)
    d.title:SetText("|cff44ddff重命名方案|r")
    d.msg:SetText("原名称：" .. setObj.name)
    d.errTxt:SetText("")
    d.input:Show()
    d.input:SetText(setObj.name)
    d.modeProfileBtn:Hide()
    d.modePackBtn:Hide()
    d.excludeProtCb:Hide()

    local function doRename()
        local newName = NS.AddonAPI.Trim(d.input:GetText() or "")
        local ok, err = NS.Engine.UpdateSet(NS.db, setObj.id, { name = newName })
        if not ok then
            d.errTxt:SetText(err or "重命名失败。")
            return
        end
        d:Hide()
        NS.NotifyAllUI("已重命名为【" .. newName .. "】")
    end

    d.confirmBtn:SetText("确认重命名")
    d.confirmBtn:SetScript("OnClick", doRename)
    d.input:SetScript("OnEnterPressed", doRename)

    d:Show()
    d:Raise()
    d.input:SetFocus()
    d.input:HighlightText()
end

local function OpenDeleteConfirmDialog(setObj)
    local d = GetOrCreatePromptDialog()
    d:SetHeight(138)
    d.title:SetText("|cffff6655删除插件方案|r")
    d.msg:SetText(string.format("确定要永久删除方案【%s】吗？\n若该方案已绑定到场景切换规则，也会自动解除绑定。", setObj.name))
    d.errTxt:SetText("")
    d.input:Hide()
    d.modeProfileBtn:Hide()
    d.modePackBtn:Hide()
    d.excludeProtCb:Hide()

    d.confirmBtn:SetText("|cffff6655确认删除|r")
    d.confirmBtn:SetScript("OnClick", function()
        local name = setObj.name
        NS.Engine.DeleteSet(NS.db, NS.charDB, setObj.id)
        d:Hide()
        NS.NotifyAllUI("已删除方案【" .. name .. "】")
    end)

    d:Show()
    d:Raise()
end

--------------------------------------------------------------------------------
-- Floating Context Menu for Set Card [⋯]
--------------------------------------------------------------------------------
local menuItemPool = {}

local function HideContextMenu()
    if contextMenu and contextMenu:IsShown() then
        contextMenu:Hide()
    end
end

local function ShowContextMenu(anchor, setObj, plan, catalog)
    if not contextMenu then
        local m = CreateFrame("Frame", "ForeverAddonSetsContextMenu", UIParent, "BackdropTemplate")
        m:SetFrameStrata("FULLSCREEN_DIALOG")
        m:SetFrameLevel(45)
        m:SetClampedToScreen(true)
        m:EnableMouse(true)
        m:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 16,
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        m:SetBackdropColor(0.05, 0.07, 0.10, 0.98)
        m:SetBackdropBorderColor(0.35, 0.55, 0.72, 0.95)
        m:Hide()
        if UISpecialFrames then
            table.insert(UISpecialFrames, "ForeverAddonSetsContextMenu")
        end
        contextMenu = m
    end

    if contextMenu:IsShown() and contextMenu._ownerAnchor == anchor then
        contextMenu:Hide()
        return
    end
    contextMenu._ownerAnchor = anchor

    local items = {
        {
            text = "覆盖更新为当前勾选",
            onClick = function()
                local scopeChar = select(1, NS.AddonAPI.GetAddonListScope())
                local curCat = NS.AddonAPI.BuildCatalog(scopeChar)
                local snap = NS.Engine.CaptureEnabledMap(curCat, {
                    excludeProtected = (setObj.mode == "pack"),
                    db = NS.db,
                })
                NS.Engine.UpdateSet(NS.db, setObj.id, { addons = snap })
                NS.NotifyAllUI(string.format("已更新【%s】（%d 个插件）", setObj.name, NS.Engine.CountMap(snap)))
            end,
        },
        {
            text = "编辑方案内容...",
            onClick = function()
                NS.OpenSetEditor(setObj.id)
            end,
        },
        {
            text = "重命名...",
            onClick = function()
                OpenRenameDialog(setObj)
            end,
        },
        {
            text = "复制一份",
            onClick = function()
                local dup = NS.Engine.DuplicateSet(NS.db, setObj.id)
                if dup then
                    NS.NotifyAllUI("已复制为【" .. dup.name .. "】")
                end
            end,
        },
        {
            text = (setObj.mode == "pack") and "转为「完整方案」形态" or "转为「叠加组合包」形态",
            onClick = function()
                local nextMode = (setObj.mode == "pack") and "profile" or "pack"
                NS.Engine.UpdateSet(NS.db, setObj.id, { mode = nextMode })
                NS.NotifyAllUI("已切换【" .. setObj.name .. "】的显示形态")
            end,
        },
        {
            text = "上移",
            onClick = function()
                if NS.Engine.MoveSet(NS.db, setObj.id, -1) then
                    NS.NotifyAllUI()
                end
            end,
        },
        {
            text = "下移",
            onClick = function()
                if NS.Engine.MoveSet(NS.db, setObj.id, 1) then
                    NS.NotifyAllUI()
                end
            end,
        },
    }

    if plan and plan.missingCount > 0 then
        items[#items + 1] = {
            text = string.format("|cffffaa44清理 %d 个缺失插件|r", plan.missingCount),
            onClick = function()
                local removed = NS.Engine.CleanMissingFromSet(NS.db, setObj.id, catalog)
                NS.NotifyAllUI(string.format("已从【%s】清理 %d 个缺失条目", setObj.name, removed))
            end,
        }
    end

    items[#items + 1] = {
        text = "|cffff6655删除此方案...|r",
        onClick = function()
            OpenDeleteConfirmDialog(setObj)
        end,
    }

    local rowH = 22
    local menuW = 166
    for i = 1, #items do
        local btn = menuItemPool[i]
        if not btn then
            btn = CreateFrame("Button", nil, contextMenu)
            btn:SetSize(menuW - 12, rowH)
            local hl = btn:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(0.25, 0.5, 0.72, 0.35)
            local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            fs:SetPoint("LEFT", btn, "LEFT", 6, 0)
            fs:SetJustifyH("LEFT")
            btn.label = fs
            menuItemPool[i] = btn
        end
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", contextMenu, "TOPLEFT", 6, -6 - (i - 1) * rowH)
        btn.label:SetText(items[i].text)
        btn:SetScript("OnClick", function()
            contextMenu:Hide()
            items[i].onClick()
        end)
        btn:Show()
    end

    for i = #items + 1, #menuItemPool do
        menuItemPool[i]:Hide()
    end

    contextMenu:SetSize(menuW, #items * rowH + 12)
    contextMenu:ClearAllPoints()
    contextMenu:SetPoint("TOPLEFT", anchor, "BOTTOMRIGHT", -menuW, -2)
    contextMenu:Show()
    contextMenu:Raise()
end

--------------------------------------------------------------------------------
-- Native AddonList Per-Row Protection Pin Overlay (Zero-Taint Weak Map)
--------------------------------------------------------------------------------
local function GetRowAddonIndex(row)
    if not row then
        return nil
    end
    if type(row.GetElementData) == "function" then
        local ok, elem = pcall(row.GetElementData, row)
        if ok and elem ~= nil then
            if type(elem) == "number" then
                return elem
            end
            if type(elem) == "table" then
                local data = (type(elem.GetData) == "function" and elem:GetData()) or elem
                if type(data) == "number" then
                    return data
                end
                if type(data) == "table" then
                    if type(data.addonIndex) == "number" then
                        return data.addonIndex
                    end
                    if type(data.index) == "number" then
                        return data.index
                    end
                    if type(data.id) == "number" then
                        return data.id
                    end
                end
                if type(elem.addonIndex) == "number" then
                    return elem.addonIndex
                end
            end
        end
    end
    if type(row.addonIndex) == "number" and row.addonIndex > 0 then
        return row.addonIndex
    end
    if type(row.GetID) == "function" then
        local ok, id = pcall(row.GetID, row)
        if ok and type(id) == "number" and id > 0 then
            return id
        end
    end
    return nil
end

local function PositionRowPinButton(pinBtn, row)
    pinBtn:ClearAllPoints()
    if row.LoadAddonButton and row.LoadAddonButton:IsShown() then
        pinBtn:SetPoint("RIGHT", row.LoadAddonButton, "LEFT", -4, 0)
        return
    end
    if row.Reload and row.Reload:IsShown() then
        pinBtn:SetPoint("RIGHT", row.Reload, "LEFT", -6, 0)
        return
    end
    if row.Status and row.Status:IsShown() then
        local ok, statusText = pcall(row.Status.GetText, row.Status)
        if ok and type(statusText) == "string" and statusText ~= "" then
            pinBtn:SetPoint("RIGHT", row.Status, "LEFT", -6, 0)
            return
        end
    end
    pinBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
end

local function GetOrCreateRowPinButton(row)
    local btn = rowPinButtons[row]
    if btn then
        return btn
    end

    btn = CreateFrame("Button", nil, row)
    btn:SetSize(18, 18)
    btn:SetFrameLevel((row:GetFrameLevel() or 1) + 4)

    local tex = btn:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    btn.tex = tex

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    hl:SetBlendMode("ADD")

    btn:SetScript("OnClick", function(self)
        local addonName = self._addonName
        if not addonName then
            return
        end
        local isProt, isCore = NS.Engine.IsProtected(NS.db, addonName)
        if isCore then
            NS.NotifyAllUI("ForeverAddonSets 为核心插件，默认保持常驻保护以防切换后丢失管理器。")
            return
        end
        NS.Engine.SetProtected(NS.db, addonName, not isProt)
        NS.NotifyAllUI(string.format("%s常驻保护：%s", not isProt and "已设为" or "已取消", self._addonTitle or addonName))
    end)

    btn:SetScript("OnEnter", function(self)
        if not self._isProtected then
            self.tex:SetAlpha(0.95)
        end
        if GameTooltip and self._addonName then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self._isCore then
                GameTooltip:AddLine("|cff44ddff核心常驻保护（锁定）|r")
                GameTooltip:AddLine("本配置管理器自身永远保持启用，防止切换方案时误关闭。", 0.85, 0.9, 0.95, true)
            elseif self._isProtected then
                GameTooltip:AddLine("|cffffcc44已设为常驻保护|r")
                GameTooltip:AddLine("切换方案或「-禁用」组合包时不会关闭此插件。", 0.85, 0.9, 0.95, true)
                GameTooltip:AddLine("点击：取消常驻保护", 0.7, 0.85, 1)
            else
                GameTooltip:AddLine("常驻保护：未开启", 0.85, 0.85, 0.85)
                GameTooltip:AddLine("点击：设为常驻保护（切换任何方案都保持启用）", 0.7, 0.9, 1, true)
            end
            GameTooltip:Show()
        end
    end)

    btn:SetScript("OnLeave", function(self)
        if not self._isProtected then
            self.tex:SetAlpha(0.24)
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    rowPinButtons[row] = btn
    return btn
end

local function UpdateSingleRowPin(row)
    if not row or not row:IsShown() or not NS.db then
        local existing = row and rowPinButtons[row]
        if existing then
            existing:Hide()
        end
        return
    end

    local addonIndex = GetRowAddonIndex(row)
    if not addonIndex then
        local existing = rowPinButtons[row]
        if existing then
            existing:Hide()
        end
        return
    end

    local name, title = NS.AddonAPI.GetAddOnInfo(addonIndex)
    if type(name) ~= "string" or name == "" then
        local existing = rowPinButtons[row]
        if existing then
            existing:Hide()
        end
        return
    end

    local pinBtn = GetOrCreateRowPinButton(row)
    PositionRowPinButton(pinBtn, row)

    local isProt, isCore = NS.Engine.IsProtected(NS.db, name)
    pinBtn._addonName = name
    pinBtn._addonTitle = NS.AddonAPI.StripColorCodes(title or name)
    pinBtn._isProtected = isProt
    pinBtn._isCore = isCore

    if isCore then
        pinBtn.tex:SetTexture(LOCKED_TEX)
        pinBtn.tex:SetVertexColor(0.3, 0.85, 1.0, 1.0)
        pinBtn.tex:SetAlpha(1.0)
    elseif isProt then
        pinBtn.tex:SetTexture(LOCKED_TEX)
        pinBtn.tex:SetVertexColor(1.0, 0.82, 0.25, 1.0)
        pinBtn.tex:SetAlpha(1.0)
    else
        pinBtn.tex:SetTexture(UNLOCKED_TEX)
        pinBtn.tex:SetVertexColor(0.75, 0.78, 0.82, 1.0)
        pinBtn.tex:SetAlpha(0.24)
    end

    pinBtn:Show()
end

function NS.RefreshNativeRowPins()
    if not AddonList or not AddonList:IsShown() then
        return
    end
    if AddonList.ScrollBox and type(AddonList.ScrollBox.ForEachFrame) == "function" then
        pcall(AddonList.ScrollBox.ForEachFrame, AddonList.ScrollBox, function(frame)
            UpdateSingleRowPin(frame)
        end)
        return
    end
    -- Fallback for legacy AddonListEntry1..N frames
    for i = 1, 30 do
        local row = _G["AddonListEntry" .. i]
        if row then
            UpdateSingleRowPin(row)
        end
    end
end

--------------------------------------------------------------------------------
-- SidePanel Tab Renderers
--------------------------------------------------------------------------------
local function GetOrCreateSetCard(index)
    if setCardPool[index] then
        return setCardPool[index]
    end

    local card = CreateFrame("Frame", nil, ui.setsScrollChild, "BackdropTemplate")
    card:SetSize(262, 54)
    card:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    card:SetBackdropColor(0.08, 0.11, 0.15, 0.88)
    card:SetBackdropBorderColor(0.22, 0.34, 0.44, 0.85)
    card:EnableMouse(true)

    local nameTxt = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameTxt:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -7)
    nameTxt:SetWidth(168)
    nameTxt:SetJustifyH("LEFT")
    nameTxt:SetWordWrap(false)
    card.nameTxt = nameTxt

    local diffTxt = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    diffTxt:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -7)
    diffTxt:SetWidth(80)
    diffTxt:SetJustifyH("RIGHT")
    card.diffTxt = diffTxt

    local btn1 = MakeButton(card, "切换", 52, 20)
    btn1:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 6, 5)
    card.btn1 = btn1

    local btn2 = MakeButton(card, "+叠加", 52, 20)
    btn2:SetPoint("LEFT", btn1, "RIGHT", 4, 0)
    card.btn2 = btn2

    local btn3 = MakeButton(card, "-禁用", 52, 20)
    btn3:SetPoint("LEFT", btn2, "RIGHT", 4, 0)
    card.btn3 = btn3

    local editBtn = MakeButton(card, "编辑", 44, 20)
    editBtn:SetPoint("LEFT", btn3, "RIGHT", 4, 0)
    card.editBtn = editBtn

    local moreBtn = MakeButton(card, "···", 30, 20)
    moreBtn:SetPoint("LEFT", editBtn, "RIGHT", 4, 0)
    card.moreBtn = moreBtn

    setCardPool[index] = card
    return card
end

local function RenderSetsTab(catalog, scopeLabel)
    local sets = NS.db.sets or {}
    local enabledCount = 0
    for i = 1, #catalog.list do
        if catalog.list[i].enabled then
            enabledCount = enabledCount + 1
        end
    end

    local matchedSet = NS.Engine.FindMatchingSet(NS.db, catalog)
    local matchText = matchedSet and ("|cff44ff88匹配:" .. matchedSet.name .. "|r") or "|cffaaaaaa自定义组合|r"
    ui.scopeText:SetText(string.format("作用域:%s | 已勾 %d/%d | %s", scopeLabel or "当前角色", enabledCount, #catalog.list, matchText))

    if #sets == 0 then
        ui.emptySetsHint:Show()
    else
        ui.emptySetsHint:Hide()
    end

    local cardPitch = 58
    for i = 1, #sets do
        local setObj = sets[i]
        local plan = NS.Engine.ComputePlan(setObj, "switch", catalog, NS.db)
        local card = GetOrCreateSetCard(i)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", ui.setsScrollChild, "TOPLEFT", 0, -(i - 1) * cardPitch)
        card:Show()

        local prefix = (setObj.mode == "pack") and "|cff66ccff◇|r " or "|cffffcc44★|r "
        local count = NS.Engine.CountMap(setObj.addons)
        card.nameTxt:SetText(string.format("%s%s (%d)", prefix, setObj.name, count))

        if plan.isMatched then
            card.diffTxt:SetText("|cff44ff88✓ 已匹配|r")
            card:SetBackdropBorderColor(0.25, 0.78, 0.48, 0.95)
            card:SetBackdropColor(0.07, 0.16, 0.12, 0.92)
        else
            local diffStr = string.format("|cff44dd88+%d|r / |cffff6655-%d|r", plan.enableCount, plan.disableCount)
            if plan.missingCount > 0 then
                diffStr = diffStr .. " |cffffaa33!|r"
            end
            card.diffTxt:SetText(diffStr)
            card:SetBackdropBorderColor(0.22, 0.34, 0.44, 0.85)
            card:SetBackdropColor(0.08, 0.11, 0.15, 0.88)
        end

        if setObj.mode == "pack" then
            card.btn1:SetText("+叠加")
            card.btn1:SetScript("OnClick", function() NS.ApplySetAction(setObj, "add") end)
            card.btn2:SetText("-禁用")
            card.btn2:SetScript("OnClick", function() NS.ApplySetAction(setObj, "sub") end)
            card.btn3:SetText("切换")
            card.btn3:SetScript("OnClick", function() NS.ApplySetAction(setObj, "switch") end)
        else
            card.btn1:SetText("切换")
            card.btn1:SetScript("OnClick", function() NS.ApplySetAction(setObj, "switch") end)
            card.btn2:SetText("+叠加")
            card.btn2:SetScript("OnClick", function() NS.ApplySetAction(setObj, "add") end)
            card.btn3:SetText("-禁用")
            card.btn3:SetScript("OnClick", function() NS.ApplySetAction(setObj, "sub") end)
        end

        card.editBtn:SetScript("OnClick", function()
            HideContextMenu()
            NS.OpenSetEditor(setObj.id)
        end)

        card.moreBtn:SetScript("OnClick", function(self)
            ShowContextMenu(self, setObj, plan, catalog)
        end)

        card:SetScript("OnEnter", function(self)
            ShowSetTooltip(self, setObj, plan, catalog)
        end)
        card:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end

    for i = #sets + 1, #setCardPool do
        setCardPool[i]:Hide()
    end

    ui.setsScrollChild:SetHeight(math.max(80, #sets * cardPitch + 6))

    -- Undo button availability
    local hasUndo = NS.charDB and NS.charDB.lastBeforeSwitch and type(NS.charDB.lastBeforeSwitch.addons) == "table"
    ui.undoBtn:SetEnabled(hasUndo and true or false)

    -- Reload button status
    local willLoad, willUnload = NS.Engine.ComputeLoadedVsDraftDiff(catalog)
    local hasPending = NS.AddonAPI.HasPendingAddonListChanges() or (willLoad + willUnload > 0)
    if willLoad + willUnload > 0 then
        ui.reloadBtn:SetText(string.format("一键保存并重载 (+%d / -%d)", willLoad, willUnload))
    elseif hasPending then
        ui.reloadBtn:SetText("一键保存并重载 (有待保存变更)")
    else
        ui.reloadBtn:SetText("保存并重载界面")
    end
end

local function GetOrCreateProtRow(index)
    if protRowPool[index] then
        return protRowPool[index]
    end
    local row = CreateFrame("Frame", nil, ui.protScrollChild)
    row:SetSize(262, 24)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, index % 2 == 0 and 0.035 or 0.012)

    local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    cb:SetSize(20, 20)
    cb:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.cb = cb

    local txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    txt:SetWidth(182)
    txt:SetJustifyH("LEFT")
    txt:SetWordWrap(false)
    row.txt = txt

    local stateTxt = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    stateTxt:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    stateTxt:SetWidth(46)
    stateTxt:SetJustifyH("RIGHT")
    row.stateTxt = stateTxt

    protRowPool[index] = row
    return row
end

local function RenderProtectedTab(catalog)
    local q = NS.AddonAPI.Trim(protectedSearchText):lower()
    local items = {}

    for i = 1, #catalog.list do
        local entry = catalog.list[i]
        local match = (q == "") or entry.lowerTitle:find(q, 1, true) or entry.lowerName:find(q, 1, true)
        if match then
            local isProt, isCore = NS.Engine.IsProtected(NS.db, entry.name, catalog)
            items[#items + 1] = {
                entry = entry,
                isProt = isProt,
                isCore = isCore,
            }
        end
    end

    table.sort(items, function(a, b)
        if a.isCore ~= b.isCore then
            return a.isCore
        end
        if a.isProt ~= b.isProt then
            return a.isProt
        end
        return a.entry.lowerTitle < b.entry.lowerTitle
    end)

    local rowH = 24
    for i = 1, #items do
        local item = items[i]
        local entry = item.entry
        local row = GetOrCreateProtRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ui.protScrollChild, "TOPLEFT", 0, -(i - 1) * rowH)
        row:Show()

        row.cb:SetChecked(item.isProt)
        row.cb:SetEnabled(not item.isCore)
        row.cb:SetScript("OnClick", function(self)
            NS.Engine.SetProtected(NS.db, entry.name, self:GetChecked() and true or false)
            NS.NotifyAllUI(string.format("%s常驻保护：%s", self:GetChecked() and "已设为" or "已取消", entry.cleanTitle))
        end)

        if item.isCore then
            row.txt:SetText("|cff44ddff[核心]|r " .. entry.cleanTitle)
        elseif item.isProt then
            row.txt:SetText("|cffffcc44[保护]|r " .. entry.cleanTitle)
        else
            row.txt:SetText(entry.cleanTitle)
        end

        row.stateTxt:SetText(entry.enabled and "|cff44ff88已启|r" or "|cff777777禁用|r")
    end

    for i = #items + 1, #protRowPool do
        protRowPool[i]:Hide()
    end

    ui.protScrollChild:SetHeight(math.max(80, #items * rowH + 6))

    local protCount = NS.Engine.CountMap(NS.Engine.BuildProtectedMap(NS.db, catalog))
    ui.protSummary:SetText(string.format("当前常驻保护 %d 个（含核心保护），也可直接点左侧行内锁图标", protCount))
end

local function RenderScenesTab()
    ui.sceneEnableCb:SetChecked(NS.charDB.scenePromptEnabled ~= false)
    ui.sceneAccountCb:SetChecked(NS.charDB.useAccountSceneRules and true or false)
    ui.autoDepsCb:SetChecked(NS.db.autoResolveDeps ~= false)
    ui.minimapCb:SetChecked(NS.db.showMinimapButton ~= false)

    for i = 1, #NS.SCENES do
        local sc = NS.SCENES[i]
        local w = sceneRowWidgets[i]
        if w then
            local rule = NS.GetSceneRule(sc.key)
            local boundSet = rule and NS.Engine.FindSetById(NS.db, rule.setId) or nil
            if boundSet then
                w.setBtn:SetText("|cff44ff88" .. boundSet.name .. "|r")
                w.actionBtn:Show()
                w.actionBtn:SetText(rule.action == "add" and "+叠加" or "切换")
            else
                w.setBtn:SetText("|cff888888未绑定|r")
                w.actionBtn:Hide()
            end
        end
    end
end

local function SwitchActiveTab(tabKey)
    activeTab = tabKey
    HideContextMenu()

    ui.setsPane:SetShown(tabKey == "sets")
    ui.protPane:SetShown(tabKey == "protected")
    ui.scenesPane:SetShown(tabKey == "scenes")

    local tabs = {
        sets = { btn = ui.tabSetsBtn, text = "方案组合" },
        protected = { btn = ui.tabProtBtn, text = "常驻保护" },
        scenes = { btn = ui.tabScenesBtn, text = "场景切换" },
    }
    for k, info in pairs(tabs) do
        if k == tabKey then
            info.btn:SetText("|cff44ddff[" .. info.text .. "]|r")
        else
            info.btn:SetText(info.text)
        end
    end

    NS.RefreshSidePanel()
end

--------------------------------------------------------------------------------
-- Build SidePanel & Toggle Tab
--------------------------------------------------------------------------------
local function UpdateCollapseState()
    if not sidePanel or not expandTab then
        return
    end
    local collapsed = NS.db and NS.db.panelCollapsed
    sidePanel:SetShown(not collapsed)
    expandTab:SetShown(collapsed and true or false)
    if collapsed then
        HideContextMenu()
    else
        NS.RefreshSidePanel()
    end
end

local function CreateSidePanel()
    if sidePanel or not AddonList then
        return
    end

    -- Collapsed expand tab docked cleanly below AddonList's top-right Close button
    local tab = CreateFrame("Button", "ForeverAddonSetsExpandTab", AddonList, "UIPanelButtonTemplate")
    tab:SetSize(64, 24)
    tab:SetPoint("TOPLEFT", AddonList, "TOPRIGHT", 2, -32)
    tab:SetText("方案 ▶")
    tab:SetScript("OnClick", function()
        NS.db.panelCollapsed = false
        UpdateCollapseState()
    end)
    expandTab = tab

    -- Main Right-Docked Drawer
    local p = CreateFrame("Frame", "ForeverAddonSetsSidePanel", AddonList, "BackdropTemplate")
    p:SetWidth(310)
    p:SetPoint("TOPLEFT", AddonList, "TOPRIGHT", 2, 0)
    p:SetPoint("BOTTOMLEFT", AddonList, "BOTTOMRIGHT", 2, 0)
    p:SetClampedToScreen(true)
    p:EnableMouse(true)
    p:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    p:SetBackdropColor(0.05, 0.07, 0.10, 0.96)
    p:SetBackdropBorderColor(0.32, 0.52, 0.68, 0.95)
    sidePanel = p

    -- Header
    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -12)
    title:SetText("|cff44ddff插件方案管理|r |cff8899aa v" .. NS.VERSION .. "|r")

    local collapseBtn = MakeButton(p, "收起 ◀", 62, 20, function()
        NS.db.panelCollapsed = true
        UpdateCollapseState()
    end)
    collapseBtn:SetPoint("TOPRIGHT", p, "TOPRIGHT", -10, -9)

    -- Navigation Tabs (3 tabs)
    ui.tabSetsBtn = MakeButton(p, "方案组合", 94, 22, function() SwitchActiveTab("sets") end)
    ui.tabSetsBtn:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -34)

    ui.tabProtBtn = MakeButton(p, "常驻保护", 94, 22, function() SwitchActiveTab("protected") end)
    ui.tabProtBtn:SetPoint("LEFT", ui.tabSetsBtn, "RIGHT", 4, 0)

    ui.tabScenesBtn = MakeButton(p, "场景切换", 94, 22, function() SwitchActiveTab("scenes") end)
    ui.tabScenesBtn:SetPoint("LEFT", ui.tabProtBtn, "RIGHT", 4, 0)

    local sep = p:CreateTexture(nil, "ARTWORK")
    sep:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -60)
    sep:SetPoint("TOPRIGHT", p, "TOPRIGHT", -10, -60)
    sep:SetHeight(1)
    sep:SetColorTexture(0.28, 0.45, 0.58, 0.55)

    -- Status bar at very bottom
    local statusTxt = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusTxt:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 8)
    statusTxt:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 8)
    statusTxt:SetJustifyH("LEFT")
    statusTxt:SetWordWrap(false)
    statusTxt:SetText("|cff7799bb提示：点方案预览勾选，左侧行锁图标可设常驻|r")
    ui.statusTxt = statusTxt

    ----------------------------------------------------------------------------
    -- Pane 1: Sets List
    ----------------------------------------------------------------------------
    local setsPane = CreateFrame("Frame", nil, p)
    setsPane:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -64)
    setsPane:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -8, 24)
    ui.setsPane = setsPane

    local scopeText = setsPane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    scopeText:SetPoint("TOPLEFT", setsPane, "TOPLEFT", 4, -2)
    scopeText:SetPoint("TOPRIGHT", setsPane, "TOPRIGHT", -4, -2)
    scopeText:SetJustifyH("LEFT")
    scopeText:SetWordWrap(false)
    ui.scopeText = scopeText

    local setsBox = CreateFrame("Frame", nil, setsPane, "BackdropTemplate")
    setsBox:SetPoint("TOPLEFT", setsPane, "TOPLEFT", 2, -18)
    setsBox:SetPoint("BOTTOMRIGHT", setsPane, "BOTTOMRIGHT", -2, 62)
    setsBox:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    setsBox:SetBackdropColor(0.03, 0.04, 0.06, 0.85)
    setsBox:SetBackdropBorderColor(0.22, 0.32, 0.42, 0.9)

    local setsScroll = CreateFrame("ScrollFrame", "ForeverAddonSetsSideScroll", setsBox, "UIPanelScrollFrameTemplate")
    setsScroll:SetPoint("TOPLEFT", setsBox, "TOPLEFT", 4, -4)
    setsScroll:SetPoint("BOTTOMRIGHT", setsBox, "BOTTOMRIGHT", -24, 4)

    local setsChild = CreateFrame("Frame", nil, setsScroll)
    setsChild:SetSize(262, 100)
    setsScroll:SetScrollChild(setsChild)
    ui.setsScrollChild = setsChild

    local emptyHint = setsBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    emptyHint:SetPoint("CENTER", setsBox, "CENTER", -10, 0)
    emptyHint:SetWidth(220)
    emptyHint:SetJustifyH("CENTER")
    emptyHint:SetText("还没有保存任何插件方案。\n\n勾选好左侧插件后点击「存当前」，\n或点「新建挑选」自由组合插件！")
    ui.emptySetsHint = emptyHint

    -- Bottom action row 1
    local saveCurBtn = MakeButton(setsPane, "存当前为方案", 94, 24, function()
        HideContextMenu()
        OpenSaveCurrentDialog()
    end)
    saveCurBtn:SetPoint("BOTTOMLEFT", setsPane, "BOTTOMLEFT", 2, 32)

    local newPickBtn = MakeButton(setsPane, "新建挑选", 92, 24, function()
        HideContextMenu()
        NS.OpenSetEditor(nil)
    end)
    newPickBtn:SetPoint("LEFT", saveCurBtn, "RIGHT", 4, 0)

    local undoBtn = MakeButton(setsPane, "恢复切换前", 96, 24, function()
        HideContextMenu()
        NS.UndoLastSwitch({ reload = false })
    end)
    undoBtn:SetPoint("LEFT", newPickBtn, "RIGHT", 4, 0)
    ui.undoBtn = undoBtn

    -- Bottom action row 2: One-click commit & reload
    local reloadBtn = MakeButton(setsPane, "一键保存并重载", 290, 26, function()
        HideContextMenu()
        NS.CommitAndReload()
    end)
    reloadBtn:SetPoint("BOTTOMLEFT", setsPane, "BOTTOMLEFT", 2, 2)
    ui.reloadBtn = reloadBtn

    ----------------------------------------------------------------------------
    -- Pane 2: Protected (Always-On) AddOns
    ----------------------------------------------------------------------------
    local protPane = CreateFrame("Frame", nil, p)
    protPane:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -64)
    protPane:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -8, 24)
    protPane:Hide()
    ui.protPane = protPane

    local protSummary = protPane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    protSummary:SetPoint("TOPLEFT", protPane, "TOPLEFT", 4, -2)
    protSummary:SetWidth(286)
    protSummary:SetJustifyH("LEFT")
    ui.protSummary = protSummary

    local protSearch = CreateFrame("EditBox", nil, protPane, "InputBoxTemplate")
    protSearch:SetSize(276, 22)
    protSearch:SetPoint("TOPLEFT", protPane, "TOPLEFT", 8, -32)
    protSearch:SetAutoFocus(false)

    local protPlaceholder = protSearch:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    protPlaceholder:SetPoint("LEFT", protSearch, "LEFT", 6, 0)
    protPlaceholder:SetText("搜索要设为常驻保护的插件...")

    protSearch:SetScript("OnTextChanged", function(self)
        local txt = self:GetText() or ""
        protPlaceholder:SetShown(txt == "")
        protectedSearchText = txt
        NS.RefreshSidePanel()
    end)
    protSearch:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    protSearch:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    local protBox = CreateFrame("Frame", nil, protPane, "BackdropTemplate")
    protBox:SetPoint("TOPLEFT", protPane, "TOPLEFT", 2, -60)
    protBox:SetPoint("BOTTOMRIGHT", protPane, "BOTTOMRIGHT", -2, 34)
    protBox:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    protBox:SetBackdropColor(0.03, 0.04, 0.06, 0.85)
    protBox:SetBackdropBorderColor(0.22, 0.32, 0.42, 0.9)

    local protScroll = CreateFrame("ScrollFrame", "ForeverAddonSetsProtScroll", protBox, "UIPanelScrollFrameTemplate")
    protScroll:SetPoint("TOPLEFT", protBox, "TOPLEFT", 4, -4)
    protScroll:SetPoint("BOTTOMRIGHT", protBox, "BOTTOMRIGHT", -24, 4)

    local protChild = CreateFrame("Frame", nil, protScroll)
    protChild:SetSize(262, 100)
    protScroll:SetScrollChild(protChild)
    ui.protScrollChild = protChild

    local lockEnabledBtn = MakeButton(protPane, "锁定当前已启用", 142, 24, function()
        local scopeChar = select(1, NS.AddonAPI.GetAddonListScope())
        local catalog = NS.AddonAPI.BuildCatalog(scopeChar)
        local added = 0
        for i = 1, #catalog.list do
            local e = catalog.list[i]
            if e.enabled and not NS.Engine.IsProtected(NS.db, e.name, catalog) then
                NS.Engine.SetProtected(NS.db, e.name, true)
                added = added + 1
            end
        end
        NS.NotifyAllUI(string.format("已将 %d 个当前启用插件加入常驻保护", added))
    end)
    lockEnabledBtn:SetPoint("BOTTOMLEFT", protPane, "BOTTOMLEFT", 2, 4)

    local clearProtBtn = MakeButton(protPane, "清空自选保护", 142, 24, function()
        NS.db.protectedAddons = {}
        NS.NotifyAllUI("已清空自选常驻保护（核心保护保留）")
    end)
    clearProtBtn:SetPoint("LEFT", lockEnabledBtn, "RIGHT", 6, 0)

    ----------------------------------------------------------------------------
    -- Pane 3: Scene Rules & Options
    ----------------------------------------------------------------------------
    local scenesPane = CreateFrame("Frame", nil, p)
    scenesPane:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -64)
    scenesPane:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -8, 24)
    scenesPane:Hide()
    ui.scenesPane = scenesPane

    ui.sceneEnableCb = MakeCheckbox(scenesPane, "进出场景不一致时弹出切换提示条", function(checked)
        NS.charDB.scenePromptEnabled = checked
        NS.NotifyAllUI(checked and "已启用场景切换提示" or "已关闭场景切换提示")
    end)
    ui.sceneEnableCb:SetPoint("TOPLEFT", scenesPane, "TOPLEFT", 2, -2)

    ui.sceneAccountCb = MakeCheckbox(scenesPane, "全角色共用场景绑定（否则按角色独立）", function(checked)
        NS.charDB.useAccountSceneRules = checked
        NS.NotifyAllUI(checked and "已切换为全角色共用场景绑定" or "已切换为当前角色独立场景绑定")
    end)
    ui.sceneAccountCb:SetPoint("TOPLEFT", scenesPane, "TOPLEFT", 2, -26)

    local ruleHeader = scenesPane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ruleHeader:SetPoint("TOPLEFT", scenesPane, "TOPLEFT", 4, -56)
    ruleHeader:SetText("|cff44ddff场景绑定（点击方案名循环切换）：|r")

    sceneRowWidgets = {}
    for i = 1, #NS.SCENES do
        local sc = NS.SCENES[i]
        local rowY = -76 - (i - 1) * 30

        local label = scenesPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("TOPLEFT", scenesPane, "TOPLEFT", 6, rowY - 4)
        label:SetWidth(86)
        label:SetJustifyH("LEFT")
        label:SetText(sc.label)

        local setBtn = MakeButton(scenesPane, "未绑定", 136, 22, function()
            local sets = NS.db.sets or {}
            if #sets == 0 then
                NS.NotifyAllUI("请先在「方案组合」中创建至少一个方案。")
                return
            end
            local curRule = NS.GetSceneRule(sc.key)
            local curIdx = 0
            if curRule and curRule.setId then
                for idx = 1, #sets do
                    if sets[idx].id == curRule.setId then
                        curIdx = idx
                        break
                    end
                end
            end
            local nextIdx = curIdx + 1
            if nextIdx > #sets then
                NS.SetSceneRule(sc.key, nil)
                NS.NotifyAllUI(sc.label .. "：已解除绑定")
            else
                local nextSet = sets[nextIdx]
                local defaultAction = (nextSet.mode == "pack") and "add" or "switch"
                NS.SetSceneRule(sc.key, nextSet.id, defaultAction)
                NS.NotifyAllUI(string.format("%s → 绑定【%s】", sc.label, nextSet.name))
            end
        end)
        setBtn:SetPoint("LEFT", label, "RIGHT", 4, 0)

        local actionBtn = MakeButton(scenesPane, "切换", 56, 22, function()
            local curRule = NS.GetSceneRule(sc.key)
            if not curRule or not curRule.setId then
                return
            end
            local nextAction = (curRule.action == "add") and "switch" or "add"
            NS.SetSceneRule(sc.key, curRule.setId, nextAction)
            NS.NotifyAllUI(sc.label .. "触发方式：" .. (nextAction == "add" and "+叠加启用" or "独占切换"))
        end)
        actionBtn:SetPoint("LEFT", setBtn, "RIGHT", 4, 0)

        sceneRowWidgets[i] = {
            label = label,
            setBtn = setBtn,
            actionBtn = actionBtn,
        }
    end

    local optSep = scenesPane:CreateTexture(nil, "ARTWORK")
    optSep:SetPoint("TOPLEFT", scenesPane, "TOPLEFT", 2, -264)
    optSep:SetPoint("TOPRIGHT", scenesPane, "TOPRIGHT", -2, -264)
    optSep:SetHeight(1)
    optSep:SetColorTexture(0.28, 0.45, 0.58, 0.45)

    ui.autoDepsCb = MakeCheckbox(scenesPane, "应用方案时自动补全前置依赖", function(checked)
        NS.db.autoResolveDeps = checked
        NS.NotifyAllUI(checked and "已开启前置依赖自动补全" or "已关闭前置依赖自动补全")
    end)
    ui.autoDepsCb:SetPoint("TOPLEFT", scenesPane, "TOPLEFT", 2, -272)

    ui.minimapCb = MakeCheckbox(scenesPane, "显示小地图快捷按钮（右键快切方案）", function(checked)
        NS.db.showMinimapButton = checked
        if NS.UpdateMinimapButtonVisibility then
            NS.UpdateMinimapButtonVisibility()
        end
        NS.NotifyAllUI(checked and "已显示小地图按钮" or "已隐藏小地图按钮")
    end)
    ui.minimapCb:SetPoint("TOPLEFT", scenesPane, "TOPLEFT", 2, -296)

    local testSceneBtn = MakeButton(scenesPane, "立即检测当前场景", 142, 24, function()
        if NS.CheckSceneNow then
            NS.CheckSceneNow(true)
        end
    end)
    testSceneBtn:SetPoint("BOTTOMLEFT", scenesPane, "BOTTOMLEFT", 2, 4)

    local resetBannerBtn = MakeButton(scenesPane, "重置提示条位置", 142, 24, function()
        NS.db.bannerPos = { point = "TOP", x = 0, y = -110 }
        if NS.ResetSceneBannerPosition then
            NS.ResetSceneBannerPosition()
        end
        NS.NotifyAllUI("已重置场景提示条默认位置")
    end)
    resetBannerBtn:SetPoint("LEFT", testSceneBtn, "RIGHT", 6, 0)

    SwitchActiveTab("sets")
    UpdateCollapseState()
end

--------------------------------------------------------------------------------
-- Public Refresh & Zero-Taint Hooking into Blizzard AddonList
--------------------------------------------------------------------------------
function NS.RefreshSidePanel(statusOverride)
    if statusOverride ~= nil then
        lastStatusMessage = statusOverride
    end
    if not sidePanel or not AddonList or not AddonList:IsShown() then
        return
    end
    if lastStatusMessage ~= "" then
        ui.statusTxt:SetText("|cff44ddff" .. lastStatusMessage .. "|r")
    end

    if NS.db and NS.db.panelCollapsed then
        return
    end

    local scopeChar, scopeLabel = NS.AddonAPI.GetAddonListScope()
    local catalog = NS.AddonAPI.BuildCatalog(scopeChar)

    if activeTab == "sets" then
        RenderSetsTab(catalog, scopeLabel)
    elseif activeTab == "protected" then
        RenderProtectedTab(catalog)
    elseif activeTab == "scenes" then
        RenderScenesTab()
    end
end

local function ScheduleSyncFromAddonList()
    if pendingSync then
        return
    end
    if C_Timer and C_Timer.After then
        pendingSync = true
        C_Timer.After(0, function()
            pendingSync = false
            NS.RefreshNativeRowPins()
            NS.RefreshSidePanel()
        end)
    else
        NS.RefreshNativeRowPins()
        NS.RefreshSidePanel()
    end
end

function NS.AttachToAddonList()
    if attached or not AddonList then
        return
    end
    attached = true

    CreateSidePanel()

    AddonList:HookScript("OnShow", function()
        UpdateCollapseState()
        ScheduleSyncFromAddonList()
    end)

    AddonList:HookScript("OnHide", function()
        HideContextMenu()
    end)

    if type(AddonList_Update) == "function" then
        pcall(hooksecurefunc, "AddonList_Update", ScheduleSyncFromAddonList)
    elseif type(AddonList.Update) == "function" then
        pcall(hooksecurefunc, AddonList, "Update", ScheduleSyncFromAddonList)
    end
    if type(AddonList_Enable) == "function" then
        pcall(hooksecurefunc, "AddonList_Enable", ScheduleSyncFromAddonList)
    end
    if type(AddonList_EnableAll) == "function" then
        pcall(hooksecurefunc, "AddonList_EnableAll", ScheduleSyncFromAddonList)
    end
    if type(AddonList_DisableAll) == "function" then
        pcall(hooksecurefunc, "AddonList_DisableAll", ScheduleSyncFromAddonList)
    end
    if type(AddonList_InitAddon) == "function" then
        pcall(hooksecurefunc, "AddonList_InitAddon", function(entry)
            UpdateSingleRowPin(entry)
        end)
    end
    if type(AddonList_InitButton) == "function" then
        pcall(hooksecurefunc, "AddonList_InitButton", function(entry)
            UpdateSingleRowPin(entry)
        end)
    end

    -- Hook ScrollBox live scrolling & frame acquisition cleanly
    if AddonList.ScrollBox and type(AddonList.ScrollBox.RegisterCallback) == "function" then
        local callbackOwner = {}
        local events = (ScrollBoxListMixin and ScrollBoxListMixin.Event) or (BaseScrollBoxEvents) or {}
        if events.OnUpdate then
            pcall(AddonList.ScrollBox.RegisterCallback, AddonList.ScrollBox, events.OnUpdate, function()
                NS.RefreshNativeRowPins()
            end, callbackOwner)
        end
        if events.OnScroll then
            pcall(AddonList.ScrollBox.RegisterCallback, AddonList.ScrollBox, events.OnScroll, function()
                NS.RefreshNativeRowPins()
            end, callbackOwner)
        end
        if events.OnDataRangeChanged then
            pcall(AddonList.ScrollBox.RegisterCallback, AddonList.ScrollBox, events.OnDataRangeChanged, function()
                NS.RefreshNativeRowPins()
            end, callbackOwner)
        end
        if events.OnAcquiredFrame then
            pcall(AddonList.ScrollBox.RegisterCallback, AddonList.ScrollBox, events.OnAcquiredFrame, function(_, frame)
                UpdateSingleRowPin(frame)
            end, callbackOwner)
        end
    end

    if AddonList:IsShown() then
        UpdateCollapseState()
        ScheduleSyncFromAddonList()
    end
end
