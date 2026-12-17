local _, NS = ...

local SLOT_SPACING = 5
local HEADER_HEIGHT = 34
local TAB_BAR_HEIGHT = 28
local PROMPT_HEIGHT = 30
local DRAWER_HEIGHT = 48
local PAD_X = 12
local PAD_Y = 10

local QUALITY_COLORS = {
    [0] = { 0.55, 0.55, 0.55 }, -- Poor
    [1] = { 0.85, 0.85, 0.85 }, -- Common
    [2] = { 0.12, 0.90, 0.12 }, -- Uncommon
    [3] = { 0.15, 0.55, 1.00 }, -- Rare
    [4] = { 0.68, 0.25, 0.96 }, -- Epic
    [5] = { 1.00, 0.50, 0.00 }, -- Legendary
    [6] = { 0.90, 0.80, 0.50 }, -- Artifact
    [7] = { 0.00, 0.80, 1.00 }, -- Heirloom
}

NS.currentCategoryIndex = 1
NS.displayEntries = {}
NS.slotButtons = {}
NS.bagFrame = nil

local tabButtons = {}
local drawerButtons = {}
local cursorFrame = nil
local titleText, capText, moneyText, promptText, combatText, emptyHintText
local drawerFrame, gridContainer

local function GetQualityColor(q)
    if GetItemQualityColor and q ~= nil then
        local ok, r, g, b = pcall(GetItemQualityColor, q)
        if ok and r and g and b then
            return r, g, b
        end
    end
    local c = QUALITY_COLORS[q or 1] or QUALITY_COLORS[1]
    return c[1], c[2], c[3]
end

local function SaveFramePosition(frame)
    if not NS.db or not frame then
        return
    end
    local point, _, relPoint, x, y = frame:GetPoint(1)
    if point then
        NS.db.point = point
        NS.db.relPoint = relPoint or point
        NS.db.x = math.floor((x or 0) + 0.5)
        NS.db.y = math.floor((y or 0) + 0.5)
    end
end

local function CreateSlotButton(index)
    local btnName = "ForeverPadBagSlot" .. index
    local btn = CreateFrame("Button", btnName, gridContainer, "SecureActionButtonTemplate")
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetAttribute("type1", nil)
    btn:SetAttribute("type2", "item")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.09, 0.12, 0.88)
    btn.bg = bg

    local border = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    border:SetAllPoints()
    border:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1.5,
    })
    border:SetBackdropBorderColor(0.28, 0.30, 0.36, 0.9)
    btn.border = border

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.icon = icon

    local cooldown = CreateFrame("Cooldown", btnName .. "Cooldown", btn, "CooldownFrameTemplate")
    cooldown:SetAllPoints(icon)
    btn.cooldown = cooldown

    local count = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    count:SetPoint("BOTTOMRIGHT", -3, 3)
    count:SetJustifyH("RIGHT")
    btn.count = count

    local badge = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badge:SetPoint("TOPLEFT", 3, -2)
    badge:SetJustifyH("LEFT")
    btn.badge = badge

    local newGlow = btn:CreateTexture(nil, "OVERLAY")
    newGlow:SetSize(10, 10)
    newGlow:SetPoint("TOPRIGHT", -2, -2)
    newGlow:SetColorTexture(0.25, 0.95, 0.45, 0.95)
    newGlow:Hide()
    btn.newGlow = newGlow

    local lockOverlay = btn:CreateTexture(nil, "OVERLAY")
    lockOverlay:SetAllPoints(icon)
    lockOverlay:SetColorTexture(0, 0, 0, 0.55)
    lockOverlay:Hide()
    btn.lockOverlay = lockOverlay

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(icon)
    hl:SetColorTexture(1, 1, 1, 0.16)

    btn:SetScript("PostClick", function(self, mouseButton)
        if not self._entry then
            return
        end
        if mouseButton == "LeftButton" then
            if NS.SetCursorIndex then
                NS.SetCursorIndex(self._displayIndex, false)
            end
            if IsShiftKeyDown and IsShiftKeyDown() and self._entry.hyperlink then
                if ChatEdit_InsertLink then
                    pcall(ChatEdit_InsertLink, self._entry.hyperlink)
                    return
                end
            end
            NS.PickupSlotItem(self._entry.bag, self._entry.slot)
        end
    end)

    btn:SetScript("OnEnter", function(self)
        if self._displayIndex and NS.SetCursorIndex then
            NS.SetCursorIndex(self._displayIndex, true)
        end
    end)

    btn:SetScript("OnLeave", function()
        if GameTooltip and GameTooltip:IsOwned(NS.bagFrame) then
            GameTooltip:Hide()
        end
    end)

    return btn
