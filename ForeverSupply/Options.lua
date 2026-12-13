local _, NS = ...

-- Zero-dependency configuration dialog (see .agents/skills/wow-forever-config-dialog)
local FRAME_NAME = "ForeverSupplyConfigFrame"
local FRAME_W, FRAME_H = 700, 700
local ROW_H = 28

local frame
local W = {}              -- widget registry
local rows = {}           -- pooled slot-list rows
local groups = {}
local checkboxes = {}
local sliders = {}
local loading = false     -- suppress callbacks while syncing widgets from db
local armedDeleteId, editingId

---------------------------------------------------------------------------
-- Widget factories
---------------------------------------------------------------------------
local function CreateButton(parent, text, width, height, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, height or 24)
    b:SetText(text)
    if onClick then
        b:SetScript("OnClick", onClick)
    end
    return b
end

local function CreateCheckbox(parent, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    text:SetText(label)
    cb.label = text
    cb:SetScript("OnClick", function(self)
        if not loading and onClick then
            onClick(self:GetChecked() and true or false, self)
        end
    end)
    return cb
end

local function CreateSlider(parent, label, minVal, maxVal, step, width, fmt, onValueChanged)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 38)

    local title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    title:SetText(label)

    local valueText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valueText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
    valueText:SetText(fmt(minVal))

    local slider = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    slider:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -16)
    slider:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -16)
    slider:SetHeight(16)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    slider:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")

    slider:SetScript("OnValueChanged", function(self, val)
        local rounded = math.floor(val / step + 0.5) * step
        valueText:SetText(fmt(rounded))
        if not self._updating and onValueChanged then
            onValueChanged(rounded)
        end
    end)

    function holder:SetValueSilent(val)
        slider._updating = true
        slider:SetValue(val)
        valueText:SetText(fmt(val))
        slider._updating = false
    end

    holder.slider = slider
    return holder
end

local function CreateSectionHeader(parent, titleText, yOffset)
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset)
    title:SetText("|cff44ddff" .. titleText .. "|r")

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset - 16)
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -18, yOffset - 16)
    line:SetHeight(1)
    line:SetColorTexture(0.28, 0.45, 0.58, 0.5)
    return title
end

local function CreateInput(parent, width, maxLetters)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(width, 22)
    e:SetAutoFocus(false)
    if maxLetters then
        e:SetMaxLetters(maxLetters)
    end
    e:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    return e
end

local function SetStatus(text, isError)
    if not W.status then
        return
    end
    if isError then
        W.status:SetText("|cffff6666" .. tostring(text or "") .. "|r")
    else
        W.status:SetText(tostring(text or ""))
    end
end

---------------------------------------------------------------------------
-- Editor helpers
---------------------------------------------------------------------------
-- Keep unsaved text in the inputs. Bag updates must never replace a draft.
local function ResizeGroup(group)
    group.child:SetHeight(math.max(1, group.count) * 28)
    group.add:SetEnabled(group.count < NS.MAX_ENTRIES)
end

local function AddField(group, value)
    local i = group.count + 1
    if i > NS.MAX_ENTRIES then return end
    local field = group.fields[i]
    if not field then
        local row = CreateFrame("Frame", nil, group.child)
        row:SetSize(292, 28)
        row:SetPoint("TOPLEFT", group.child, "TOPLEFT", 0, -(i - 1) * 28)
        local number = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        number:SetPoint("LEFT", row, "LEFT", 0, 0)
        number:SetText(tostring(i))
        field = CreateInput(row, 197)
        field:SetPoint("LEFT", row, "LEFT", 24, 0)
        field.row = row
        group.fields[i] = field
        field:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
            if i < group.count then
                group.fields[i + 1]:SetFocus()
                group.scroll:SetVerticalScroll(math.max(0, i - 3) * 28)
            elseif group.kind == "item" then
                groups.spell.scroll:SetVerticalScroll(0)
                groups.spell.fields[1]:SetFocus()
            end
        end)
        local up = CreateButton(row, "↑", 25, 22, function()
            local prev = group.fields[i - 1]
            if not prev then return end
            local text = field:GetText()
            field:SetText(prev:GetText())
            prev:SetText(text)
            group.scroll:SetVerticalScroll(math.max(0, i - 5) * 28)
        end)
        up:SetPoint("LEFT", field, "RIGHT", 7, 0)
        up:SetShown(i > 1)
        local remove = CreateButton(row, "×", 25, 22, function()
            for j = i, group.count - 1 do
                group.fields[j]:SetText(group.fields[j + 1]:GetText())
            end
            local last = group.fields[group.count]
            last:ClearFocus()
            last:SetText("")
            if group.count > 1 then
                last.row:Hide()
                group.count = group.count - 1
                ResizeGroup(group)
            end
        end)
        remove:SetPoint("LEFT", up, "RIGHT", 3, 0)
    end
    group.count = i
    field.row:Show()
    field:SetText(value or "")
    ResizeGroup(group)
    return field
