local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local L = LibStub("AceLocale-3.0"):GetLocale(addon)

local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local InCombatLockdown = _G.InCombatLockdown
local GameTooltip = _G.GameTooltip
local ColorPickerFrame = _G.ColorPickerFrame
local Settings = _G.Settings
local SettingsPanel = _G.SettingsPanel
local HideUIPanel = _G.HideUIPanel
local ReloadUI = _G.ReloadUI

local configFrame = nil
local dropdownMenu = nil
local selectedKey = "__GENERAL__"
local selectedSubGroup = {}
local confirmPending = {}

local NAV_GROUPS = {
	{
		title = "语音与快捷交互",
		modules = {
			"Gamepad Voice Input",
			"Chat Copy",
			"URL Copy",
			"Mousewheel Scroll",
			"Link Hover",
		},
	},
	{
		title = "外观与窗口布局",
		modules = {
			"Borders/Background",
			"Chat Font",
			"Justify Text",
			"Disable Fading",
			"Tiny Chat",
			"Scrollback",
			"ChatTabs",
			"Disable Buttons",
			"All Edge resizing",
			"Edit Box Polish",
			"Server Positioning",
		},
	},
	{
		title = "频道与消息增强",
		modules = {
			"Channel Colors",
			"Channel Names",
			"Timestamps",
			"Player Name Polish",
			"Alt Linking",
			"Highlights",
			"Invite Links",
			"Sticky Channels",
			"Message Splitting",
		},
	},
	{
		title = "命令与聊天记录",
		modules = {
			"Tell Target (/tt)",
			"Group Say (/gr)",
			"Editbox History",
			"Automatic Whisper Windows",
			"Chat Autolog",
		},
	},
}

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------
local function getVersion()
	if C_AddOns and C_AddOns.GetAddOnMetadata then
		return C_AddOns.GetAddOnMetadata(addon, "Version") or "v1.3.0"
	end
	return "v1.3.0"
end

local function isInCombat()
	if InCombatLockdown then
		local ok, res = pcall(InCombatLockdown)
		if ok and res then return true end
	end
	return false
end

local function resolveOptValue(val, info)
	if type(val) == "function" then
		local ok, res = pcall(val, info)
		if ok then return res end
		return nil
	end
	return val
end

local function isOptionHidden(opt, info)
	if not opt then return true end
	if opt.guiHidden then return true end
	return resolveOptValue(opt.hidden, info) and true or false
end

local function isOptionDisabled(opt, info)
	if not opt then return false end
	return resolveOptValue(opt.disabled, info) and true or false
end

local function getModuleStatus(modKey, modObj)
	if Chatter:UsesNativeControl(modKey) then
		return "native", "|cffffbb33◆|r", "原生手柄保护暂停"
	elseif Chatter:IsMessageHookModuleSkipped(modKey) then
		return "msghook", "|cffffbb33◆|r", "消息改写保护暂停"
	elseif modObj and modObj:IsEnabled() then
		return "enabled", "|cff44ee66●|r", "已启用"
	else
		return "disabled", "|cff777777○|r", "已禁用"
	end
end

local function formatNumber(val, step)
	if type(val) ~= "number" then return "0" end
	if step and step < 1 then
		return string.format("%.2f", val):gsub("0+$", ""):gsub("%.$", "")
	end
	return tostring(math.floor(val + 0.5))
end

local function openColorPicker(r, g, b, a, hasAlpha, onChanged)
	if not ColorPickerFrame then return end
	r, g, b = r or 1, g or 1, b or 1
	a = hasAlpha and (a or 1) or 1
	local prevR, prevG, prevB, prevA = r, g, b, a

	if ColorPickerFrame.SetupColorPickerAndShow then
		local info = {
			r = r,
			g = g,
			b = b,
			opacity = hasAlpha and a or 1,
			hasOpacity = hasAlpha and true or false,
			swatchFunc = function()
				local nr, ng, nb = ColorPickerFrame:GetColorRGB()
				local na = hasAlpha and (ColorPickerFrame.GetColorAlpha and ColorPickerFrame:GetColorAlpha() or 1) or 1
				onChanged(nr, ng, nb, na)
			end,
			opacityFunc = function()
				local nr, ng, nb = ColorPickerFrame:GetColorRGB()
				local na = hasAlpha and (ColorPickerFrame.GetColorAlpha and ColorPickerFrame:GetColorAlpha() or 1) or 1
				onChanged(nr, ng, nb, na)
			end,
			cancelFunc = function()
				onChanged(prevR, prevG, prevB, prevA)
			end,
		}
		ColorPickerFrame:SetupColorPickerAndShow(info)
	else
		ColorPickerFrame.hasOpacity = hasAlpha and true or false
		ColorPickerFrame.opacity = hasAlpha and (1 - a) or 0
		ColorPickerFrame.previousValues = { prevR, prevG, prevB, prevA }
		ColorPickerFrame.func = function()
			local nr, ng, nb = ColorPickerFrame:GetColorRGB()
			local na = hasAlpha and (1 - (OpacitySliderFrame and OpacitySliderFrame:GetValue() or 0)) or 1
			onChanged(nr, ng, nb, na)
		end
		ColorPickerFrame.opacityFunc = ColorPickerFrame.func
		ColorPickerFrame.cancelFunc = function(prev)
			if prev then
				onChanged(prev[1], prev[2], prev[3], prev[4])
			end
		end
		ColorPickerFrame:SetColorRGB(r, g, b)
		ColorPickerFrame:Show()
	end
end

--------------------------------------------------------------------------------
-- Floating Lightweight Dropdown Menu (Zero UIDropDownMenuTemplate dependency)
--------------------------------------------------------------------------------
local dropdownRows = {}
local function hideDropdownMenu()
	if dropdownMenu and dropdownMenu:IsShown() then
		dropdownMenu:Hide()
	end
end

local function getOrCreateDropdownMenu()
	if dropdownMenu then return dropdownMenu end
	local m = CreateFrame("Frame", "ChatterConfigDropdownMenu", UIParent, "BackdropTemplate")
	m:SetFrameStrata("TOOLTIP")
	m:SetFrameLevel(90)
	m:SetClampedToScreen(true)
	m:EnableMouse(true)
	m:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	m:SetBackdropColor(0.05, 0.07, 0.11, 0.98)
	m:SetBackdropBorderColor(0.35, 0.58, 0.78, 0.95)
	m:Hide()

	local sf = CreateFrame("ScrollFrame", "ChatterConfigDropdownScroll", m, "UIPanelScrollFrameTemplate")
	sf:SetPoint("TOPLEFT", m, "TOPLEFT", 6, -6)
	sf:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", -26, 6)
	m.scrollFrame = sf

	local sc = CreateFrame("Frame", nil, sf)
	sc:SetSize(220, 100)
	sf:SetScrollChild(sc)
	m.scrollChild = sc

	dropdownMenu = m
	return m
end