end

local function GetOrCreateSlotButton(index)
    local btn = NS.slotButtons[index]
    if not btn then
        btn = CreateSlotButton(index)
        NS.slotButtons[index] = btn
    end
    return btn
end

local function CreateHeaderButton(parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local function CreateBagDrawer(parent)
    drawerFrame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    drawerFrame:SetHeight(DRAWER_HEIGHT)
    drawerFrame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    drawerFrame:SetBackdropColor(0.06, 0.07, 0.10, 0.92)
    drawerFrame:SetBackdropBorderColor(0.26, 0.30, 0.38, 0.9)

    local lbl = drawerFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", 10, 0)
    lbl:SetText("已装备背包槽:")

    for i = 1, 4 do
        local b = CreateFrame("Button", "ForeverPadBagEquipSlot" .. i, drawerFrame, "BackdropTemplate")
        b:SetSize(36, 36)
        b:SetPoint("LEFT", lbl, "RIGHT", 10 + (i - 1) * 44, 0)
        b:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        b:SetBackdropColor(0.10, 0.11, 0.15, 0.95)
        b:SetBackdropBorderColor(0.40, 0.44, 0.52, 0.9)

        local tex = b:CreateTexture(nil, "ARTWORK")
        tex:SetPoint("TOPLEFT", 2, -2)
        tex:SetPoint("BOTTOMRIGHT", -2, 2)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon = tex

        local slotsTxt = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        slotsTxt:SetPoint("BOTTOMRIGHT", -2, 2)
        b.slotsTxt = slotsTxt

        b:SetScript("OnClick", function(self)
            if InCombatLockdown and InCombatLockdown() then
                NS.Print("战斗中无法更换背包。")
                return
            end
            if self._invID and PickupInventoryItem then
                pcall(PickupInventoryItem, self._invID)
            end
        end)

        b:SetScript("OnEnter", function(self)
            if self._invID and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", self._invID)
                GameTooltip:Show()
            end
        end)

        b:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)

        drawerButtons[i] = b
    end

    drawerFrame:Hide()
end

