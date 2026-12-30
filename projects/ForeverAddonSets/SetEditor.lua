local _, NS = ...

-- Standalone Set Content Editor (700x610 CJK-friendly dialog)
-- Allows building/editing any set or overlay pack without altering current enabled addons.

local editorFrame = nil
local editorState = {
    editingSetId = nil,      -- nil when creating a brand-new set
    mode = "profile",        -- "profile" or "pack"
    filterMode = "all",      -- "all" | "selected" | "enabled"
    searchText = "",
    selected = {},           -- [addonFolderName] = true
    collapsedParents = {},   -- [parentName] = true
    catalog = nil,
}

local rowPool = {}
local controls = {}

local function CreateActionButton(parent, text, width, height, onClick)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetSize(width, height or 24)
    btn:SetText(text)
    btn:SetScript("OnClick", function(self)
        if onClick then
            onClick(self)
        end
    end)
    return btn
end

local function BuildDisplayRows()
    local cat = editorState.catalog
    if not cat then
        return {}
    end

    local q = NS.AddonAPI.Trim(editorState.searchText or ""):lower()
    local fMode = editorState.filterMode

    local function matchesItem(entry)
        if fMode == "selected" and not editorState.selected[entry.name] then
            return false
        end
        if fMode == "enabled" and not entry.enabled then
            return false
        end
        if q ~= "" then
            if not entry.lowerTitle:find(q, 1, true) and not entry.lowerName:find(q, 1, true) then
                return false
            end
        end
        return true
    end

    -- Collect root addons (no installed parent)
    local roots = {}
    for i = 1, #cat.list do
        local entry = cat.list[i]
        if not entry.parentName then
            roots[#roots + 1] = entry
        end
    end
    table.sort(roots, function(a, b)
        if a.lowerTitle == b.lowerTitle then
            return a.lowerName < b.lowerName
        end
        return a.lowerTitle < b.lowerTitle
    end)

    local rows = {}
    local function appendNode(entry, depth)
        -- Sort children alphabetically
        local childEntries = {}
        for i = 1, #entry.children do
            local c = cat.byName[entry.children[i]]
            if c then
                childEntries[#childEntries + 1] = c
            end
        end
        table.sort(childEntries, function(a, b)
            return a.lowerTitle < b.lowerTitle
        end)

        -- Check if self or any descendant matches filter
        local selfMatch = matchesItem(entry)
        local matchedChildren = {}
        local function anyDescendantMatches(node)
            if matchesItem(node) then
                return true
            end
            for i = 1, #node.children do
                local c = cat.byName[node.children[i]]
                if c and anyDescendantMatches(c) then
                    return true
                end
            end
            return false
        end

        for i = 1, #childEntries do
            if anyDescendantMatches(childEntries[i]) then
                matchedChildren[#matchedChildren + 1] = childEntries[i]
            end
        end

        if not selfMatch and #matchedChildren == 0 then
            return
        end

        local hasChildren = #childEntries > 0
        local isCollapsed = hasChildren and editorState.collapsedParents[entry.name] and q == ""

        rows[#rows + 1] = {
            kind = "installed",
            entry = entry,
            name = entry.name,
            depth = depth,
            hasChildren = hasChildren,
            isCollapsed = isCollapsed,
            childCount = #childEntries,
        }

        if hasChildren and not isCollapsed then
            for i = 1, #matchedChildren do
                appendNode(matchedChildren[i], depth + 1)
            end
        end
    end

    for i = 1, #roots do
        appendNode(roots[i], 0)
    end

    -- Also show missing (uninstalled) addons currently present in editorState.selected
    local missingNames = {}
    for name, flag in pairs(editorState.selected) do
        if flag and not (cat.byName[name] or cat.byLower[name:lower()]) then
            if fMode ~= "enabled" then
                if q == "" or name:lower():find(q, 1, true) then
                    missingNames[#missingNames + 1] = name
                end
            end
        end
    end
    table.sort(missingNames)
    for i = 1, #missingNames do
        rows[#rows + 1] = {
            kind = "missing",
            name = missingNames[i],
            depth = 0,
        }
    end

    return rows
end

local function SetSubtreeSelected(parentName, state)
    local cat = editorState.catalog
    if not cat then
        return
    end
    local visited = {}
    local function apply(name)
        if visited[name] then
            return
        end
        visited[name] = true
        editorState.selected[name] = state and true or nil
        local entry = cat.byName[name]
        if entry and entry.children then
            for i = 1, #entry.children do
                apply(entry.children[i])
            end
        end
    end
    apply(parentName)
end

local function UpdateModeButtons()
    if not controls.modeProfileBtn or not controls.modePackBtn then
        return
    end
    if editorState.mode == "profile" then
        controls.modeProfileBtn:SetText("|cff44ff88● 完整方案|r")
        controls.modePackBtn:SetText("○ 叠加组合包")
    else
        controls.modeProfileBtn:SetText("○ 完整方案")
        controls.modePackBtn:SetText("|cff44ff88● 叠加组合包|r")
    end
end

local function UpdateFilterButtons()
    local map = {
        all = { btn = controls.filterAllBtn, text = "全部插件" },
        selected = { btn = controls.filterSelBtn, text = "仅已勾选" },
        enabled = { btn = controls.filterEnBtn, text = "当前已启用" },
    }
    for k, info in pairs(map) do
        if info.btn then
            if editorState.filterMode == k then
                info.btn:SetText("|cff44ddff[" .. info.text .. "]|r")
            else
                info.btn:SetText(info.text)
            end
        end
    end
end

local function GetOrCreateRow(index)
    if rowPool[index] then
        return rowPool[index]
    end
    local row = CreateFrame("Frame", nil, controls.scrollChild)
    row:SetSize(628, 26)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if index % 2 == 0 then
        bg:SetColorTexture(1, 1, 1, 0.035)
    else
        bg:SetColorTexture(1, 1, 1, 0.012)
    end
    row.bg = bg

    local collapseBtn = CreateFrame("Button", nil, row)
    collapseBtn:SetSize(18, 18)
    collapseBtn:SetPoint("LEFT", row, "LEFT", 6, 0)
    local collapseTxt = collapseBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    collapseTxt:SetPoint("CENTER")
    collapseBtn.txt = collapseTxt
    row.collapseBtn = collapseBtn

    local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb:SetPoint("LEFT", row, "LEFT", 26, 0)
    row.cb = cb

    local title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    title:SetWidth(330)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    row.title = title

    local badge = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    badge:SetPoint("RIGHT", row, "RIGHT", -84, 0)
    badge:SetWidth(140)
    badge:SetJustifyH("RIGHT")
    row.badge = badge

    local subBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    subBtn:SetSize(74, 20)
    subBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.subBtn = subBtn

    rowPool[index] = row
    return row
end

local function RefreshEditorList(statusOverride)
    if not editorFrame or not editorFrame:IsShown() then
        return
    end
    UpdateModeButtons()
    UpdateFilterButtons()

    local rows = BuildDisplayRows()
    local rowHeight = 26

    for i = 1, #rows do
        local item = rows[i]
        local row = GetOrCreateRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", controls.scrollChild, "TOPLEFT", 0, -(i - 1) * rowHeight)
        row:Show()

        local indent = item.depth * 18
        row.cb:ClearAllPoints()
        row.cb:SetPoint("LEFT", row, "LEFT", 26 + indent, 0)

        if item.kind == "installed" then
            local entry = item.entry
            if item.hasChildren then
                row.collapseBtn:Show()
                row.collapseBtn:ClearAllPoints()
                row.collapseBtn:SetPoint("LEFT", row, "LEFT", 6 + indent, 0)
                row.collapseBtn.txt:SetText(item.isCollapsed and "|cffffcc44+|r" or "|cffffcc44-|r")
                row.collapseBtn:SetScript("OnClick", function()
                    editorState.collapsedParents[entry.name] = not editorState.collapsedParents[entry.name]
                    RefreshEditorList()
                end)
            else
                row.collapseBtn:Hide()
            end

            local checked = editorState.selected[entry.name] and true or false
            row.cb:SetChecked(checked)
            row.cb:SetScript("OnClick", function(self)
                local isChecked = self:GetChecked() and true or false
                editorState.selected[entry.name] = isChecked or nil
                RefreshEditorList()
            end)

            local isProt, isCore = NS.Engine.IsProtected(NS.db, entry.name, editorState.catalog)
            local displayTitle = entry.cleanTitle
            if isCore then
                displayTitle = "|cff44ddff[核心锁]|r " .. displayTitle
            elseif isProt then
                displayTitle = "|cffffcc44[常驻]|r " .. displayTitle
            end
            row.title:SetText(displayTitle)
            row.title:SetWidth(math.max(160, 355 - indent))

            local tags = {}
            if entry.enabled then
                tags[#tags + 1] = "|cff44ff88已启用|r"
            else
                tags[#tags + 1] = "|cff888888未启用|r"
            end
            if entry.lod then
                tags[#tags + 1] = "|cff88ccff按需|r"
            end
            row.badge:SetText(table.concat(tags, " "))

            if item.hasChildren then
                row.subBtn:Show()
                row.subBtn:SetText(checked and "全取消含子" or "全选含子")
                row.subBtn:SetScript("OnClick", function()
                    SetSubtreeSelected(entry.name, not checked)
                    RefreshEditorList()
                end)
            else
                row.subBtn:Hide()
            end
        else
            row.collapseBtn:Hide()
            row.cb:SetChecked(true)
            row.cb:SetScript("OnClick", function(self)
                if not self:GetChecked() then
                    editorState.selected[item.name] = nil
                    RefreshEditorList()
                end
            end)
            row.title:SetText("|cffff7766[已缺失]|r " .. item.name)
            row.title:SetWidth(355)
            row.badge:SetText("|cffffaa44未安装|r")
            row.subBtn:Show()
            row.subBtn:SetText("移除")
            row.subBtn:SetScript("OnClick", function()
                editorState.selected[item.name] = nil
                RefreshEditorList("已移除缺失插件：" .. item.name)
            end)
        end
    end

    for i = #rows + 1, #rowPool do
        rowPool[i]:Hide()
    end

    controls.scrollChild:SetHeight(math.max(100, #rows * rowHeight + 8))

    local totalSelected = NS.Engine.CountMap(editorState.selected)
    local summary = string.format("已选择 %d 个插件 | 当前显示 %d 项", totalSelected, #rows)
    if statusOverride and statusOverride ~= "" then
        controls.statusText:SetText("|cff44ddff" .. statusOverride .. "|r  (" .. summary .. ")")
    else
        controls.statusText:SetText(summary)
    end
end

local function CreateEditorWindow()
    if editorFrame then
        return editorFrame
    end

    local f = CreateFrame("Frame", "ForeverAddonSetsEditorFrame", UIParent, "BackdropTemplate")
    f:SetSize(700, 610)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(30)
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
    f:SetBackdropColor(0.06, 0.08, 0.11, 0.97)
    f:SetBackdropBorderColor(0.35, 0.55, 0.72, 0.95)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "ForeverAddonSetsEditorFrame")
    end

    local headerTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    headerTitle:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -16)
    headerTitle:SetText("|cff44ddff插件方案内容编辑器|r")
    controls.headerTitle = headerTitle

    local closeTopBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeTopBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)

    local subDesc = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subDesc:SetPoint("TOPLEFT", headerTitle, "BOTTOMLEFT", 0, -6)
    subDesc:SetText("独立挑选本方案包含的插件，不会改动你当前已启用的游戏插件。")

    -- Row 1: Set Name & Mode
    local nameLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -68)
    nameLabel:SetText("方案名称：")

    local nameInput = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    nameInput:SetSize(240, 24)
    nameInput:SetPoint("LEFT", nameLabel, "RIGHT", 8, 0)
    nameInput:SetAutoFocus(false)
    nameInput:SetMaxLetters(40)
    nameInput:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    nameInput:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    controls.nameInput = nameInput

    local modeLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    modeLabel:SetPoint("LEFT", nameInput, "RIGHT", 18, 0)
    modeLabel:SetText("默认形态：")

    controls.modeProfileBtn = CreateActionButton(f, "完整方案", 122, 24, function()
        editorState.mode = "profile"
        RefreshEditorList("完整方案：主按钮为「切换」(独占替换)")
    end)
    controls.modeProfileBtn:SetPoint("LEFT", modeLabel, "RIGHT", 6, 0)

    controls.modePackBtn = CreateActionButton(f, "叠加组合包", 126, 24, function()
        editorState.mode = "pack"
        RefreshEditorList("叠加组合包：主按钮为「+叠加 / -禁用」")
    end)
    controls.modePackBtn:SetPoint("LEFT", controls.modeProfileBtn, "RIGHT", 6, 0)

    -- Divider
    local line1 = f:CreateTexture(nil, "ARTWORK")
    line1:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -100)
    line1:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -100)
    line1:SetHeight(1)
    line1:SetColorTexture(0.28, 0.45, 0.58, 0.5)

    -- Row 2: Search & Filter buttons
    local searchInput = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    searchInput:SetSize(260, 24)
    searchInput:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -112)
    searchInput:SetAutoFocus(false)

    local placeholder = searchInput:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    placeholder:SetPoint("LEFT", searchInput, "LEFT", 6, 0)
    placeholder:SetText("搜索插件名称或目录名...")

    searchInput:SetScript("OnTextChanged", function(self)
        local txt = self:GetText() or ""
        placeholder:SetShown(txt == "")
        editorState.searchText = txt
        RefreshEditorList()
    end)
    searchInput:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    searchInput:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    controls.searchInput = searchInput
    controls.searchPlaceholder = placeholder

    controls.filterAllBtn = CreateActionButton(f, "全部插件", 118, 24, function()
        editorState.filterMode = "all"
        RefreshEditorList()
    end)
    controls.filterAllBtn:SetPoint("LEFT", searchInput, "RIGHT", 14, 0)

    controls.filterSelBtn = CreateActionButton(f, "仅已勾选", 118, 24, function()
        editorState.filterMode = "selected"
        RefreshEditorList()
    end)
    controls.filterSelBtn:SetPoint("LEFT", controls.filterAllBtn, "RIGHT", 8, 0)

    controls.filterEnBtn = CreateActionButton(f, "当前已启用", 126, 24, function()
        editorState.filterMode = "enabled"
        RefreshEditorList()
    end)
    controls.filterEnBtn:SetPoint("LEFT", controls.filterSelBtn, "RIGHT", 8, 0)

    -- Row 3: Quick Batch Helpers
    local importAllBtn = CreateActionButton(f, "导入当前已启用", 154, 24, function()
        editorState.selected = NS.Engine.CaptureEnabledMap(editorState.catalog, { excludeProtected = false })
        RefreshEditorList("已导入当前全部已启用插件")
    end)
    importAllBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -146)

    local importNoProtBtn = CreateActionButton(f, "导入(排除常驻保护)", 162, 24, function()
        editorState.selected = NS.Engine.CaptureEnabledMap(editorState.catalog, { excludeProtected = true, db = NS.db })
        RefreshEditorList("已导入当前启用插件（已排除常驻保护，适合做组合包）")
    end)
    importNoProtBtn:SetPoint("LEFT", importAllBtn, "RIGHT", 10, 0)

    local clearBtn = CreateActionButton(f, "清空全部勾选", 136, 24, function()
        editorState.selected = {}
        RefreshEditorList("已清空勾选")
    end)
    clearBtn:SetPoint("LEFT", importNoProtBtn, "RIGHT", 10, 0)

    local toggleCollapseBtn = CreateActionButton(f, "折叠 / 展开分组", 174, 24, function()
        local anyCollapsed = false
        for _, v in pairs(editorState.collapsedParents) do
            if v then
                anyCollapsed = true
                break
            end
        end
        editorState.collapsedParents = {}
        if not anyCollapsed and editorState.catalog then
            for i = 1, #editorState.catalog.list do
                local e = editorState.catalog.list[i]
                if #e.children > 0 then
                    editorState.collapsedParents[e.name] = true
                end
            end
        end
        RefreshEditorList()
    end)
    toggleCollapseBtn:SetPoint("LEFT", clearBtn, "RIGHT", 10, 0)

    -- Scrollable Addon Checklist Box
    local listBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    listBox:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -180)
    listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 66)
    listBox:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    listBox:SetBackdropColor(0.03, 0.04, 0.06, 0.88)
    listBox:SetBackdropBorderColor(0.25, 0.35, 0.45, 0.9)

    local scrollFrame = CreateFrame("ScrollFrame", "ForeverAddonSetsEditorScrollFrame", listBox, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", listBox, "TOPLEFT", 6, -6)
    scrollFrame:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 6)

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(628, 100)
    scrollFrame:SetScrollChild(scrollChild)
    controls.scrollFrame = scrollFrame
    controls.scrollChild = scrollChild

    -- Status line & Footer Buttons
    local statusText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 22, 42)
    statusText:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -22, 42)
    statusText:SetJustifyH("LEFT")
    controls.statusText = statusText

    local cancelBtn = CreateActionButton(f, "取消", 110, 26, function()
        f:Hide()
    end)
    cancelBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 12)

    local saveBtn = CreateActionButton(f, "保存方案", 140, 26, function()
        local name = NS.AddonAPI.Trim(controls.nameInput:GetText() or "")
        if name == "" then
            RefreshEditorList("请先填写方案名称！")
            controls.nameInput:SetFocus()
            return
        end
        if editorState.editingSetId then
            local ok, err = NS.Engine.UpdateSet(NS.db, editorState.editingSetId, {
                name = name,
                mode = editorState.mode,
                addons = editorState.selected,
            })
            if not ok then
                RefreshEditorList(err or "更新失败")
                return
            end
            f:Hide()
            NS.NotifyAllUI("已更新方案【" .. name .. "】")
        else
            local created, err = NS.Engine.CreateSet(NS.db, name, editorState.selected, editorState.mode)
            if not created then
                RefreshEditorList(err or "创建失败")
                return
            end
            f:Hide()
            NS.NotifyAllUI("已新建方案【" .. created.name .. "】")
        end
    end)
    saveBtn:SetPoint("RIGHT", cancelBtn, "LEFT", -10, 0)
    controls.saveBtn = saveBtn

    f:SetScript("OnShow", function()
        RefreshEditorList()
    end)

    editorFrame = f
    return f