end

local function CreateGroup(parent, kind, label, x)
    local group = { kind = kind, label = label, fields = {}, count = 0 }
    groups[kind] = group
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -459)
    title:SetText(label .. "名称")
    group.add = CreateButton(parent, "+ 备选" .. label, 100, 23, function()
        local field = AddField(group)
        if field then
            group.scroll:UpdateScrollChildRect()
            group.scroll:SetVerticalScroll(math.max(0, group.count - 4) * 28)
            field:SetFocus()
        end
    end)
    group.add:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 196, -453)
    group.scroll = CreateFrame("ScrollFrame", "ForeverSupply" .. kind .. "Scroll", parent, "UIPanelScrollFrameTemplate")
    group.scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -480)
    group.scroll:SetSize(296, 112)
    group.child = CreateFrame("Frame", nil, group.scroll)
    group.child:SetSize(296, 28)
    group.scroll:SetScrollChild(group.child)
end

local function SetEditor(def)
    editingId = def and def.id
    W.editorHeader:SetText(def and ("编辑自定义栏位 · " .. def.name) or "新建自定义栏位")
    W.saveBtn:SetText(def and "保存修改" or "创建栏位")
    W.cancelBtn:SetShown(def ~= nil)
    W.nameInput:ClearFocus()
    W.nameInput:SetText(def and def.name or "")
    for _, group in pairs(groups) do
        for _, field in ipairs(group.fields) do
            field:ClearFocus()
            field.row:Hide()
        end
        group.count = 0
        group.scroll:SetVerticalScroll(0)
    end
    for _, entry in ipairs(def and def.entries or {}) do
        AddField(groups[entry.kind], entry.name or tostring(entry.id))
    end
    for _, kind in ipairs({ "item", "spell" }) do
        if groups[kind].count == 0 then AddField(groups[kind]) end
    end
end

local function ResetEditor()
    SetEditor(nil)
end

local function LoadEditor(id)
    local def = NS.GetCustomSlot(id)
    if def then SetEditor(def) end
end