local function CreateBagFrame()
    if NS.bagFrame then
        return NS.bagFrame
    end

    local f = CreateFrame("Frame", "ForeverPadBagFrame", UIParent, "BackdropTemplate")
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if not (InCombatLockdown and InCombatLockdown()) then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveFramePosition(self)
    end)

    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.05, 0.06, 0.09, 0.96)
    f:SetBackdropBorderColor(0.42, 0.48, 0.60, 0.95)

    if UISpecialFrames then
        table.insert(UISpecialFrames, "ForeverPadBagFrame")
    end

    -- Header
    titleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("TOPLEFT", PAD_X, -11)
    titleText:SetText("|cff33ccff手柄背包|r")

    capText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    capText:SetPoint("LEFT", titleText, "RIGHT", 8, 0)
    capText:SetText("0/0")

    moneyText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    moneyText:SetPoint("LEFT", capText, "RIGHT", 12, 0)
    moneyText:SetText("")

    local closeBtn = CreateHeaderButton(f, "×", 24, function()
        NS.CloseBagFrame()
    end)
    closeBtn:SetPoint("TOPRIGHT", -PAD_X, -8)

    local optBtn = CreateHeaderButton(f, "设置", 46, function()
        if NS.ToggleConfigWindow then
            NS.ToggleConfigWindow()
        end
    end)
    optBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)

    local drawerBtn = CreateHeaderButton(f, "背包槽", 56, function()
        NS.ToggleBagDrawer()
    end)
    drawerBtn:SetPoint("RIGHT", optBtn, "LEFT", -4, 0)

    local sortBtn = CreateHeaderButton(f, "整理", 46, function()
        NS.SortBags()
    end)
    sortBtn:SetPoint("RIGHT", drawerBtn, "LEFT", -4, 0)

    -- Category Tab Bar
    for i, cat in ipairs(NS.CATEGORIES) do
        local tb = CreateFrame("Button", nil, f, "BackdropTemplate")
        tb:SetHeight(22)
        tb:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        local txt = tb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("CENTER", 0, 0)
        tb.text = txt
        tb._catIndex = i
        tb:SetScript("OnClick", function(self)
            NS.SetCategoryIndex(self._catIndex)
        end)
        tabButtons[i] = tb
    end

    -- Grid Container
    gridContainer = CreateFrame("Frame", nil, f)
    gridContainer:SetPoint("TOPLEFT", PAD_X, -(HEADER_HEIGHT + TAB_BAR_HEIGHT + 6))

    emptyHintText = gridContainer:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyHintText:SetPoint("CENTER", 0, 0)
    emptyHintText:SetText("当前分类下没有物品")
    emptyHintText:Hide()

    -- Virtual GamePad Cursor Frame
    cursorFrame = CreateFrame("Frame", "ForeverPadBagCursorFrame", gridContainer, "BackdropTemplate")
    cursorFrame:SetFrameLevel(gridContainer:GetFrameLevel() + 25)
    cursorFrame:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 3,
    })
    cursorFrame:SetBackdropBorderColor(1.0, 0.84, 0.15, 1.0)
    local innerGlow = cursorFrame:CreateTexture(nil, "OVERLAY")
    innerGlow:SetPoint("TOPLEFT", 2, -2)
    innerGlow:SetPoint("BOTTOMRIGHT", -2, 2)
    innerGlow:SetColorTexture(1.0, 0.90, 0.30, 0.14)
    cursorFrame:Hide()

    -- Collapsible 4-Bag-Slot Drawer
    CreateBagDrawer(f)

    -- Bottom Prompt Bar
    local promptBg = CreateFrame("Frame", nil, f, "BackdropTemplate")
    promptBg:SetHeight(PROMPT_HEIGHT)
    promptBg:SetPoint("BOTTOMLEFT", PAD_X - 2, PAD_Y - 2)
    promptBg:SetPoint("BOTTOMRIGHT", -(PAD_X - 2), PAD_Y - 2)
    promptBg:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    promptBg:SetBackdropColor(0.08, 0.10, 0.14, 0.94)
    promptBg:SetBackdropBorderColor(0.24, 0.30, 0.40, 0.85)

    promptText = promptBg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    promptText:SetPoint("LEFT", 8, 0)
    promptText:SetPoint("RIGHT", -8, 0)
    promptText:SetJustifyH("LEFT")

    combatText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    combatText:SetPoint("BOTTOMRIGHT", promptBg, "TOPRIGHT", -2, 4)
    combatText:SetText("|cffff5555战斗中：已释放手柄战斗按键|r")
    combatText:Hide()

    f:SetScript("OnShow", function()
        NS.RefreshBagFrame(true)
        if NS.OnBagFrameShown then
            NS.OnBagFrameShown()
        end
    end)

    f:SetScript("OnHide", function()
        if GameTooltip and GameTooltip:IsOwned(f) then
            GameTooltip:Hide()
        end
        if NS.OnBagFrameHidden then
            NS.OnBagFrameHidden()
        end
    end)

    f:Hide()
    NS.bagFrame = f
    NS.ApplyBagLayout()
    return f
end

function NS.ApplyBagLayout()
    if not NS.bagFrame or not NS.db then
        return
    end
    NS.bagFrame:SetScale(NS.db.scale or 1.0)
    NS.bagFrame:ClearAllPoints()
    NS.bagFrame:SetPoint(NS.db.point or "CENTER", UIParent, NS.db.relPoint or "CENTER", NS.db.x or 220, NS.db.y or 0)
    if NS.bagFrame:IsShown() then
        NS.RefreshBagFrame()
    end
end

function NS.RefreshMoney()
    if not moneyText then
        return
    end
    if GetMoney and GetCoinTextureString then
        local ok, txt = pcall(GetCoinTextureString, GetMoney())
        if ok and txt then
            moneyText:SetText(txt)
        end
    end