end

function NS.OpenSetEditor(setId, opts)
    opts = opts or {}
    local f = CreateEditorWindow()

    local scopeChar = select(1, NS.AddonAPI.GetAddonListScope())
    editorState.catalog = NS.AddonAPI.BuildCatalog(scopeChar)
    editorState.filterMode = "all"
    editorState.searchText = ""
    editorState.collapsedParents = {}

    if setId then
        local setObj = NS.Engine.FindSetById(NS.db, setId)
        if not setObj then
            return
        end
        editorState.editingSetId = setObj.id
        editorState.mode = setObj.mode or "profile"
        editorState.selected = NS.Engine.CopyBoolMap(setObj.addons)
        controls.headerTitle:SetText("|cff44ddff编辑方案内容：|r" .. setObj.name)
        controls.nameInput:SetText(setObj.name)
        controls.saveBtn:SetText("保存修改")
    else
        editorState.editingSetId = nil
        editorState.mode = opts.mode or "profile"
        editorState.selected = opts.initialAddons and NS.Engine.CopyBoolMap(opts.initialAddons) or {}
        controls.headerTitle:SetText("|cff44ddff新建插件方案 / 组合包|r")
        controls.nameInput:SetText(opts.defaultName or "")
        controls.saveBtn:SetText("创建方案")
    end

    controls.searchInput:SetText("")
    controls.searchPlaceholder:Show()
    f:Show()
    f:Raise()
    RefreshEditorList()
end

function NS.RefreshSetEditor()
    if editorFrame and editorFrame:IsShown() then
        local scopeChar = select(1, NS.AddonAPI.GetAddonListScope())
        editorState.catalog = NS.AddonAPI.BuildCatalog(scopeChar)
        RefreshEditorList()
    end
end
