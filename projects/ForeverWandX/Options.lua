local _, NS = ...
local window
local refreshers = {}

local function Label(parent, x, y, text, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    label:SetPoint("TOPLEFT", x, -y)
    label:SetText(text)
    return label
end

local function Section(parent, y, text)
    Label(parent, 22, y, text, "GameFontNormal")
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 22, -y-21)
    line:SetSize(656, 1)
    line:SetColorTexture(0.94, 0.74, 0.35, 0.35)
end

local function Button(parent, x, y, width, text, click)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 26)
    b:SetPoint("TOPLEFT", x, -y)
    b:SetText(text)
    b:SetScript("OnClick", click)
    return b
end

local function Check(parent, x, y, key, text)
    local b = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    b:SetSize(24, 24)
    b:SetPoint("TOPLEFT", x, -y)
    Label(b, 29, 5, text)
    b:SetHitRectInsets(0, -250, 0, 0)
    b:SetScript("OnClick", function(self) NS.SetOption(key, self:GetChecked() and true or false) end)
    table.insert(refreshers, function() b:SetChecked(NS.db[key]) end)
    return b
end

local function Slider(parent, x, y, key, title, low, high, step, unit)
    local label = Label(parent, x, y, "")
    local s = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    s:SetPoint("TOPLEFT", x, -y-22)
    s:SetSize(305, 16)
    s:SetOrientation("HORIZONTAL")
    s:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border", edgeSize = 8,
        insets = {left=3, right=3, top=3, bottom=3},
    })
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(low, high)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    s:SetScript("OnValueChanged", function(self, v)
        if not self._updating then NS.SetOption(key, math.floor(v + 0.5)) end
    end)
    table.insert(refreshers, function()
        local value = NS.db[key]
        s._updating = true
        s:SetValue(value)
        s._updating = false
        local shown = unit == "秒" and string.format("%.2f", value / 100) or value
        label:SetText(title .. "    |cffffd780" .. shown .. unit .. "|r")
    end)
end