end

function NS.RefreshCooldowns()
    if not NS.bagFrame or not NS.bagFrame:IsShown() then
        return
    end
    for i = 1, #NS.displayEntries do
        local btn = NS.slotButtons[i]
        local entry = NS.displayEntries[i]
        if btn and btn:IsShown() and entry and entry.hasItem and btn.cooldown then
            local startTime, duration, enable = NS.GetSlotCooldown(entry.bag, entry.slot)
            if enable == 1 and duration > 0 and startTime > 0 then
                if CooldownFrame_Set then
                    pcall(CooldownFrame_Set, btn.cooldown, startTime, duration, enable)
                else
                    btn.cooldown:SetCooldown(startTime, duration)
                end
            else
                btn.cooldown:Clear()
            end
        end
    end
end

function NS.RefreshLocks()
    if not NS.bagFrame or not NS.bagFrame:IsShown() then
        return
    end
    for i = 1, #NS.displayEntries do
        local btn = NS.slotButtons[i]
        local entry = NS.displayEntries[i]
        if btn and btn:IsShown() and entry then
            local info = NS.GetSlotItemInfo(entry.bag, entry.slot)
            local locked = info and info.isLocked or false
            entry.isLocked = locked
            btn.lockOverlay:SetShown(locked)
        end
    end
end

local function RefreshDrawer()
    if not drawerFrame then
        return
    end
    if not (NS.db and NS.db.showBagDrawer) then
        drawerFrame:Hide()
        return
    end
    local bags = NS.GetBagSlotsInfo()
    for i = 1, 4 do
        local b = drawerButtons[i]
        local info = bags[i]
        if b and info then
            b._invID = info.invID
            if info.icon then
                b.icon:SetTexture(info.icon)
                b.icon:Show()
                b.slotsTxt:SetText(info.numSlots > 0 and tostring(info.numSlots) or "")
            else
                b.icon:Hide()
                b.slotsTxt:SetText("空")
            end
        end
    end
    drawerFrame:Show()
end

function NS.UpdatePromptBar()
    if not promptText then
        return
    end
    local inCombat = InCombatLockdown and InCombatLockdown()
    if combatText then
        combatText:SetShown(inCombat)
    end

    local hasCursorItem = CursorHasItem and CursorHasItem()
    if hasCursorItem then
        promptText:SetText("|cffffd200[A/X]|r 放到此处   |cffffd200[Y]|r 整理   |cffffd200[B]|r 取消拿起")
    elseif NS.isMerchantOpen then
        promptText:SetText("|cffffd200[A]|r 出售   |cffffd200[LT]|r 一键卖垃圾   |cffffd200[Y]|r 整理   |cffffd200[LB/RB]|r 分类   |cffffd200[B]|r 关闭")
    elseif NS.isBankOpen then
        promptText:SetText("|cffffd200[A]|r 存入银行   |cffffd200[X]|r 拿起   |cffffd200[Y]|r 整理   |cffffd200[LB/RB]|r 分类   |cffffd200[B]|r 关闭")
    elseif NS.isMailOpen then
        promptText:SetText("|cffffd200[A]|r 放入邮件   |cffffd200[X]|r 拿起   |cffffd200[Y]|r 整理   |cffffd200[B]|r 关闭")
    else
        promptText:SetText("|cffffd200[A]|r 使用/装备   |cffffd200[X]|r 拿起/移动   |cffffd200[Y]|r 一键整理   |cffffd200[LB/RB]|r 分类   |cffffd200[L3]|r 背包槽   |cffffd200[B]|r 关闭")
    end
end