local function SaveEditor()
    local entries, seen = {}, {}
    for _, group in ipairs({ groups.item, groups.spell }) do
        for i = 1, group.count do
            local text = group.fields[i]:GetText() or ""
            if text:find("%S") then
                local kind, id, name = NS.ParseEntryInput(text, group.kind)
                local prefix = group.label .. "第 " .. i .. " 行"
                if kind ~= group.kind then
                    return SetStatus(prefix .. "请填写对应的名称、ID 或链接", true)
                end
                local key = kind .. ":" .. tostring(id or name)
                if seen[key] then return SetStatus(prefix .. "重复了", true) end
                if #entries >= NS.MAX_ENTRIES then
                    return SetStatus("道具和技能合计最多 " .. NS.MAX_ENTRIES .. " 个", true)
                end
                if id and (id <= 0 or (kind == "item" and not NS.IsValidItemID(id))
                    or (kind == "spell" and not NS.IsValidSpellID(id))) then
                    return SetStatus(prefix .. "的 ID 无效", true)
                end
                seen[key] = true
                entries[#entries + 1] = { kind = kind, id = id, name = name }
            end
        end
    end
    local ok, msg
    if editingId then
        ok, msg = NS.UpdateCustomSlot(editingId, W.nameInput:GetText(), entries)
    else
        ok, msg = NS.AddCustomSlot(W.nameInput:GetText(), entries)
    end
    SetStatus(msg, not ok)
    if ok then ResetEditor() end
end

---------------------------------------------------------------------------
-- Slot list
---------------------------------------------------------------------------
local function GetRow(i)
    if rows[i] then
        return rows[i]
    end
    local row = CreateFrame("Frame", nil, W.scrollChild)
    row:SetSize(618, ROW_H - 2)
    row:SetPoint("TOPLEFT", W.scrollChild, "TOPLEFT", 0, -(i - 1) * ROW_H)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.name:SetWidth(170)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    local macroLabel = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    macroLabel:SetPoint("LEFT", row, "LEFT", 180, 0)
    macroLabel:SetText("宏")

    -- editable macro title: Enter saves (empty = default), losing focus reverts unsaved text
    row.macroBox = CreateInput(row, 150, 16)
    row.macroBox:SetPoint("LEFT", row, "LEFT", 202, 0)
    row.macroBox:SetScript("OnEnterPressed", function(self)
        local ok, msg = NS.RenameSlotMacro(row.index, self:GetText())
        if msg then
            SetStatus(msg, not ok)
        end
        self:ClearFocus()
        NS.RefreshConfigWindow()
    end)
    row.macroBox:SetScript("OnEditFocusLost", function()
        if not loading then
            NS.RefreshConfigWindow()
        end
    end)
    row.macroBox:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("角色宏标题（最多 16 个字符）", 1, 1, 1)
        GameTooltip:AddLine("回车保存，清空后回车恢复默认。已创建的宏会被同步改名。", 0.8, 0.8, 0.8, true)
        local button = NS.buttons[row.index]
        if button and button.status then
            GameTooltip:AddLine("当前动作: " .. button.status, 0.5, 0.8, 1, true)
        end
        GameTooltip:Show()
    end)
    row.macroBox:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    row.grab = CreateButton(row, "抓宏", 48, 22)
    row.grab:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.del = CreateButton(row, "删除", 44, 22)
    row.del:SetPoint("RIGHT", row.grab, "LEFT", -3, 0)
    row.down = CreateButton(row, "↓", 24, 22)
    row.down:SetPoint("RIGHT", row.del, "LEFT", -3, 0)
    row.up = CreateButton(row, "↑", 24, 22)
    row.up:SetPoint("RIGHT", row.down, "LEFT", -3, 0)
    row.edit = CreateButton(row, "编辑", 44, 22)
    row.edit:SetPoint("RIGHT", row.up, "LEFT", -3, 0)

    row.grab:SetScript("OnClick", function()
        NS.GrabSlotMacro(row.index)
    end)
    row.edit:SetScript("OnClick", function()
        if row.slotId then
            LoadEditor(row.slotId)
            SetStatus("正在编辑栏位 #" .. row.slotId)
        end
    end)
    row.up:SetScript("OnClick", function()
        if row.slotId then
            local ok, msg = NS.MoveCustomSlot(row.slotId, -1)
            if msg then SetStatus(msg, not ok) end
        end
    end)
    row.down:SetScript("OnClick", function()
        if row.slotId then
            local ok, msg = NS.MoveCustomSlot(row.slotId, 1)
            if msg then SetStatus(msg, not ok) end
        end
    end)
    row.del:SetScript("OnClick", function()
        if not row.slotId then
            return
        end
        local id = row.slotId
        if armedDeleteId == id then
            armedDeleteId = nil
            local ok, msg = NS.RemoveCustomSlot(id)
            SetStatus(msg, not ok)
            if ok and editingId == id then
                ResetEditor()
            end
        else
            armedDeleteId = id
            SetStatus("再次点击「确认?」删除该栏位（3 秒内有效）")
            if C_Timer and C_Timer.After then
                C_Timer.After(3, function()
                    if armedDeleteId == id then
                        armedDeleteId = nil
                        NS.RefreshConfigWindow()
                    end
                end)
            end
            NS.RefreshConfigWindow()
        end
    end)

    rows[i] = row
    return row
end