local function showDropdownMenu(anchor, items, currentValue, onSelect)
	local m = getOrCreateDropdownMenu()
	if m:IsShown() and m.owner == anchor then
		m:Hide()
		return
	end
	m.owner = anchor

	local rowHeight = 22
	local maxVisible = 12
	local count = #items
	local visibleCount = math.min(maxVisible, math.max(1, count))
	local menuWidth = math.max(220, (anchor:GetWidth() or 220))
	local contentWidth = menuWidth - 34

	m:SetSize(menuWidth, visibleCount * rowHeight + 14)
	m.scrollChild:SetSize(contentWidth, math.max(rowHeight, count * rowHeight))
	m.scrollFrame:SetVerticalScroll(0)

	for i = 1, count do
		local item = items[i]
		local row = dropdownRows[i]
		if not row then
			row = CreateFrame("Button", nil, m.scrollChild)
			row:SetHeight(rowHeight)
			local hl = row:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(0.24, 0.52, 0.76, 0.35)
			local sel = row:CreateTexture(nil, "BACKGROUND")
			sel:SetAllPoints()
			sel:SetColorTexture(0.18, 0.42, 0.62, 0.45)
			row.selTex = sel
			local txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			txt:SetPoint("LEFT", row, "LEFT", 6, 0)
			txt:SetPoint("RIGHT", row, "RIGHT", -6, 0)
			txt:SetJustifyH("LEFT")
			txt:SetWordWrap(false)
			row.txt = txt
			dropdownRows[i] = row
		end
		row:SetWidth(contentWidth)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", m.scrollChild, "TOPLEFT", 0, -((i - 1) * rowHeight))
		row.txt:SetText(tostring(item.label or item.value))
		row.selTex:SetShown(item.value == currentValue)
		row:SetScript("OnClick", function()
			m:Hide()
			if onSelect then
				onSelect(item.value, item.label)
			end
		end)
		row:Show()
	end
	for i = count + 1, #dropdownRows do
		dropdownRows[i]:Hide()
	end

	m:ClearAllPoints()
	m:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
	m:Show()
end

--------------------------------------------------------------------------------
-- Widget Pool for Right Detail Pane (Zero Frame Leaks)
--------------------------------------------------------------------------------
local widgetPools = {
	header = {},
	text = {},
	banner = {},
	checkbox = {},
	slider = {},
	dropdown = {},
	input = {},
	color = {},
	button = {},
}
local poolCursor = {}

local function resetWidgetPools()
	for kind, list in pairs(widgetPools) do
		poolCursor[kind] = 0
		for _, w in ipairs(list) do
			w:Hide()
			w:ClearAllPoints()
		end
	end
	hideDropdownMenu()
end

local function acquireWidget(kind, parent, factory)
	local idx = (poolCursor[kind] or 0) + 1
	poolCursor[kind] = idx
	local w = widgetPools[kind][idx]
	if not w then
		w = factory(parent)
		widgetPools[kind][idx] = w
	end
	w:Show()
	return w
end

local function attachTooltip(frame, title, desc)
	if not desc or desc == "" then
		frame:SetScript("OnEnter", nil)
		frame:SetScript("OnLeave", nil)
		return
	end
	frame:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(title or "", 0.35, 0.85, 1)
		GameTooltip:AddLine(desc, 0.92, 0.92, 0.92, true)
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
end

local function makeHeader(parent)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetHeight(24)
	local title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -2)
	holder.title = title
	local line = holder:CreateTexture(nil, "ARTWORK")
	line:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -18)
	line:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -18)
	line:SetHeight(1)
	line:SetColorTexture(0.28, 0.45, 0.58, 0.55)
	return holder
end

local function makeText(parent)
	local holder = CreateFrame("Frame", nil, parent)
	local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
	fs:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(true)
	holder.fs = fs
	return holder
end

local function makeBanner(parent)
	local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	f:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 10,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	f:SetBackdropColor(0.24, 0.16, 0.04, 0.85)
	f:SetBackdropBorderColor(0.85, 0.62, 0.18, 0.9)
	local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -8)
	fs:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(true)
	f.fs = fs
	local btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	btn:SetSize(160, 22)
	btn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 8)
	f.btn = btn
	return f
end

local function makeCheckbox(parent)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetHeight(24)
	local cb = CreateFrame("CheckButton", nil, holder, "UICheckButtonTemplate")
	cb:SetSize(24, 24)
	cb:SetPoint("LEFT", holder, "LEFT", 0, 0)
	local label = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
	label:SetPoint("RIGHT", holder, "RIGHT", -4, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)
	holder.cb = cb
	holder.label = label
	return holder
end

local function makeSlider(parent)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetHeight(42)

	local title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
	holder.title = title

	local valueText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	valueText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
	holder.valueText = valueText

	local slider = CreateFrame("Slider", nil, holder, "BackdropTemplate")
	slider:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -17)
	slider:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -17)
	slider:SetHeight(16)
	slider:SetOrientation("HORIZONTAL")
	slider:SetObeyStepOnDrag(true)
	slider:SetBackdrop({
		bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
		edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
		tile = true, tileSize = 8, edgeSize = 8,
		insets = { left = 3, right = 3, top = 6, bottom = 6 },
	})
	slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
	holder.slider = slider
	return holder
end

local function makeDropdown(parent)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetHeight(42)

	local title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
	holder.title = title

	local btn = CreateFrame("Button", nil, holder, "BackdropTemplate")
	btn:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -16)
	btn:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -16)
	btn:SetHeight(24)
	btn:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 10,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	btn:SetBackdropColor(0.08, 0.11, 0.16, 0.95)
	btn:SetBackdropBorderColor(0.32, 0.48, 0.62, 0.9)

	local hl = btn:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(0.25, 0.5, 0.75, 0.22)

	local valTxt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	valTxt:SetPoint("LEFT", btn, "LEFT", 8, 0)
	valTxt:SetPoint("RIGHT", btn, "RIGHT", -24, 0)
	valTxt:SetJustifyH("LEFT")
	valTxt:SetWordWrap(false)
	btn.valTxt = valTxt

	local arrow = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	arrow:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
	arrow:SetText("▼")
	btn.arrow = arrow

	holder.btn = btn
	return holder
end

local function makeInput(parent)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetHeight(44)

	local title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
	holder.title = title

	local eb = CreateFrame("EditBox", nil, holder, "InputBoxTemplate")
	eb:SetAutoFocus(false)
	eb:SetHeight(22)
	eb:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -18)
	eb:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -66, -18)
	holder.eb = eb

	local applyBtn = CreateFrame("Button", nil, holder, "UIPanelButtonTemplate")
	applyBtn:SetSize(56, 22)
	applyBtn:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -18)
	applyBtn:SetText("确定")
	holder.applyBtn = applyBtn

	return holder
end

local function makeColor(parent)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetHeight(26)

	local swatch = CreateFrame("Button", nil, holder, "BackdropTemplate")
	swatch:SetSize(22, 22)
	swatch:SetPoint("LEFT", holder, "LEFT", 0, 0)
	swatch:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 8, edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	swatch:SetBackdropBorderColor(0.7, 0.7, 0.7, 1)
	local fill = swatch:CreateTexture(nil, "ARTWORK")
	fill:SetPoint("TOPLEFT", swatch, "TOPLEFT", 3, -3)
	fill:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", -3, 3)
	swatch.fill = fill

	local label = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("LEFT", swatch, "RIGHT", 8, 0)
	label:SetPoint("RIGHT", holder, "RIGHT", -4, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)

	holder.swatch = swatch
	holder.label = label
	return holder