function NS.UpdateCursorVisual(index)
    if not cursorFrame then
        return
    end
    local btn = index and NS.slotButtons[index]
    if not btn or not btn:IsShown() then
        cursorFrame:Hide()
        if GameTooltip and NS.bagFrame and GameTooltip:IsOwned(NS.bagFrame) then
            GameTooltip:Hide()
        end
        return
    end

    cursorFrame:ClearAllPoints()
    cursorFrame:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 2)
    cursorFrame:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
    cursorFrame:Show()

    local entry = btn._entry
    if entry and entry.key and entry.isNew then
        NS.ClearNewFlag(entry.key)
        entry.isNew = false
        btn.newGlow:Hide()
    end

    -- Show Tooltip anchored cleanly outside the bag frame
    if GameTooltip and NS.bagFrame then
        local screenW = UIParent:GetWidth() or 1280
        local cx = NS.bagFrame:GetCenter() or (screenW / 2)
        if cx > screenW * 0.5 then
            GameTooltip:SetOwner(NS.bagFrame, "ANCHOR_NONE")
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint("TOPRIGHT", NS.bagFrame, "TOPLEFT", -8, -4)
        else
            GameTooltip:SetOwner(NS.bagFrame, "ANCHOR_NONE")
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint("TOPLEFT", NS.bagFrame, "TOPRIGHT", 8, -4)
        end

        if entry and entry.hasItem then
            pcall(GameTooltip.SetBagItem, GameTooltip, entry.bag, entry.slot)
            GameTooltip:Show()
            if NS.db and NS.db.autoCompare and entry.isEquippable and GameTooltip_ShowCompareItem then
                pcall(GameTooltip_ShowCompareItem, GameTooltip)
            end
        else
            GameTooltip:Hide()
        end
    end
end