local function RefreshList()
    local configs = NS.slotConfigs or {}
    for i, cfg in ipairs(configs) do
        local row = GetRow(i)
        row.index = i
        row.slotId = cfg.custom and cfg.id or nil
        local tag = cfg.custom and "|cff66ccff[自定义]|r " or "|cffffcc66[预设]|r "
        row.name:SetText(i .. ". " .. tag .. (cfg.name or (cfg.useLabel .. "/" .. cfg.createLabel)))
        if not row.macroBox:HasFocus() then
            loading = true
            row.macroBox:SetText(cfg.macroName or "")
            loading = false
        end
        local isCustom = cfg.custom and true or false
        row.edit:SetShown(isCustom)
        row.up:SetShown(isCustom)
        row.down:SetShown(isCustom)
        row.del:SetShown(isCustom)
        row.del:SetText(armedDeleteId == row.slotId and "确认?" or "删除")
        row:Show()
    end
    for i = #configs + 1, #rows do
        rows[i]:Hide()
    end
    W.scrollChild:SetSize(618, math.max(#configs * ROW_H, 10))
    if #configs == 0 then
        W.emptyHint:Show()
    else
        W.emptyHint:Hide()
    end
end

---------------------------------------------------------------------------
-- Window build / refresh
---------------------------------------------------------------------------
local CHECKBOX_DEFS = {
    { key = "shown",             label = "显示悬浮栏",                 x = 20,  y = -66 },
    { key = "locked",            label = "锁定位置（取消勾选后可拖动）", x = 365, y = -66 },
    { key = "showCaption",       label = "显示栏位文字与数量",         x = 20,  y = -92 },
    { key = "autoMacro",         label = "同步角色宏（用于原生技能栏）", x = 365, y = -92 },
    { key = "usePreset",         label = "启用本职业预设栏位",         x = 20,  y = -118 },
    { key = "showMinimapButton", label = "显示小地图图标",             x = 365, y = -118 },
}

local function BuildWindow()
    local f = CreateFrame("Frame", FRAME_NAME, UIParent, "BackdropTemplate")
    f:SetSize(FRAME_W, FRAME_H)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 10)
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
        tile = true, tileSize = 32, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.06, 0.08, 0.11, 0.96)
    f:SetBackdropBorderColor(0.35, 0.55, 0.72, 0.95)
    f:Hide()
    if UISpecialFrames then
        table.insert(UISpecialFrames, FRAME_NAME)
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    title:SetText("ForeverSupply 智能补给 · 设置")

    local closeX = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeX:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)

    -- Section 1: display & behaviour
    CreateSectionHeader(f, "显示与行为", -40)
    for _, def in ipairs(CHECKBOX_DEFS) do
        local cb = CreateCheckbox(f, def.label, function(checked)
            local ok, note = NS.SetOption(def.key, checked)
            if not ok then
                SetStatus(note, true)
            elseif note then
                SetStatus(note)
            end
            NS.RefreshConfigWindow()
        end)
        cb:SetPoint("TOPLEFT", f, "TOPLEFT", def.x, def.y)
        checkboxes[def.key] = cb
    end
    if not NS.HAS_PRESETS then
        checkboxes.usePreset:Disable()
        checkboxes.usePreset.label:SetText("启用本职业预设栏位（本职业无预设）")
    end

    local function applySlider(key, value)
        local ok, note = NS.SetOption(key, value)
        if not ok then
            SetStatus(note, true)
        elseif note then
            SetStatus(note)
        end
    end
    sliders.scale = CreateSlider(f, "整体缩放", 50, 200, 5, 205,
        function(v) return v .. "%" end,
        function(v) applySlider("scale", v / 100) end)
    sliders.scale:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -152)
    sliders.iconSize = CreateSlider(f, "图标大小", 32, 80, 2, 205,
        function(v) return tostring(v) end,
        function(v) applySlider("iconSize", v) end)
    sliders.iconSize:SetPoint("TOPLEFT", f, "TOPLEFT", 245, -152)
    sliders.spacing = CreateSlider(f, "图标间距", 0, 30, 1, 205,
        function(v) return tostring(v) end,
        function(v) applySlider("spacing", v) end)
    sliders.spacing:SetPoint("TOPLEFT", f, "TOPLEFT", 470, -152)

    -- Section 2: slot list
    CreateSectionHeader(f, "栏位列表（预设 + 自定义，最多 " .. NS.MAX_SLOTS .. " 个；序号即按键设置里的「补给栏位 N」）", -200)
    local listBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    listBox:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -226)
    listBox:SetSize(660, 156)
    listBox:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    listBox:SetBackdropColor(0.03, 0.04, 0.06, 0.85)
    listBox:SetBackdropBorderColor(0.25, 0.35, 0.45, 0.9)

    local scroll = CreateFrame("ScrollFrame", "ForeverSupplyConfigScroll", listBox, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", listBox, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 6)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(618, 100)
    scroll:SetScrollChild(child)
    W.scrollChild = child

    W.emptyHint = listBox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    W.emptyHint:SetPoint("CENTER", listBox, "CENTER", 0, 0)
    W.emptyHint:SetText("暂无栏位，请在下方创建自定义栏位")

    -- Section 3: custom slot editor
    W.editorHeader = CreateSectionHeader(f, "自定义栏位", -394)

    local nameLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -424)
    nameLabel:SetText("栏位名称")
    W.nameInput = CreateInput(f, 152, 24)
    W.nameInput:SetPoint("TOPLEFT", f, "TOPLEFT", 86, -419)
    W.nameInput:SetScript("OnEnterPressed", function()
        groups.item.scroll:SetVerticalScroll(0)
        groups.item.fields[1]:SetFocus()
    end)
    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", f, "TOPLEFT", 258, -424)
    hint:SetText("优先使用背包道具，用完后施放技能。两栏可只填一栏。")
    CreateGroup(f, "item", "道具", 20)
    CreateGroup(f, "spell", "技能", 358)

    local help = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    help:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -619)
    help:SetText("填完整名称、ID 或链接。↑ 提高优先级，× 移除。")

    W.saveBtn = CreateButton(f, "创建栏位", 120, 26, SaveEditor)
    W.saveBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 560, -612)
    W.cancelBtn = CreateButton(f, "取消编辑", 100, 26, function()
        ResetEditor()
        SetStatus("已取消编辑")
    end)
    W.cancelBtn:SetPoint("RIGHT", W.saveBtn, "LEFT", -8, 0)
    ResetEditor()

    W.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    W.status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 20)
    W.status:SetWidth(540)
    W.status:SetJustifyH("LEFT")
    W.status:SetText("就绪")

    local closeBtn = CreateButton(f, "关闭", 100, 26, function()
        f:Hide()
    end)
    closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 14)

    f:SetScript("OnShow", function(self)
        NS.RefreshConfigWindow()
    end)
    f:SetScript("OnHide", function(self)
        armedDeleteId = nil
    end)

    frame = f
    return f