end

local function makeButton(parent)
	local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	btn:SetHeight(24)
	return btn
end

--------------------------------------------------------------------------------
-- Detail Pane Layout Builder
--------------------------------------------------------------------------------
local CONTENT_WIDTH = 472

local function setFooterStatus(msg)
	if configFrame and configFrame.statusText then
		configFrame.statusText:SetText(msg or "")
	end
end

local function renderGeneralPage(parent)
	local y = -6

	local function addHeader(text)
		local h = acquireWidget("header", parent, makeHeader)
		h:SetWidth(CONTENT_WIDTH)
		h:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
		h.title:SetText("|cff44ddff" .. text .. "|r")
		y = y - 28
	end

	local function addText(text, colorR, colorG, colorB)
		local t = acquireWidget("text", parent, makeText)
		t:SetWidth(CONTENT_WIDTH)
		t:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
		t.fs:SetWidth(CONTENT_WIDTH)
		t.fs:SetTextColor(colorR or 0.85, colorG or 0.88, colorB or 0.92)
		t.fs:SetText(text)
		local h = math.max(18, (t.fs:GetStringHeight() or 16) + 6)
		t:SetHeight(h)
		y = y - h - 4
	end

	-- 1. Minimap Button
	addHeader("小地图快捷按钮")

	local cbMini = acquireWidget("checkbox", parent, makeCheckbox)
	cbMini:SetWidth(260)
	cbMini:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	cbMini.label:SetText("显示小地图快捷按钮")
	cbMini.cb:SetChecked(Chatter.db.profile.showMinimapButton ~= false)
	cbMini.cb:SetEnabled(true)
	cbMini.cb:SetScript("OnClick", function(self)
		local checked = self:GetChecked() and true or false
		Chatter.db.profile.showMinimapButton = checked
		if Chatter.UpdateMinimapButtonVisibility then
			Chatter:UpdateMinimapButtonVisibility()
		end
		setFooterStatus(checked and "|cff44ee66已显示小地图按钮|r" or "|cffffcc44已隐藏小地图按钮（可输入 /chatter minimap 恢复）|r")
	end)

	local resetMiniBtn = acquireWidget("button", parent, makeButton)
	resetMiniBtn:SetWidth(150)
	resetMiniBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", 280, y)
	resetMiniBtn:SetText("重置小地图按钮位置")
	resetMiniBtn:SetEnabled(true)
	resetMiniBtn:SetScript("OnClick", function()
		Chatter.db.profile.minimapAngle = 200
		Chatter.db.profile.showMinimapButton = true
		if Chatter.UpdateMinimapButtonVisibility then
			Chatter:UpdateMinimapButtonVisibility()
		end
		Chatter:RefreshConfigWindow("|cff44ee66已将小地图按钮重置到左下角默认位置|r")
	end)
	y = y - 30

	addText("左键点击：打开/关闭 Chatter 配置窗口   |   右键点击：打开/关闭手柄语音输入栏\nShift + 右键：输出污染与模式自检   |   左键拖动：沿小地图边缘调整角度", 0.68, 0.78, 0.88)
	y = y - 6

	-- 2. Forever 16001 Compatibility Modes
	addHeader("WoW: Forever 16001 兼容性与零污染模式")
	addText("在 Forever 手柄模式下，Chatter 会自动暂停会修改原生聊天框或 AddMessage 钩子的模块，以保证 LB/RB 翻页与焦点完全不卡死。调整以下模式后需 /reload 生效。", 0.82, 0.86, 0.90)

	local modeItems = {
		{ value = "auto", label = "自动检测（推荐）" },
		{ value = "on",   label = "强制开启保护" },
		{ value = "off",  label = "强制关闭保护（启用全部原版模块）" },
	}
	local modeLabels = {
		auto = "自动检测（推荐）",
		on = "强制开启保护",
		off = "强制关闭保护（启用全部原版模块）",
	}

	local ddNative = acquireWidget("dropdown", parent, makeDropdown)
	ddNative:SetWidth(226)
	ddNative:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	ddNative.title:SetText("原生手柄控件保护（当前：" .. (Chatter.nativeChat and "|cff44ee66开启|r" or "|cffaaaaaa关闭|r") .. "）")
	local curNative = Chatter.db.profile.nativeGamepadChat or "auto"
	ddNative.btn.valTxt:SetText(modeLabels[curNative] or curNative)
	ddNative.btn:SetEnabled(true)
	ddNative.btn:SetScript("OnClick", function(self)
		showDropdownMenu(self, modeItems, curNative, function(val)
			Chatter.db.profile.nativeGamepadChat = val
			Chatter:RefreshConfigWindow("|cffffcc44原生手柄控件保护已设为「" .. (modeLabels[val] or val) .. "」，请重载界面生效|r")
		end)
	end)

	local hookItems = {
		{ value = "auto", label = "自动检测（推荐）" },
		{ value = "on",   label = "强制开启消息改写（时间戳/频道缩写/小号）" },
		{ value = "off",  label = "强制关闭消息改写（零污染优先）" },
	}
	local hookLabels = {
		auto = "自动检测（推荐）",
		on = "强制开启消息改写（时间戳/频道缩写/小号）",
		off = "强制关闭消息改写（零污染优先）",
	}

	local ddHook = acquireWidget("dropdown", parent, makeDropdown)
	ddHook:SetWidth(232)
	ddHook:SetPoint("TOPLEFT", parent, "TOPLEFT", 240, y)
	ddHook.title:SetText("消息改写钩子（当前：" .. (Chatter.allowMessageHooks and "|cff44ee66开启|r" or "|cffaaaaaa关闭|r") .. "）")
	local curHook = Chatter.db.profile.nativeMessageHooks or "auto"
	ddHook.btn.valTxt:SetText(hookLabels[curHook] or curHook)
	ddHook.btn:SetEnabled(true)
	ddHook.btn:SetScript("OnClick", function(self)
		showDropdownMenu(self, hookItems, curHook, function(val)
			Chatter.db.profile.nativeMessageHooks = val
			Chatter:RefreshConfigWindow("|cffffcc44消息改写钩子已设为「" .. (hookLabels[val] or val) .. "」，请重载界面生效|r")
		end)
	end)
	y = y - 50

	local reloadBtn = acquireWidget("button", parent, makeButton)
	reloadBtn:SetWidth(150)
	reloadBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	reloadBtn:SetText("重载界面 (/reload)")
	reloadBtn:SetEnabled(true)
	reloadBtn:SetScript("OnClick", function()
		if isInCombat() then
			setFooterStatus("|cffff5555战斗中无法重载界面，请脱战后重试|r")
			return
		end
		if ReloadUI then ReloadUI() end
	end)

	local statusBtn = acquireWidget("button", parent, makeButton)
	statusBtn:SetWidth(150)
	statusBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", 160, y)
	statusBtn:SetText("输出污染与状态自检")
	statusBtn:SetEnabled(true)
	statusBtn:SetScript("OnClick", function()
		Chatter:PrintDockStatus()
		local gv = Chatter:GetModule("Gamepad Voice Input", true)
		if gv and gv.PrintVoiceStatus then gv:PrintVoiceStatus() end
		setFooterStatus("|cff44ee66已将诊断结果输出到聊天窗口|r")
	end)

	local voiceBtn = acquireWidget("button", parent, makeButton)
	voiceBtn:SetWidth(152)
	voiceBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", 320, y)
	voiceBtn:SetText("打开手柄语音输入栏")
	voiceBtn:SetEnabled(true)
	voiceBtn:SetScript("OnClick", function()
		local gv = Chatter:GetModule("Gamepad Voice Input", true)
		if gv and gv.IsEnabled and gv:IsEnabled() and gv.OpenVoiceBar then
			gv:OpenVoiceBar(nil, false)
			setFooterStatus("|cff44ee66已尝试打开手柄语音输入栏|r")
		else
			setFooterStatus("|cffffcc44手柄语音输入模块未启用|r")
		end
	end)
	y = y - 34

	-- 3. Profile Management
	addHeader("配置文件管理 (Profiles)")
	local currentProfile = Chatter.db:GetCurrentProfile()
	local profilesList = {}
	local rawProfiles = Chatter.db:GetProfiles()
	table.sort(rawProfiles)
	for _, pname in ipairs(rawProfiles) do
		table.insert(profilesList, { value = pname, label = pname })
	end

	local ddProf = acquireWidget("dropdown", parent, makeDropdown)
	ddProf:SetWidth(226)
	ddProf:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	ddProf.title:SetText("切换已有配置文件")
	ddProf.btn.valTxt:SetText(currentProfile or "Default")
	ddProf.btn:SetEnabled(true)
	ddProf.btn:SetScript("OnClick", function(self)
		showDropdownMenu(self, profilesList, currentProfile, function(val)
			Chatter.db:SetProfile(val)
			Chatter:RefreshConfigWindow("|cff44ee66已切换到配置文件：" .. val .. "|r")
		end)
	end)

	local newProf = acquireWidget("input", parent, makeInput)
	newProf:SetWidth(232)
	newProf:SetPoint("TOPLEFT", parent, "TOPLEFT", 240, y)
	newProf.title:SetText("新建或切换配置文件")
	newProf.eb:SetText("")
	local function applyNewProfile()
		local name = newProf.eb:GetText()
		if name then name = name:match("^%s*(.-)%s*$") end
		if name and name ~= "" then
			Chatter.db:SetProfile(name)
			newProf.eb:ClearFocus()
			Chatter:RefreshConfigWindow("|cff44ee66已创建并切换配置文件：" .. name .. "|r")
		end
	end
	newProf.eb:SetScript("OnEnterPressed", applyNewProfile)
	newProf.eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	newProf.applyBtn:SetScript("OnClick", applyNewProfile)
	y = y - 52

	local resetProfBtn = acquireWidget("button", parent, makeButton)
	resetProfBtn:SetWidth(180)
	resetProfBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	resetProfBtn:SetText(confirmPending["__RESET_PROFILE__"] and "|cffff5555再次点击确认重置|r" or "重置当前配置文件")
	resetProfBtn:SetEnabled(true)
	resetProfBtn:SetScript("OnClick", function()
		if not confirmPending["__RESET_PROFILE__"] then
			confirmPending["__RESET_PROFILE__"] = true
			Chatter:RefreshConfigWindow("|cffffcc44警告：再次点击按钮将重置当前配置「" .. (currentProfile or "Default") .. "」为默认值|r")
			return
		end
		confirmPending["__RESET_PROFILE__"] = nil
		Chatter.db:ResetProfile()
		Chatter:RefreshConfigWindow("|cff44ee66已重置当前配置文件为默认值|r")
	end)
	y = y - 34

	return math.abs(y) + 12
