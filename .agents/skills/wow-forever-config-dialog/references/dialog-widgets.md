# Dialog Widgets & 700px Layout Reference (WoW: Forever 16001)

Reference implementations extracted from `ForeverMissingDebuff/Options.lua`, verified on WoW: Forever (`Interface: 16001`).

## 1. Main Dialog Frame Shell

```lua
local f = CreateFrame("Frame", "<AddonName>ConfigFrame", UIParent, "BackdropTemplate")
f:SetSize(700, 610)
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
    table.insert(UISpecialFrames, "<AddonName>ConfigFrame")
end
```

## 2. Reusable Widget Factories

### Checkbox
```lua
local function CreateCheckbox(parent, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    text:SetText(label)
    cb.label = text
    cb:SetScript("OnClick", function(self)
        if onClick then
            onClick(self:GetChecked() and true or false, self)
        end
    end)
    return cb
end
```

### Template-Independent Slider (12.x / 16001 Safe)
```lua
local function CreateSlider(parent, label, minVal, maxVal, step, width, onValueChanged)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 38)

    local title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    title:SetText(label)

    local valueText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valueText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
    valueText:SetText(tostring(minVal))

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
        local rounded = math.floor(val + 0.5)
        valueText:SetText(tostring(rounded))
        if not self._updating and onValueChanged then
            onValueChanged(rounded)
        end
    end)

    function holder:SetValueSilent(val)
        slider._updating = true
        slider:SetValue(val)
        valueText:SetText(tostring(math.floor(val + 0.5)))
        slider._updating = false
    end

    holder.slider = slider
    holder.valueText = valueText
    return holder
end
```

### Section Header & Divider
```lua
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
```

### Scrollable List Container & Pooled Rows
```lua
local listBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
listBox:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -350)
listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 66)
listBox:SetBackdrop({
    bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
listBox:SetBackdropColor(0.03, 0.04, 0.06, 0.85)
listBox:SetBackdropBorderColor(0.25, 0.35, 0.45, 0.9)

local scrollFrame = CreateFrame("ScrollFrame", "<AddonName>ScrollFrame", listBox, "UIPanelScrollFrameTemplate")
scrollFrame:SetPoint("TOPLEFT", listBox, "TOPLEFT", 6, -6)
scrollFrame:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 6)

local scrollChild = CreateFrame("Frame", nil, scrollFrame)
scrollChild:SetSize(628, 100)
scrollFrame:SetScrollChild(scrollChild)
```

## 3. Blizzard ESC -> Options -> AddOns Shortcut

```lua
local function RegisterBlizzardOptionsShortcut(addonTitle, description, onOpen)
    if not Settings or not Settings.RegisterCanvasLayoutCategory then
        return
    end
    local panel = CreateFrame("Frame")
    panel.name = addonTitle

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(addonTitle)

    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    desc:SetWidth(520)
    desc:SetJustifyH("LEFT")
    desc:SetText(description)

    local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBtn:SetSize(180, 28)
    openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
    openBtn:SetText("打开配置窗口")
    openBtn:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then
            HideUIPanel(SettingsPanel)
        end
        onOpen()
    end)

    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, addonTitle)
    if ok and category then
        pcall(Settings.RegisterAddOnCategory, category)
    end
end
```