end

function NS.RefreshConfigWindow(statusOverride)
    if not frame or not frame:IsShown() or not NS.db then
        return
    end
    loading = true
    for _, def in ipairs(CHECKBOX_DEFS) do
        local value = NS.db[def.key]
        if def.key == "showMinimapButton" or def.key == "shown" or def.key == "showCaption" then
            value = value ~= false
        end
        if def.key == "usePreset" and not NS.HAS_PRESETS then
            value = false
        end
        checkboxes[def.key]:SetChecked(value and true or false)
    end
    sliders.scale:SetValueSilent(math.floor((NS.db.scale or 1) * 100 + 0.5))
    sliders.iconSize:SetValueSilent(NS.db.iconSize or 48)
    sliders.spacing:SetValueSilent(NS.db.spacing or 12)
    loading = false

    RefreshList()
    if statusOverride then
        SetStatus(statusOverride)
    end
end

function NS.ToggleConfigWindow()
    if not NS.db then
        NS.InitDB()
    end
    if not frame then
        BuildWindow()
    end
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
    end
end

---------------------------------------------------------------------------
-- ESC -> Options -> AddOns shortcut
---------------------------------------------------------------------------
local function RegisterBlizzardOptionsShortcut()
    if not Settings or not Settings.RegisterCanvasLayoutCategory then
        return
    end
    local addonTitle = "ForeverSupply 智能补给"
    local panel = CreateFrame("Frame")
    panel.name = addonTitle

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(addonTitle)

    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    desc:SetWidth(520)
    desc:SetJustifyH("LEFT")
    desc:SetText("可自由配置补给栏位（物品 / 技能优先级列表），不限职业；支持角色宏、快捷键与小地图图标。")

    local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBtn:SetSize(180, 28)
    openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
    openBtn:SetText("打开配置窗口")
    openBtn:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then
            HideUIPanel(SettingsPanel)
        end
        NS.ToggleConfigWindow()
    end)

    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, addonTitle)
    if ok and category then
        pcall(Settings.RegisterAddOnCategory, category)
    end
end

local loginFrame = CreateFrame("Frame")
loginFrame:RegisterEvent("PLAYER_LOGIN")
loginFrame:SetScript("OnEvent", function()
    pcall(RegisterBlizzardOptionsShortcut)
end)