end

--------------------------------------------------------------------------------
-- Generic AceConfig Option Table Renderer
--------------------------------------------------------------------------------
local function collectSortedEntries(argsTable, infoBase)
	local list = {}
	if type(argsTable) ~= "table" then return list end
	for key, opt in pairs(argsTable) do
		if type(opt) == "table" and opt.type then
			local info = { key }
			if not isOptionHidden(opt, info) then
				local ord = resolveOptValue(opt.order, info)
				if type(ord) ~= "number" then ord = 100 end
				local name = resolveOptValue(opt.name, info) or key
				table.insert(list, {
					key = key,
					opt = opt,
					order = ord,
					name = tostring(name),
					info = info,
				})
			end
		end
	end
	table.sort(list, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.name < b.name
	end)
	return list
end

local function buildSelectItems(values)
	local items = {}
	if type(values) ~= "table" then return items end
	for k, v in pairs(values) do
		table.insert(items, { value = k, label = tostring(v) })
	end
	table.sort(items, function(a, b)
		return a.label < b.label
	end)
	return items
end

local function renderOptionList(parent, argsTable, modKey, startY, depth)
	local y = startY
	local entries = collectSortedEntries(argsTable)

	-- Separate flat options vs nested child groups so multi-frame modules
	-- (ChatFont / ChatFrameBorders / Highlight / PlayerNames) stay tidy!
	local flatEntries = {}
	local groupEntries = {}
	for _, entry in ipairs(entries) do
		if entry.opt.type == "group" then
			table.insert(groupEntries, entry)
		else
			table.insert(flatEntries, entry)
		end
	end

	for _, entry in ipairs(flatEntries) do
		local opt = entry.opt
		local info = entry.info
		local otype = opt.type
		local name = resolveOptValue(opt.name, info) or entry.key
		local desc = resolveOptValue(opt.desc, info)
		local disabled = isOptionDisabled(opt, info)

		if otype == "header" then
			local h = acquireWidget("header", parent, makeHeader)
			h:SetWidth(CONTENT_WIDTH)
			h:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
			h.title:SetText("|cff44ddff" .. tostring(name) .. "|r")
			y = y - 28

		elseif otype == "description" then
			local t = acquireWidget("text", parent, makeText)
			t:SetWidth(CONTENT_WIDTH)
			t:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
			t.fs:SetWidth(CONTENT_WIDTH)
			t.fs:SetTextColor(0.84, 0.88, 0.92)
			t.fs:SetText(tostring(name))
			local h = math.max(18, (t.fs:GetStringHeight() or 16) + 6)
			t:SetHeight(h)
			y = y - h - 4

		elseif otype == "toggle" then
			local cbHolder = acquireWidget("checkbox", parent, makeCheckbox)
			cbHolder:SetWidth(CONTENT_WIDTH)
			cbHolder:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
			cbHolder.label:SetText(tostring(name))
			cbHolder.label:SetTextColor(disabled and 0.5 or 0.95, disabled and 0.5 or 0.95, disabled and 0.5 or 0.95)
			local curVal = false
			if opt.get then
				local ok, v = pcall(opt.get, info)
				if ok then curVal = v and true or false end
			end
			cbHolder.cb:SetChecked(curVal)
			cbHolder.cb:SetEnabled(not disabled)
			cbHolder.cb:SetScript("OnClick", function(self)
				local checked = self:GetChecked() and true or false
				if opt.set then
					local ok, err = pcall(opt.set, info, checked)
					if not ok then
						setFooterStatus("|cffff5555设置失败: " .. tostring(err) .. "|r")
						return
					end
				end
				Chatter:RefreshConfigWindow("|cff44ee66已更新：" .. tostring(name) .. "|r")
			end)
			attachTooltip(cbHolder.cb, name, desc)
			y = y - 26

		elseif otype == "range" then
			local slHolder = acquireWidget("slider", parent, makeSlider)
			slHolder:SetWidth(CONTENT_WIDTH)
			slHolder:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
			local minV = opt.min or 0
			local maxV = opt.max or 100
			local stepV = opt.step or 1
			local curV = minV
			if opt.get then
				local ok, v = pcall(opt.get, info)
				if ok and type(v) == "number" then curV = v end
			end
			if curV < minV then curV = minV end
			if curV > maxV then curV = maxV end

			slHolder.title:SetText(tostring(name))
			slHolder.title:SetTextColor(disabled and 0.5 or 1.0, disabled and 0.5 or 0.82, disabled and 0.5 or 0.0)
			slHolder.slider._updating = true
			slHolder.slider:SetMinMaxValues(minV, maxV)
			slHolder.slider:SetValueStep(stepV)
			slHolder.slider:SetValue(curV)
			slHolder.slider:SetEnabled(not disabled)
			slHolder.valueText:SetText(formatNumber(curV, stepV))
			slHolder.slider._updating = false

			slHolder.slider:SetScript("OnValueChanged", function(self, val)
				if stepV and stepV > 0 then
					val = math.floor((val / stepV) + 0.5) * stepV
				end
				slHolder.valueText:SetText(formatNumber(val, stepV))
				if not self._updating and opt.set then
					local ok, err = pcall(opt.set, info, val)
					if ok then
						setFooterStatus("|cff44ee66已更新 " .. tostring(name) .. " = " .. formatNumber(val, stepV) .. "|r")
					else
						setFooterStatus("|cffff5555设置失败: " .. tostring(err) .. "|r")
					end
				end
			end)
			attachTooltip(slHolder.slider, name, desc)
			y = y - 46

		elseif otype == "select" then
			local ddHolder = acquireWidget("dropdown", parent, makeDropdown)
			ddHolder:SetWidth(CONTENT_WIDTH)
			ddHolder:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
			ddHolder.title:SetText(tostring(name))
			ddHolder.title:SetTextColor(disabled and 0.5 or 1.0, disabled and 0.5 or 0.82, disabled and 0.5 or 0.0)

			local valuesTbl = resolveOptValue(opt.values, info) or {}
			local items = buildSelectItems(valuesTbl)
			local curVal = nil
			if opt.get then
				local ok, v = pcall(opt.get, info)
				if ok then curVal = v end
			end
			local curLabel = (curVal ~= nil and valuesTbl[curVal] ~= nil) and tostring(valuesTbl[curVal]) or (curVal ~= nil and tostring(curVal) or "（请选择）")
			ddHolder.btn.valTxt:SetText(curLabel)
			ddHolder.btn.valTxt:SetTextColor(disabled and 0.5 or 0.95, disabled and 0.5 or 0.95, disabled and 0.5 or 0.95)
			ddHolder.btn:SetEnabled(not disabled and #items > 0)
			ddHolder.btn:SetScript("OnClick", function(self)
				local freshValues = resolveOptValue(opt.values, info) or {}
				local freshItems = buildSelectItems(freshValues)
				showDropdownMenu(self, freshItems, curVal, function(val, lbl)
					if opt.set then
						local ok, err = pcall(opt.set, info, val)
						if not ok then
							setFooterStatus("|cffff5555设置失败: " .. tostring(err) .. "|r")
							return
						end
					end
					Chatter:RefreshConfigWindow("|cff44ee66已设置 " .. tostring(name) .. " = " .. tostring(lbl) .. "|r")
				end)
			end)
			attachTooltip(ddHolder.btn, name, desc)
			y = y - 46

		elseif otype == "input" then
			local inHolder = acquireWidget("input", parent, makeInput)
			inHolder:SetWidth(CONTENT_WIDTH)
			inHolder:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
			inHolder.title:SetText(tostring(name))
			inHolder.title:SetTextColor(disabled and 0.5 or 1.0, disabled and 0.5 or 0.82, disabled and 0.5 or 0.0)
			local curVal = ""
			if opt.get then
				local ok, v = pcall(opt.get, info)
				if ok and v ~= nil then curVal = tostring(v) end
			end
			inHolder.eb:SetText(curVal)
			inHolder.eb:SetEnabled(not disabled)
			inHolder.applyBtn:SetEnabled(not disabled)
			local function submitInput()
				if disabled then return end
				local txt = inHolder.eb:GetText() or ""
				if opt.set then
					local ok, err = pcall(opt.set, info, txt)
					if not ok then
						setFooterStatus("|cffff5555设置失败: " .. tostring(err) .. "|r")
						return
					end
				end
				inHolder.eb:ClearFocus()
				Chatter:RefreshConfigWindow("|cff44ee66已保存：" .. tostring(name) .. "|r")
			end
			inHolder.eb:SetScript("OnEnterPressed", submitInput)
			inHolder.eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
			inHolder.applyBtn:SetScript("OnClick", submitInput)
			attachTooltip(inHolder.eb, name, desc)
			y = y - 48

		elseif otype == "color" then
			local cHolder = acquireWidget("color", parent, makeColor)
			cHolder:SetWidth(CONTENT_WIDTH)
			cHolder:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
			local r, g, b, a = 1, 1, 1, 1
			if opt.get then
				local ok, cr, cg, cb, ca = pcall(opt.get, info)
				if ok and type(cr) == "number" then
					r, g, b, a = cr, cg or 1, cb or 1, ca or 1
				end
			end
			cHolder.swatch.fill:SetColorTexture(r, g, b, opt.hasAlpha and a or 1)
			cHolder.label:SetText(tostring(name))
			cHolder.label:SetTextColor(disabled and 0.5 or 0.95, disabled and 0.5 or 0.95, disabled and 0.5 or 0.95)
			cHolder.swatch:SetEnabled(not disabled)
			cHolder.swatch:SetScript("OnClick", function()
				if disabled then return end
				openColorPicker(r, g, b, a, opt.hasAlpha, function(nr, ng, nb, na)
					r, g, b, a = nr, ng, nb, na
					cHolder.swatch.fill:SetColorTexture(nr, ng, nb, opt.hasAlpha and na or 1)
					if opt.set then
						pcall(opt.set, info, nr, ng, nb, na)
					end
					setFooterStatus("|cff44ee66已更新颜色：" .. tostring(name) .. "|r")
				end)
			end)
			attachTooltip(cHolder.swatch, name, desc)
			y = y - 30

		elseif otype == "execute" then
			local confirmKey = modKey .. ":" .. entry.key
			local needsConfirm = opt.confirm ~= nil and opt.confirm ~= false
			local btn = acquireWidget("button", parent, makeButton)
			btn:SetWidth(220)
			btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
			if needsConfirm and confirmPending[confirmKey] then
				btn:SetText("|cffff5555再次点击确认：" .. tostring(name) .. "|r")
			else
				btn:SetText(tostring(name))
			end
			btn:SetEnabled(not disabled)
			btn:SetScript("OnClick", function()
				if disabled then return end
				if needsConfirm and not confirmPending[confirmKey] then
					confirmPending[confirmKey] = true
					local cMsg = resolveOptValue(opt.confirm, info)
					Chatter:RefreshConfigWindow("|cffffcc44" .. tostring(type(cMsg) == "string" and cMsg or "再次点击按钮以确认执行") .. "|r")
					return
				end
				confirmPending[confirmKey] = nil
				if opt.func then
					local ok, err = pcall(opt.func, info)
					if not ok then
						setFooterStatus("|cffff5555执行失败: " .. tostring(err) .. "|r")
						return
					end
				end
				Chatter:RefreshConfigWindow("|cff44ee66已执行：" .. tostring(name) .. "|r")
			end)
			attachTooltip(btn, name, desc)
			y = y - 30

		elseif otype == "multiselect" then
			local h = acquireWidget("header", parent, makeHeader)
			h:SetWidth(CONTENT_WIDTH)
			h:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
			h.title:SetText("|cff44ddff" .. tostring(name) .. "|r")
			y = y - 26

			local valuesTbl = resolveOptValue(opt.values, info) or {}
			local items = buildSelectItems(valuesTbl)
			local col = 0
			for _, item in ipairs(items) do
				local cbHolder = acquireWidget("checkbox", parent, makeCheckbox)
				cbHolder:SetWidth(228)
				cbHolder:SetPoint("TOPLEFT", parent, "TOPLEFT", col == 0 and 0 or 238, y)
				cbHolder.label:SetText(item.label)
				local curVal = false
				if opt.get then
					local ok, v = pcall(opt.get, info, item.value)
					if ok then curVal = v and true or false end
				end
				cbHolder.cb:SetChecked(curVal)
				cbHolder.cb:SetEnabled(not disabled)
				cbHolder.cb:SetScript("OnClick", function(self)
					local checked = self:GetChecked() and true or false
					if opt.set then
						pcall(opt.set, info, item.value, checked)
					end
					setFooterStatus("|cff44ee66已更新：" .. item.label .. "|r")
				end)
				if col == 0 then
					col = 1
				else
					col = 0
					y = y - 26
				end
			end
			if col == 1 then
				y = y - 26
			end
			y = y - 4
		end
	end

	-- Render nested child groups cleanly via a sub-group selector dropdown
	if #groupEntries > 0 then
		local subScopeKey = modKey .. "@d" .. tostring(depth or 0)
		local activeSubKey = selectedSubGroup[subScopeKey]
		local activeEntry = nil
		local subItems = {}
		for _, gEntry in ipairs(groupEntries) do
			table.insert(subItems, { value = gEntry.key, label = gEntry.name })
			if gEntry.key == activeSubKey then
				activeEntry = gEntry
			end
		end
		if not activeEntry then
			activeEntry = groupEntries[1]
			selectedSubGroup[subScopeKey] = activeEntry.key
		end

		if #groupEntries == 1 then
			local h = acquireWidget("header", parent, makeHeader)
			h:SetWidth(CONTENT_WIDTH)
			h:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
			h.title:SetText("|cff44ddff" .. activeEntry.name .. "|r")
			y = y - 28
		else
			local ddSub = acquireWidget("dropdown", parent, makeDropdown)
			ddSub:SetWidth(CONTENT_WIDTH)
			ddSub:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
			ddSub.title:SetText("子分类设置（共 " .. tostring(#groupEntries) .. " 项）")
			ddSub.btn.valTxt:SetText(activeEntry.name)
			ddSub.btn:SetEnabled(true)
			ddSub.btn:SetScript("OnClick", function(self)
				showDropdownMenu(self, subItems, activeEntry.key, function(val)
					selectedSubGroup[subScopeKey] = val
					Chatter:RefreshConfigWindow()
				end)
			end)
			y = y - 48
		end

		if activeEntry.opt.args then
			y = renderOptionList(parent, activeEntry.opt.args, modKey .. "/" .. activeEntry.key, y, (depth or 0) + 1)
		end
	end

	return y
end

local function renderModulePage(parent, modKey)
	local modObj = Chatter:GetModule(modKey, true)
	if not modObj then
		return 100
	end
	local y = -6

	local statusKind, _, statusText = getModuleStatus(modKey, modObj)
	local modTitle = modObj.modName or modKey

	local h = acquireWidget("header", parent, makeHeader)
	h:SetWidth(CONTENT_WIDTH)
	h:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	h.title:SetText("|cff44ddff" .. tostring(modTitle) .. "|r  |cff99aabb(" .. statusText .. ")|r")
	y = y - 28

	if modObj.Info then
		local ok, infoTxt = pcall(modObj.Info, modObj)
		if ok and type(infoTxt) == "string" and infoTxt ~= "" then
			local t = acquireWidget("text", parent, makeText)
			t:SetWidth(CONTENT_WIDTH)
			t:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
			t.fs:SetWidth(CONTENT_WIDTH)
			t.fs:SetTextColor(0.82, 0.86, 0.90)
			t.fs:SetText(infoTxt)
			local th = math.max(18, (t.fs:GetStringHeight() or 16) + 6)
			t:SetHeight(th)
			y = y - th - 6
		end
	end

	-- Forever protection notice banner
	if statusKind == "native" or statusKind == "msghook" then
		local b = acquireWidget("banner", parent, makeBanner)
		b:SetWidth(CONTENT_WIDTH)
		b:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
		b:SetBackdropColor(0.24, 0.16, 0.04, 0.85)
		b:SetBackdropBorderColor(0.85, 0.62, 0.18, 0.9)
		if statusKind == "native" then
			b.fs:SetText("|cffffcc44当前处于 Forever 原生手柄控件保护模式：|r此模块已自动暂停，防止污染原生聊天分页与 LB/RB 焦点切换。您仍可修改配置，或在「核心设置与总览」中切换保护模式后 /reload 生效。")
		else
			b.fs:SetText("|cffffcc44当前已暂停消息改写钩子（AddMessage）：|r为保证手柄模式零污染，此模块已自动暂停。您可在「核心设置与总览」中强制开启「消息改写钩子」并 /reload 启用。")
		end
		local bh = math.max(46, (b.fs:GetStringHeight() or 32) + 46)
		b:SetHeight(bh)
		b.btn:SetText("前往核心设置调整")
		b.btn:SetScript("OnClick", function()
			selectedKey = "__GENERAL__"
			Chatter:RefreshConfigWindow()
		end)
		y = y - bh - 10
	end

	-- Dedicated Gamepad Voice Input keybind cheat-sheet card
	if modKey == "Gamepad Voice Input" then
		local card = acquireWidget("banner", parent, makeBanner)
		card:SetWidth(CONTENT_WIDTH)
		card:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
		card:SetBackdropColor(0.06, 0.14, 0.22, 0.90)
		card:SetBackdropBorderColor(0.28, 0.62, 0.85, 0.92)
		card.fs:SetText(
			"|cff44ddff手柄操作速查卡（非战斗生效，进战斗自动原子释放按键）：|r\n"
			.. "• |cffffffff按住说话键（默认 R3）|r：弹出输入栏并离线录音，|cff44ee66松手自动纠错上屏|r\n"
			.. "• |cffffffffA (PAD1)|r：确认发送并收起   |   |cffffffffY (PAD4)|r：一键清空重说\n"
			.. "• |cffffffffLB / RB 或 X (PAD3)|r：切换发言频道   |   |cffffffff十字键 ↑/↓|r：密语对象/历史\n"
			.. "• |cffffffffB (PAD2)|r：放弃录音并关闭\n"
			.. "|cff99bbdd双端伴侣助手：Windows (.exe) / macOS (.app) 双击驻留托盘即可联动离线 SenseVoice 识别；未启动助手时也可单击呼出并配合系统语音（Win+H / Fn）输入。|r"
		)
		local ch = math.max(98, (card.fs:GetStringHeight() or 78) + 44)
		card:SetHeight(ch)
		card.btn:SetText("输出语音状态自检")
		card.btn:SetScript("OnClick", function()
			if modObj.PrintVoiceStatus then
				modObj:PrintVoiceStatus()
				setFooterStatus("|cff44ee66已将手柄语音状态与可用频道队列输出到聊天窗口|r")
			end
		end)
		y = y - ch - 10
	end

	-- Master Enable Toggle
	local cbEnable = acquireWidget("checkbox", parent, makeCheckbox)
	cbEnable:SetWidth(CONTENT_WIDTH)
	cbEnable:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	cbEnable.label:SetText(modObj.toggleLabel or (L["Enable "] .. tostring(modTitle)))
	cbEnable.label:SetTextColor(1, 1, 1)
	cbEnable.cb:SetChecked(Chatter.db.profile.modules[modKey] ~= false)
	cbEnable.cb:SetEnabled(true)
	cbEnable.cb:SetScript("OnClick", function(self)
		local checked = self:GetChecked() and true or false
		Chatter.db.profile.modules[modKey] = checked
		if statusKind == "native" or statusKind == "msghook" then
			Chatter:RefreshConfigWindow("|cffffcc44已保存开关状态（当前受 Forever 保护模式暂停，调整模式并 /reload 后生效）|r")
			return
		end
		if checked then
			Chatter:EnableModule(modKey)
			Chatter:RefreshConfigWindow("|cff44ee66已启用模块：" .. tostring(modTitle) .. "|r")
		else
			Chatter:DisableModule(modKey)
			Chatter:RefreshConfigWindow("|cffffcc44已禁用模块：" .. tostring(modTitle) .. "|r")
		end
	end)
	y = y - 30

	-- Module-specific options
	if modObj.GetOptions then
		local ok, rawOpts = pcall(modObj.GetOptions, modObj)
		if ok and type(rawOpts) == "table" then
			-- Filter out Chatter's auto-injected toggle/header/description keys
			local filtered = {}
			local hasAny = false
			for k, v in pairs(rawOpts) do
				if k ~= "toggle" and k ~= "header" and k ~= "description" and k ~= "settingsHeader" then
					filtered[k] = v
					hasAny = true
				end
			end
			if hasAny then
				local sh = acquireWidget("header", parent, makeHeader)
				sh:SetWidth(CONTENT_WIDTH)
				sh:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
				sh.title:SetText("|cff44ddff" .. (L["Settings"] or "详细设置") .. "|r")
				y = y - 28
				y = renderOptionList(parent, filtered, modKey, y, 0)
			end
		end
	else
		local t = acquireWidget("text", parent, makeText)
		t:SetWidth(CONTENT_WIDTH)
		t:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
		t.fs:SetWidth(CONTENT_WIDTH)
		t.fs:SetTextColor(0.62, 0.68, 0.75)
		t.fs:SetText("此模块为开关型功能，启用后即自动生效，无需额外参数配置。")
		t:SetHeight(24)
		y = y - 28
	end

	return math.abs(y) + 16
end

--------------------------------------------------------------------------------
-- Left Navigation List (Pooled)
--------------------------------------------------------------------------------
local navRows = {}
local navHeaders = {}

local function refreshNavigation()
	if not configFrame or not configFrame.navChild then return end
	local parent = configFrame.navChild
	local y = -4
	local rowIdx = 0
	local hdrIdx = 0
	local seen = {}

	local function addNavButton(key, dotStr, label)
		rowIdx = rowIdx + 1
		local btn = navRows[rowIdx]
		if not btn then
			btn = CreateFrame("Button", nil, parent)
			btn:SetSize(184, 22)
			local sel = btn:CreateTexture(nil, "BACKGROUND")
			sel:SetAllPoints()
			sel:SetColorTexture(0.18, 0.42, 0.62, 0.55)
			btn.sel = sel
			local hl = btn:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(0.24, 0.52, 0.76, 0.28)
			local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			txt:SetPoint("LEFT", btn, "LEFT", 6, 0)
			txt:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
			txt:SetJustifyH("LEFT")
			txt:SetWordWrap(false)
			btn.txt = txt
			navRows[rowIdx] = btn
		end
		btn:ClearAllPoints()
		btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
		btn.sel:SetShown(selectedKey == key)
		btn.txt:SetText((dotStr and (dotStr .. " ") or "") .. tostring(label))
		btn:SetScript("OnClick", function()
			selectedKey = key
			wipe(confirmPending)
			Chatter:RefreshConfigWindow()
		end)
		btn:Show()
		y = y - 23
	end

	local function addNavHeader(title)
		hdrIdx = hdrIdx + 1
		local fs = navHeaders[hdrIdx]
		if not fs then
			fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
			navHeaders[hdrIdx] = fs
		end
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, y - 4)
		fs:SetText("|cff44ddff" .. title .. "|r")
		fs:Show()
		y = y - 20
	end

	-- Pinned General Entry
	addNavButton("__GENERAL__", "|cff44ddff★|r", "核心设置与总览")
	y = y - 4

	local enabledCount, totalCount = 0, 0
	for _, group in ipairs(NAV_GROUPS) do
		local groupHasItems = false
		for _, modKey in ipairs(group.modules) do
			local modObj = Chatter:GetModule(modKey, true)
			if modObj then
				if not groupHasItems then
					addNavHeader(group.title)
					groupHasItems = true
				end
				seen[modKey] = true
				totalCount = totalCount + 1
				local kind, dot = getModuleStatus(modKey, modObj)
				if kind == "enabled" then enabledCount = enabledCount + 1 end
				addNavButton(modKey, dot, modObj.modName or modKey)
			end
		end
		if groupHasItems then
			y = y - 4
		end
	end

	-- Any remaining modules not explicitly categorized
	local extras = {}
	for modKey, modObj in Chatter:IterateModules() do
		if not seen[modKey] then
			table.insert(extras, { key = modKey, obj = modObj })
		end
	end
	table.sort(extras, function(a, b) return a.key < b.key end)
	if #extras > 0 then
		addNavHeader("其他模块")
		for _, e in ipairs(extras) do
			totalCount = totalCount + 1
			local kind, dot = getModuleStatus(e.key, e.obj)
			if kind == "enabled" then enabledCount = enabledCount + 1 end
			addNavButton(e.key, dot, e.obj.modName or e.key)
		end
	end

	for i = rowIdx + 1, #navRows do
		navRows[i]:Hide()
	end
	for i = hdrIdx + 1, #navHeaders do
		navHeaders[i]:Hide()
	end

	parent:SetHeight(math.max(100, math.abs(y) + 12))

	if configFrame.summaryText then
		configFrame.summaryText:SetText(string.format(
			"原生手柄保护: %s  |  消息改写钩子: %s  |  已启用 %d/%d 模块",
			Chatter.nativeChat and "|cff44ee66开启|r" or "|cffaaaaaa关闭|r",
			Chatter.allowMessageHooks and "|cff44ee66开启|r" or "|cffaaaaaa关闭|r",
			enabledCount, totalCount
		))
	end
end

--------------------------------------------------------------------------------
-- Main Window Construction & Public API
--------------------------------------------------------------------------------
local function createConfigWindow()
	if configFrame then return configFrame end

	local f = CreateFrame("Frame", "ChatterConfigFrame", UIParent, "BackdropTemplate")
	f:SetSize(760, 600)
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
		table.insert(UISpecialFrames, "ChatterConfigFrame")
	end

	-- Title & Version
	local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
	title:SetText("|cff44ddffChatter|r 独立配置中心  |cff8899aa" .. getVersion() .. "|r")

	local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)

	local summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	summary:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
	f.summaryText = summary

	local topLine = f:CreateTexture(nil, "ARTWORK")
	topLine:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -52)
	topLine:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -52)
	topLine:SetHeight(1)
	topLine:SetColorTexture(0.28, 0.45, 0.58, 0.65)

	-- Left Navigation Box
	local navBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
	navBox:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -60)
	navBox:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 48)
	navBox:SetWidth(218)
	navBox:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	navBox:SetBackdropColor(0.03, 0.04, 0.07, 0.85)
	navBox:SetBackdropBorderColor(0.25, 0.35, 0.45, 0.9)

	local navScroll = CreateFrame("ScrollFrame", "ChatterConfigNavScroll", navBox, "UIPanelScrollFrameTemplate")
	navScroll:SetPoint("TOPLEFT", navBox, "TOPLEFT", 6, -6)
	navScroll:SetPoint("BOTTOMRIGHT", navBox, "BOTTOMRIGHT", -26, 6)
	local navChild = CreateFrame("Frame", nil, navScroll)
	navChild:SetSize(184, 400)
	navScroll:SetScrollChild(navChild)
	f.navChild = navChild

	-- Right Detail Box
	local detailBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
	detailBox:SetPoint("TOPLEFT", navBox, "TOPRIGHT", 10, 0)
	detailBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 48)
	detailBox:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	detailBox:SetBackdropColor(0.04, 0.05, 0.08, 0.85)
	detailBox:SetBackdropBorderColor(0.25, 0.35, 0.45, 0.9)

	local detailScroll = CreateFrame("ScrollFrame", "ChatterConfigDetailScroll", detailBox, "UIPanelScrollFrameTemplate")
	detailScroll:SetPoint("TOPLEFT", detailBox, "TOPLEFT", 10, -8)
	detailScroll:SetPoint("BOTTOMRIGHT", detailBox, "BOTTOMRIGHT", -28, 8)
	local detailChild = CreateFrame("Frame", nil, detailScroll)
	detailChild:SetSize(CONTENT_WIDTH, 400)
	detailScroll:SetScrollChild(detailChild)
	f.detailScroll = detailScroll
	f.detailChild = detailChild

	-- Footer
	local statusText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	statusText:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 18)
	statusText:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -120, 18)
	statusText:SetJustifyH("LEFT")
	statusText:SetWordWrap(false)
	statusText:SetText("|cff88aacc提示：左侧选择模块即可实时调整配置，按 ESC 关闭窗口|r")
	f.statusText = statusText

	local footerClose = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	footerClose:SetSize(92, 26)
	footerClose:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 12)
	footerClose:SetText("关闭")
	footerClose:SetScript("OnClick", function() f:Hide() end)

	f:SetScript("OnShow", function()
		Chatter:RefreshConfigWindow()
	end)
	f:SetScript("OnHide", function()
		hideDropdownMenu()
		wipe(confirmPending)
	end)

	configFrame = f
	return f