function NS.RefreshBagFrame(isOpening)
    if not NS.bagFrame then
        CreateBagFrame()
    end
    if not NS.bagFrame:IsShown() and not isOpening then
        return
    end

    local inCombat = InCombatLockdown and InCombatLockdown()
    local cat = NS.CATEGORIES[NS.currentCategoryIndex] or NS.CATEGORIES[1]
    local entries, counts, used, total = NS.BuildSlotList(cat.key)
    NS.displayEntries = entries

    capText:SetText(string.format("%d/%d", used, total))
    NS.RefreshMoney()

    local cols = math.max(6, math.min(14, (NS.db and NS.db.columns) or 10))
    local slotSize = math.max(32, math.min(56, (NS.db and NS.db.slotSize) or 42))
    local numItems = #entries
    local rows = math.max(1, math.ceil(math.max(1, numItems) / cols))

    local gridW = cols * slotSize + (cols - 1) * SLOT_SPACING
    local gridH = rows * slotSize + (rows - 1) * SLOT_SPACING
    local minFrameW = 460
    local frameW = math.max(minFrameW, gridW + PAD_X * 2)

    local drawerExtra = (NS.db and NS.db.showBagDrawer) and (DRAWER_HEIGHT + 8) or 0
    local frameH = HEADER_HEIGHT + TAB_BAR_HEIGHT + 8 + gridH + 10 + drawerExtra + PROMPT_HEIGHT + PAD_Y

    if not inCombat then
        NS.bagFrame:SetSize(frameW, frameH)
        gridContainer:SetSize(gridW, gridH)
    else
        NS.pendingRefresh = true
    end

    -- Layout Category Tabs
    local tabGap = 4
    local tabW = math.floor((frameW - PAD_X * 2 - tabGap * (#NS.CATEGORIES - 1)) / #NS.CATEGORIES)
    for i, c in ipairs(NS.CATEGORIES) do
        local tb = tabButtons[i]
        tb:SetWidth(tabW)
        tb:ClearAllPoints()
        tb:SetPoint("TOPLEFT", NS.bagFrame, "TOPLEFT", PAD_X + (i - 1) * (tabW + tabGap), -(HEADER_HEIGHT + 2))
        local cnt = counts[c.key] or 0
        tb.text:SetText(string.format("%s (%d)", c.label, cnt))
        if i == NS.currentCategoryIndex then
            tb:SetBackdropColor(0.20, 0.34, 0.52, 0.96)
            tb:SetBackdropBorderColor(1.0, 0.82, 0.20, 1.0)
            tb.text:SetTextColor(1.0, 0.94, 0.65)
        else
            tb:SetBackdropColor(0.10, 0.11, 0.15, 0.85)
            tb:SetBackdropBorderColor(0.26, 0.30, 0.38, 0.85)
            tb.text:SetTextColor(0.76, 0.80, 0.88)
        end
    end

    -- Layout Drawer
    if drawerFrame then
        drawerFrame:ClearAllPoints()
        drawerFrame:SetPoint("BOTTOMLEFT", NS.bagFrame, "BOTTOMLEFT", PAD_X, PAD_Y + PROMPT_HEIGHT + 6)
        drawerFrame:SetPoint("BOTTOMRIGHT", NS.bagFrame, "BOTTOMRIGHT", -PAD_X, PAD_Y + PROMPT_HEIGHT + 6)
        RefreshDrawer()
    end

    -- Populate Item Grid
    emptyHintText:SetShown(numItems == 0)
    for i = 1, numItems do
        local entry = entries[i]
        local btn = GetOrCreateSlotButton(i)
        btn._entry = entry
        btn._displayIndex = i

        local r = math.floor((i - 1) / cols)
        local c = (i - 1) % cols
        local x = c * (slotSize + SLOT_SPACING)
        local y = -r * (slotSize + SLOT_SPACING)

        if not inCombat then
            btn:SetSize(slotSize, slotSize)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", gridContainer, "TOPLEFT", x, y)
            btn:SetAttribute("type2", "item")
            btn:SetAttribute("item2", entry.bag .. " " .. entry.slot)
            btn:Show()
        end

        if entry.hasItem then
            btn.icon:SetTexture(entry.icon or 134400)
            btn.icon:Show()
            local qr, qg, qb = GetQualityColor(entry.quality)
            if entry.quality and entry.quality >= 2 then
                btn.border:SetBackdropBorderColor(qr, qg, qb, 0.95)
            elseif entry.quality == 0 then
                btn.border:SetBackdropBorderColor(0.45, 0.45, 0.45, 0.85)
            else
                btn.border:SetBackdropBorderColor(0.38, 0.40, 0.48, 0.90)
            end

            if entry.stackCount and entry.stackCount > 1 then
                btn.count:SetText(tostring(entry.stackCount))
                btn.count:Show()
            else
                btn.count:Hide()
            end

            if entry.isQuestItem then
                btn.badge:SetText("|cffffd200!|r")
                btn.badge:Show()
            elseif entry.quality == 0 and NS.isMerchantOpen then
                btn.badge:SetText("|cffbbbbbb$|r")
                btn.badge:Show()
            else
                btn.badge:Hide()
            end

            btn.newGlow:SetShown(entry.isNew)
            btn.lockOverlay:SetShown(entry.isLocked)
        else
            btn.icon:Hide()
            btn.count:Hide()
            btn.badge:Hide()
            btn.newGlow:Hide()
            btn.lockOverlay:Hide()
            btn.border:SetBackdropBorderColor(0.22, 0.24, 0.30, 0.70)
            btn.cooldown:Clear()
        end
    end

    if not inCombat then
        for i = numItems + 1, #NS.slotButtons do
            NS.slotButtons[i]:Hide()
            NS.slotButtons[i]._entry = nil
        end
    end

    NS.RefreshCooldowns()
    NS.UpdatePromptBar()

    if NS.SyncCursorAfterRefresh then
        NS.SyncCursorAfterRefresh(isOpening)
    end
end

function NS.SetCategoryIndex(idx)
    local total = #NS.CATEGORIES
    if idx < 1 then
        idx = total
    elseif idx > total then
        idx = 1
    end
    NS.currentCategoryIndex = idx
    NS.RefreshBagFrame(false)
    if NS.ResetCursorForCategory then
        NS.ResetCursorForCategory()
    end
end

function NS.ToggleBagDrawer()
    if not NS.db then
        return
    end
    NS.db.showBagDrawer = not NS.db.showBagDrawer
    NS.RefreshBagFrame(false)
end

function NS.OpenBagFrame()
    if not NS.bagFrame then
        CreateBagFrame()
    end
    if not NS.bagFrame:IsShown() then
        NS.bagFrame:Show()
    else
        NS.RefreshBagFrame(false)
    end
end

function NS.CloseBagFrame()
    if NS.bagFrame and NS.bagFrame:IsShown() then
        NS.bagFrame:Hide()
    end
end

function NS.ToggleBagFrame()
    if not NS.bagFrame then
        CreateBagFrame()
    end
    if NS.bagFrame:IsShown() then
        NS.CloseBagFrame()
    else
        NS.OpenBagFrame()
    end
end
