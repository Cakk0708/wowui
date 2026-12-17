local _, NS = ...

NS.cursorIndex = 1

local bindingHandler = nil
local bindingsActive = false

local function CreateActionProxy(name, onClick)
    local btn = CreateFrame("Button", name, UIParent)
    btn:RegisterForClicks("AnyDown")
    btn:SetScript("OnClick", onClick)
    return btn
end

local function GetFocusedEntry()
    if not NS.displayEntries or #NS.displayEntries == 0 then
        return nil
    end
    return NS.displayEntries[NS.cursorIndex]
end

local function ApplyGamepadBindings()
    if not bindingHandler then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        return
    end
    if not NS.bagFrame or not NS.bagFrame:IsShown() then
        bindingHandler:Execute([[self:ClearBindings()]])
        bindingsActive = false
        return
    end

    local hasCursorItem = CursorHasItem and CursorHasItem()
    local focusedBtn = NS.slotButtons and NS.slotButtons[NS.cursorIndex]
    local aTargetBtn = "ForeverPadBagActX"
    local aTargetMouse = "LeftButton"

    if not hasCursorItem and focusedBtn and focusedBtn:IsShown() and focusedBtn:GetName() then
        aTargetBtn = focusedBtn:GetName()
        aTargetMouse = "RightButton"
    end

    bindingHandler:SetAttribute("a_btn", aTargetBtn)
    bindingHandler:SetAttribute("a_mouse", aTargetMouse)

    bindingHandler:Execute([[
        self:ClearBindings()
        self:SetBindingClick(true, "PADDUP", "ForeverPadBagNavUp", "LeftButton")
        self:SetBindingClick(true, "PADDDOWN", "ForeverPadBagNavDown", "LeftButton")
        self:SetBindingClick(true, "PADDLEFT", "ForeverPadBagNavLeft", "LeftButton")
        self:SetBindingClick(true, "PADDRIGHT", "ForeverPadBagNavRight", "LeftButton")

        local aBtn = self:GetAttribute("a_btn")
        local aMouse = self:GetAttribute("a_mouse") or "RightButton"
        if aBtn then
            self:SetBindingClick(true, "PAD1", aBtn, aMouse)
        end
        self:SetBindingClick(true, "PAD2", "ForeverPadBagActB", "LeftButton")
        self:SetBindingClick(true, "PAD3", "ForeverPadBagActX", "LeftButton")
        self:SetBindingClick(true, "PAD4", "ForeverPadBagActY", "LeftButton")
        self:SetBindingClick(true, "PADLSHOULDER", "ForeverPadBagActLB", "LeftButton")
        self:SetBindingClick(true, "PADRSHOULDER", "ForeverPadBagActRB", "LeftButton")
        self:SetBindingClick(true, "PADLTRIGGER", "ForeverPadBagActLT", "LeftButton")
        self:SetBindingClick(true, "PADLSTICK", "ForeverPadBagActL3", "LeftButton")
    ]])
    bindingsActive = true
end

local function ClearGamepadBindings()
    if not bindingHandler then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        return
    end
    bindingHandler:Execute([[self:ClearBindings()]])
    bindingsActive = false
end

local function FindIndexByKey(key)
    if not key or not NS.displayEntries then
        return nil
    end
    for i = 1, #NS.displayEntries do
        if NS.displayEntries[i].key == key then
            return i
        end
    end
    return nil
end

local function FindFirstItemIndex()
    if not NS.displayEntries then
        return 1
    end
    for i = 1, #NS.displayEntries do
        if NS.displayEntries[i].hasItem then
            return i
        end
    end
    return 1
end

local function FindInitialCursorIndex()
    local total = NS.displayEntries and #NS.displayEntries or 0
    if total == 0 then
        return 0
    end

    local mode = (NS.db and NS.db.cursorStartMode) or "memory"
    if mode == "new_item" and NS.latestNewKey then
        local idx = FindIndexByKey(NS.latestNewKey)
        if idx then
            return idx
        end
    end
    if mode == "memory" and NS.db and NS.db.lastCursorKey then
        local idx = FindIndexByKey(NS.db.lastCursorKey)
        if idx then
            return idx
        end
    end
    return FindFirstItemIndex()
end

function NS.SetCursorIndex(index, fromMouse)
    local total = NS.displayEntries and #NS.displayEntries or 0
    if total == 0 then
        NS.cursorIndex = 0
        if NS.UpdateCursorVisual then
            NS.UpdateCursorVisual(nil)
        end
        ApplyGamepadBindings()
        return
    end

    if index < 1 then
        index = 1
    elseif index > total then
        index = total
    end
    NS.cursorIndex = index

    local entry = NS.displayEntries[index]
    if entry and entry.key and NS.db then
        NS.db.lastCursorKey = entry.key
    end

    if NS.UpdateCursorVisual then
        NS.UpdateCursorVisual(index)
    end
    if not fromMouse or bindingsActive then
        ApplyGamepadBindings()
    end
end

