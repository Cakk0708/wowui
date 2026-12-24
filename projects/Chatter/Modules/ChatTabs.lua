local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local mod = Chatter:NewModule("ChatTabs", "AceHook-3.0", "AceEvent-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)

mod.modName = L["Chat Tabs"]
mod.toggleLabel = L["Chat Tabs"]

-- FCFDock_UpdateTabs runs before SetGamepadFocus. Keep the fade globals
-- and per-tab alpha fields it reads secure even when a pad connects later.
local nativeTabVisuals = Chatter.IsForever()
local font = GameFontNormalSmall

local defaults = {
	profile = {
		height = 29,
		tabFlash = true,
		alpha = 0,
	}
}

local function forEachTab(callback)
	local function visit(name)
		local chat, tab = _G[name], _G[name.."Tab"]
		if chat and tab then callback(chat, tab, name) end
	end
	for i = 1, NUM_CHAT_WINDOWS do visit("ChatFrame"..i) end
	for _, name in ipairs(mod.TempChatFrames) do visit(name) end
end

local options = {
	height = {
		order = 101,
		type = "range",
		max = 60,
		min = 16,
		name = L["Button Height"],
		desc = L["Button's height, and text offset from the frame"],
		step = 1,
		bigStep = 1,
		get = function() return mod.db.profile.height end,
		set = function(info, v)
			mod.db.profile.height = v
			forEachTab(function(_, tab) tab:SetHeight(v) end)
		end,
		disabled = function() return not mod:IsEnabled() end
	},
	hidetabs = {
		order = 102,
		type = "toggle",
		name = L["Hide Tabs"],
		desc = L["Hides chat frame tabs"],
		get = function() return mod.db.profile.chattabs end,
		set = function(info, v) mod.db.profile.chattabs = not mod.db.profile.chattabs; mod:ToggleTabShow() end,
		disabled = function() return not mod:IsEnabled() end
	},
	hideflash = {
		hidden = nativeTabVisuals,
		order = 103,
		type = "toggle",
		name = L["Enable Tab Flashing"],
		desc = L["Enables the Tab to flash when you miss a message"],
		get = function() return mod.db.profile.tabFlash end,
		set = function(info, v) mod.db.profile.tabFlash = not mod.db.profile.tabFlash; mod:DecorateTabs() end,
		disabled = function() return not mod:IsEnabled() end
	},
	tabalpha = {
		hidden = nativeTabVisuals,
		order = 104,
		type = "range",
		name = L["Tab Alpha"],
		min = 0,
		max = 1,
		step = 0.1,
		desc = L["Sets the alpha value for your chat tabs"],
		get = function() return mod.db.profile.alpha end,
		set = function(info, v)
			if nativeTabVisuals then return end
			mod.db.profile.alpha = v
			mod:DecorateTabs()
			FCFDock_UpdateTabs(GeneralDockManager, true)
		end,
		disabled = function() return not mod:IsEnabled() end
	}
}

function mod:OnInitialize()
	self.db = Chatter.db:RegisterNamespace(self:GetName(), defaults)
end

local function SetFontSizes()
	for i = 1, NUM_CHAT_WINDOWS do
		local tab = _G["ChatFrame"..i.."Tab"]
		mod:OnLeave(tab)
	end
	for index,name in ipairs(mod.TempChatFrames) do
		local tab = _G[name.."Tab"]
		mod:OnLeave(tab)
	end
end

-- Forever tabs may omit some or all of the legacy named textures.
local function setBackground(name, visible)
	for _, suffix in ipairs({"Left", "Middle", "Right"}) do
		local texture = _G[name.."Tab"..suffix]
		if texture then
			if visible then texture:Show() else texture:Hide() end
		end
	end
end

local function styleTab(chat, tab, name)
	tab:SetHeight(mod.db.profile.height)
	-- Preserve the native selection and focus indicators for controller navigation.
	if not nativeTabVisuals then
		setBackground(name, false)
		for _, side in ipairs({"left", "middle", "right"}) do
			local selected = tab[side.."SelectedTexture"]
			if selected then selected:SetAlpha(0) end
		end
		if tab.leftHighlightTexture then tab.leftHighlightTexture:SetTexture(nil) end
		if tab.rightHighlightTexture then tab.rightHighlightTexture:SetTexture(nil) end
		local glow = tab.middleHighlightTexture
		if glow then
			glow:SetTexture([[Interface\BUTTONS\CheckButtonGlow]])
			glow:SetWidth(76)
			glow:SetTexCoord(0, 0, 1, 0.5)
		end
	end
	tab:EnableMouseWheel(true)
	if not mod:IsHooked(tab, "OnMouseWheel") then
		mod:SecureHookScript(tab, "OnMouseWheel")
	end
	if not nativeTabVisuals then
		tab.noMouseAlpha = mod.db.profile.alpha
		tab:SetAlpha(tab.noMouseAlpha)
	end
	if mod.db.profile.chattabs then mod:HideTab(tab) end
end

function mod:Decorate(frame)
	local name = frame:GetName()
	local tab = name and _G[name.."Tab"]
	if not tab then return end
	styleTab(frame, tab, name)
	if not self.db.profile.chattabs then tab:Show() end
end

function mod:DecorateTabs()
	if nativeTabVisuals then return end
	CHAT_FRAME_FADE_OUT_TIME = 0.5
	CHAT_TAB_HIDE_DELAY = 0
	CHAT_FRAME_TAB_SELECTED_MOUSEOVER_ALPHA = 1
	CHAT_FRAME_TAB_SELECTED_NOMOUSE_ALPHA = mod.db.profile.alpha
	CHAT_FRAME_TAB_ALERTING_MOUSEOVER_ALPHA = 1
	if self.db.profile.tabFlash then
		CHAT_FRAME_TAB_ALERTING_NOMOUSE_ALPHA = 1
	else
		CHAT_FRAME_TAB_ALERTING_NOMOUSE_ALPHA = mod.db.profile.alpha
	end
	CHAT_FRAME_TAB_NORMAL_MOUSEOVER_ALPHA = 1
	CHAT_FRAME_TAB_NORMAL_NOMOUSE_ALPHA = mod.db.profile.alpha
	forEachTab(function(chat, tab)
		if not chat.dock then
			tab.mouseOverAlpha = 1
			tab.noMouseAlpha = mod.db.profile.alpha
			tab:SetAlpha(tab.noMouseAlpha)
		end
	end)
end

function mod:UndecorateTabs()
	if nativeTabVisuals then return end
	CHAT_FRAME_FADE_OUT_TIME = 2
	CHAT_TAB_HIDE_DELAY = 1
	CHAT_FRAME_TAB_SELECTED_MOUSEOVER_ALPHA = 1
	CHAT_FRAME_TAB_SELECTED_NOMOUSE_ALPHA = 0.4
	CHAT_FRAME_TAB_ALERTING_MOUSEOVER_ALPHA = 1
	CHAT_FRAME_TAB_ALERTING_NOMOUSE_ALPHA = 1
	CHAT_FRAME_TAB_NORMAL_MOUSEOVER_ALPHA = 0.6
	CHAT_FRAME_TAB_NORMAL_NOMOUSE_ALPHA = 0.2
	forEachTab(function(chat, tab)
		if not chat.dock then
			tab.mouseOverAlpha = 1
			tab.noMouseAlpha = 0.2
			tab:SetAlpha(tab.noMouseAlpha)
		end
	end)
end

function mod:OnEnable()
	self:DecorateTabs()
	forEachTab(styleTab)
end

function mod:OnDisable()
	self:UnhookAll()
	forEachTab(function(chat, tab, name)
		tab:SetHeight(32)
		tab:EnableMouseWheel(false)
		if not nativeTabVisuals then
			setBackground(name, true)
			tab.noMouseAlpha = 0.2
			tab:SetAlpha(0.2)
		end
		if self.db.profile.chattabs and (chat.isDocked or chat:IsVisible()) then
			tab:Show()
		end
	end)
	self:UndecorateTabs()
end

function mod:FCF_Close(f)
	_G[f:GetName() .. "Tab"]:Hide()
end

function mod:OnClick(f, button, ...)
	if button == "LeftButton" then
		SetFontSizes(f)
	end
end

function mod:ToggleTabShow()
	forEachTab(function(chat, tab)
		if self.db.profile.chattabs then
			self:HideTab(tab)
		elseif chat.isDocked or chat:IsVisible() then
			tab:Show()
		end
	end)
end

local function hideOnShow(tab)
	if mod.db.profile.chattabs then tab:Hide() end
end

function mod:HideTab(tab)
	if not self:IsHooked(tab, "OnShow") then
		self:SecureHookScript(tab, "OnShow", hideOnShow)
	end
	tab:Hide()
end

function mod:OnMouseWheel(frame, dir)
	local chat = _G["ChatFrame" .. frame:GetID()]
	if not chat.isDocked then return end

	local t
	for i = 1, #GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES do
		if GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES[i]:IsVisible() then
			t = i
			break
		end
	end

	if t == 1 and dir > 0 then
		t = #GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES
	elseif t == #GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES and dir < 0 then
		t = 1
	elseif t then
		t = t + (dir < 0 and 1 or -1)
	end
	if t then
		_G[GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES[t]:GetName() .. "Tab"]:Click()
	end
	--SetFontSizes()
end

function mod:OnEnter(frame)
	local f, s = font:GetFont()
	frame:SetFont(f, s + 2)
end

function mod:OnLeave(frame)
	local f, s = font:GetFont()
	if(_G["ChatFrame" .. frame:GetID()]:IsVisible()) then
		frame:SetFont(f, s + 2)
	else
		frame:SetFont(f, s - 1)
	end
end

function mod:GetOptions()
	return options
end