local function Choice(parent, x, y, key, title, choices)
    local b = Button(parent, x, y, 305, "", function()
        NS.SetOption(key, NS.db[key] % #choices + 1)
    end)
    table.insert(refreshers, function()
        b:SetText(title .. "    " .. (choices[NS.db[key]] or choices[1])[1] .. "   >")
    end)
end

StaticPopupDialogs.FOREVERWANDX_RESET = {
    text = "恢复当前角色的全部射击助手设置和小地图按钮位置？",
    button1 = YES, button2 = NO, timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function() NS.SetOption(nil) end,
}

function NS.ConfirmReset()
    StaticPopup_Show("FOREVERWANDX_RESET")
end

local function BuildPages()
    local pages, tabs = {}, {}
    local function Select(index)
        for i, page in ipairs(pages) do
            page:SetShown(i == index)
            tabs[i]:SetEnabled(i ~= index)
        end
    end
    for i, name in ipairs({"基础设置", "图标外观", "连射与冷却", "射击音效"}) do
        local page = CreateFrame("Frame", nil, window)
        page:SetPoint("TOPLEFT", 0, -88)
        page:SetSize(700, 168)
        pages[i] = page
        tabs[i] = Button(window, 22 + (i-1)*166, 45, 158, name, function() Select(i) end)
    end
    local base, icon, effect, sound = unpack(pages)
    Check(base, 22, 0, "enabled", "启用射击助手")
    Check(base, 365, 0, "showOverlay", "显示射击图标")
    Check(base, 22, 36, "allowPull", "允许脱战射击")
    Check(base, 365, 36, "showMinimapButton", "显示小地图按钮")
    Check(base, 22, 72, "loginHint", "登录时提示状态")
    Check(base, 365, 72, "debug", "输出调试日志")
    Label(base, 25, 124, "关闭脱战射击后，只有进入战斗才会接管 X 键。组合键仍使用原动作栏。", "GameFontDisable")

    Slider(icon, 25, 0, "scale", "图标大小", 80, 120, 1, "%")
    Slider(icon, 365, 0, "opacity", "图标透明度", 30, 100, 1, "%")
    Slider(icon, 25, 58, "offsetX", "水平偏移", -10, 10, 1, " px")
    Slider(icon, 365, 58, "offsetY", "垂直偏移", -10, 10, 1, " px")
    Check(icon, 22, 118, "backdrop", "显示深色圆形背景")

    Choice(effect, 25, 0, "glowMode", "连射效果", {{"呼吸"}, {"常亮"}, {"关闭"}})
    Choice(effect, 365, 0, "glowColor", "高亮颜色", NS.colors)
    Slider(effect, 25, 48, "glowStrength", "高亮强度", 10, 100, 5, "%")
    Slider(effect, 365, 48, "pulseTime", "呼吸单程时长", 20, 200, 5, "秒")
    Check(effect, 22, 110, "swipe", "冷却遮罩")
    Check(effect, 365, 110, "numbers", "冷却数字")
    Check(effect, 22, 138, "edge", "冷却边缘")
    Check(effect, 365, 138, "rangeWarning", "超出射程时图标变红")

    local toggle = Check(sound, 22, 0, "shootSound", "魔杖射击音效")
    toggle:SetEnabled(NS.CanMute())
    local state = Label(sound, 365, 5, "", "GameFontNormal")
    table.insert(refreshers, function() state:SetText(NS.SoundStatus()) end)
    Label(sound, 25, 42, "取消勾选可静音魔杖发射声。使用相同音效的其他玩家也会静音，命中声保持原样。")
    Label(sound, 25, 68, "请避免与其他静音插件同时管理这些声音。关闭助手会解除本插件设置的静音。", "GameFontDisable")
    Check(sound, 22, 114, "startCue", "开始连射提示音")
    Check(sound, 365, 114, "stopCue", "停止连射提示音")
    Select(1)
end

local function BuildPreview()
    Section(window, 265, "模拟预览")
    for i, text in ipairs({"待机", "冷却", "连射"}) do
        local x = 100 + 130 * (i-1)
        local f = CreateFrame("Frame", nil, window)
        f:SetSize(48, 48)
        local visual = NS.CreateVisual(f)
        Label(window, x-14, 378, text)
        table.insert(refreshers, function()
            local scale = NS.db.scale / 100
            f:SetScale(scale)
            f:ClearAllPoints()
            f:SetPoint("CENTER", window, "TOPLEFT", (x+NS.db.offsetX)/scale, (-330+NS.db.offsetY)/scale)
            visual:Apply()
            visual:SetGlow(i == 3)
            if i == 2 then visual.cooldown:SetCooldown(GetTime()-2, 5) end
        end)
        if i == 2 then
            window.cooldown = visual.cooldown
        end
    end
    Button(window, 460, 302, 200, "预览原生动作条 5 秒", function() NS.PreviewOverlay(5) end)
    Button(window, 460, 342, 200, "停止动作条预览", NS.StopPreview)
end

local function Diagnostics()
    local function Flag(value)
        return value and "|cff69dc99正常|r" or "|cffffad66未就绪|r"
    end
    window.checks:SetText("职业  " .. Flag(NS.IsAllowedClass()) .. "      手柄  " .. Flag(NS.IsGamePadEnabled())
        .. "      魔杖  " .. Flag(NS.HasWandEquipped()) .. "      射击  " .. Flag(NS.IsShootKnown())
        .. "      X 键  " .. Flag(_G[NS.TARGET_BUTTON_NAME]) .. "      绑定  " .. Flag(NS.driverRegistered))
    window.status:SetText(NS.Status())
end

function NS.RefreshConfigWindow()
    if not window or not window:IsShown() then return end
    for _, refresh in ipairs(refreshers) do refresh() end
    Diagnostics()
end

local function CreateWindow()
    window = CreateFrame("Frame", "ForeverWandXConfigFrame", UIParent, "BackdropTemplate")
    window:Hide()
    window:SetSize(700, 610)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
        insets = {left=3, right=3, top=3, bottom=3},
    })
    table.insert(UISpecialFrames, window:GetName())
    Label(window, 22, 16, "射击助手    ForeverWandX   v" .. NS.VERSION, "GameFontNormalLarge")
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -3)
    BuildPages()
    BuildPreview()
    Section(window, 418, "运行诊断")
    window.checks = Label(window, 25, 458, "")
    window.status = Label(window, 25, 496, "", "GameFontNormal")
    Label(window, 25, 565, "设置自动保存到当前角色", "GameFontDisable")
    Button(window, 410, 558, 132, "恢复全部默认", NS.ConfirmReset)
    Button(window, 550, 558, 128, "关闭", function() window:Hide() end)
    window:SetScript("OnShow", NS.RefreshConfigWindow)
    local elapsed, cycle = 0, 0
    window:SetScript("OnUpdate", function(self, dt)
        elapsed, cycle = elapsed + dt, cycle + dt
        if elapsed >= 0.5 then
            elapsed = 0
            Diagnostics()
        end
        if cycle >= 3 then
            cycle = 0
            self.cooldown:SetCooldown(GetTime()-2, 5)
        end
    end)
end

function NS.ToggleConfigWindow()
    if not window then CreateWindow() end
    window:SetShown(not window:IsShown())
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local panel = CreateFrame("Frame")
    panel:Hide()
    Button(panel, 20, 20, 200, "打开射击助手设置", function()
        if SettingsPanel then SettingsPanel:Hide() end
        if not window or not window:IsShown() then NS.ToggleConfigWindow() end
    end)
    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, "ForeverWandX")
    if ok and category then pcall(Settings.RegisterAddOnCategory, category) end
end)