function NS.MoveCursor(dir)
    local total = NS.displayEntries and #NS.displayEntries or 0
    if total == 0 then
        return
    end

    local cols = math.max(6, math.min(14, (NS.db and NS.db.columns) or 10))
    local wrap = NS.db and NS.db.wrapNavigation ~= false
    local idx = NS.cursorIndex
    if idx < 1 or idx > total then
        idx = 1
    end

    local row = math.floor((idx - 1) / cols)
    local col = (idx - 1) % cols
    local rowStart = row * cols + 1
    local rowEnd = math.min(total, rowStart + cols - 1)

    if dir == "LEFT" then
        if idx > rowStart then
            idx = idx - 1
        elseif wrap then
            idx = rowEnd
        end
    elseif dir == "RIGHT" then
        if idx < rowEnd then
            idx = idx + 1
        elseif wrap then
            idx = rowStart
        end
    elseif dir == "UP" then
        if idx - cols >= 1 then
            idx = idx - cols
        elseif wrap then
            local lastRow = math.floor((total - 1) / cols)
            local candidate = lastRow * cols + col + 1
            if candidate > total then
                candidate = math.max(1, (lastRow - 1) * cols + col + 1)
            end
            idx = candidate
        end
    elseif dir == "DOWN" then
        if idx + cols <= total then
            idx = idx + cols
        elseif wrap then
            idx = math.min(total, col + 1)
        end
    end

    NS.SetCursorIndex(idx, false)
end

function NS.SyncCursorAfterRefresh(isOpening)
    local total = NS.displayEntries and #NS.displayEntries or 0
    if total == 0 then
        NS.cursorIndex = 0
        if NS.UpdateCursorVisual then
            NS.UpdateCursorVisual(nil)
        end
        if NS.bagFrame and NS.bagFrame:IsShown() then
            ApplyGamepadBindings()
        end
        return
    end

    local targetIdx
    if isOpening then
        targetIdx = FindInitialCursorIndex()
    else
        if NS.cursorIndex >= 1 and NS.cursorIndex <= total then
            targetIdx = NS.cursorIndex
        else
            targetIdx = FindInitialCursorIndex()
        end
    end
    NS.SetCursorIndex(targetIdx, false)
end

function NS.ResetCursorForCategory()
    local total = NS.displayEntries and #NS.displayEntries or 0
    if total == 0 then
        NS.SetCursorIndex(0, false)
    else
        NS.SetCursorIndex(FindFirstItemIndex(), false)
    end
end

function NS.OnBagFrameShown()
    ApplyGamepadBindings()
end

function NS.OnBagFrameHidden()
    ClearGamepadBindings()
end

function NS.OnCursorChanged()
    if NS.bagFrame and NS.bagFrame:IsShown() then
        if NS.UpdatePromptBar then
            NS.UpdatePromptBar()
        end
        ApplyGamepadBindings()
    end
end

function NS.OnEnterCombat()
    bindingsActive = false
    if NS.bagFrame and NS.bagFrame:IsShown() and NS.UpdatePromptBar then
        NS.UpdatePromptBar()
    end
end

function NS.OnLeaveCombat()
    if NS.bagFrame and NS.bagFrame:IsShown() then
        ApplyGamepadBindings()
        if NS.UpdatePromptBar then
            NS.UpdatePromptBar()
        end
    else
        ClearGamepadBindings()
    end
end

function NS.InitGamepadNav()
    if bindingHandler then
        return
    end

    -- Navigation proxy buttons
    CreateActionProxy("ForeverPadBagNavUp", function() NS.MoveCursor("UP") end)
    CreateActionProxy("ForeverPadBagNavDown", function() NS.MoveCursor("DOWN") end)
    CreateActionProxy("ForeverPadBagNavLeft", function() NS.MoveCursor("LEFT") end)
    CreateActionProxy("ForeverPadBagNavRight", function() NS.MoveCursor("RIGHT") end)

    -- Face & shoulder action proxy buttons
    CreateActionProxy("ForeverPadBagActB", function()
        if CursorHasItem and CursorHasItem() and ClearCursor then
            pcall(ClearCursor)
            NS.OnCursorChanged()
        else
            NS.CloseBagFrame()
        end
    end)

    CreateActionProxy("ForeverPadBagActX", function()
        local entry = GetFocusedEntry()
        if entry then
            NS.PickupSlotItem(entry.bag, entry.slot)
            NS.OnCursorChanged()
        end
    end)

    CreateActionProxy("ForeverPadBagActY", function()
        NS.SortBags()
    end)

    CreateActionProxy("ForeverPadBagActLB", function()
        NS.SetCategoryIndex((NS.currentCategoryIndex or 1) - 1)
    end)

    CreateActionProxy("ForeverPadBagActRB", function()
        NS.SetCategoryIndex((NS.currentCategoryIndex or 1) + 1)
    end)

    CreateActionProxy("ForeverPadBagActLT", function()
        if NS.isMerchantOpen then
            NS.SellAllJunk()
        else
            NS.SetCursorIndex(FindFirstItemIndex(), false)
        end
    end)

    CreateActionProxy("ForeverPadBagActL3", function()
        NS.ToggleBagDrawer()
    end)

    -- Secure handler ensures all GamePad bindings are cleared atomically upon entering combat
    bindingHandler = CreateFrame("Frame", "ForeverPadBagBindingHandler", UIParent, "SecureHandlerStateTemplate")
    bindingHandler:SetAttribute("_onstate-combat", [[
        if newstate == "on" then
            self:ClearBindings()
        end
    ]])
    RegisterStateDriver(bindingHandler, "combat", "[combat] on; off")
end