end

function Chatter:RefreshConfigWindow(statusOverride)
	if not configFrame or not configFrame:IsShown() then return end
	refreshNavigation()
	resetWidgetPools()

	local height
	if selectedKey == "__GENERAL__" then
		height = renderGeneralPage(configFrame.detailChild)
	else
		height = renderModulePage(configFrame.detailChild, selectedKey)
	end
	configFrame.detailChild:SetHeight(math.max(100, height or 400))

	if statusOverride then
		setFooterStatus(statusOverride)
	end
end

function Chatter:ToggleConfigWindow(targetModule)
	local f = createConfigWindow()
	if targetModule then
		selectedKey = targetModule
		f:Show()
		self:RefreshConfigWindow()
		return
	end
	if f:IsShown() then
		f:Hide()
	else
		f:Show()
	end
end

--------------------------------------------------------------------------------
-- Blizzard ESC -> Options -> AddOns Lightweight Shortcut Canvas
--------------------------------------------------------------------------------
local blizShortcutRegistered = false
function Chatter:RegisterBlizzardOptionsShortcut()
	if blizShortcutRegistered then return end
	if not Settings or not Settings.RegisterCanvasLayoutCategory then return end
	blizShortcutRegistered = true

	local panel = CreateFrame("Frame")
	panel.name = "Chatter"

	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText("|cff44ddffChatter|r  |cff8899aa" .. getVersion() .. "|r")

	local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
	desc:SetWidth(540)
	desc:SetJustifyH("LEFT")
	desc:SetText("Chatter 已使用独立的宽屏配置窗口，不再嵌入游戏原生设置面板，以避免窄栏排版错位与交互冲突。\n\n您也可以随时点击小地图旁的 Chatter 按钮，或输入 /chatter 打开配置窗口。")

	local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	openBtn:SetSize(200, 28)
	openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -18)
	openBtn:SetText("打开 Chatter 独立配置窗口")
	openBtn:SetScript("OnClick", function()
		if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then
			HideUIPanel(SettingsPanel)
		end
		Chatter:ToggleConfigWindow()
	end)

	local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, "Chatter")
	if ok and category then
		pcall(Settings.RegisterAddOnCategory, category)
	end
end
