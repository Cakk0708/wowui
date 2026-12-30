local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local mod = Chatter:NewModule("Chat Copy", "AceHook-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)

mod.modName = L["Copy Chat"]
mod.toggleLabel = L["Copy Chat"]

local lines = {}
local table_concat = _G.table.concat
local CreateFrame = _G.CreateFrame
local GetSpellTexture = (C_Spell and C_Spell.GetSpellTexture) or _G.GetSpellTexture
local select = _G.select
local tinsert = _G.tinsert
local tostring = _G.tostring

local PaneBackdrop  = {
	bgFile = [[Interface\DialogFrame\UI-DialogBox-Background]],
	edgeFile = [[Interface\DialogFrame\UI-DialogBox-Border]],
	tile = true, tileSize = 16, edgeSize = 16,
	insets = { left = 3, right = 3, top = 5, bottom = 3 }
}

local InsetBackdrop  = {
	bgFile = [[Interface\DialogFrame\UI-DialogBox-Background]],
	edgeFile = [[Interface\Tooltips\UI-Tooltip-Border]],
	tile = true, tileSize = 16, edgeSize = 16,
	insets = { left = 3, right = 3, top = 5, bottom = 3 }
}

local tex = (GetSpellTexture and GetSpellTexture(586)) or [[Interface\Icons\INV_Letter_15]]
local buttons = {}
local buttonOwner = {}
local frameToButton = {}
local defaults = {
	profile = {
		copyIcon = false,
	}
}

local function syncCopyButton(frame)
	local btn = frameToButton[frame]
	if not btn then return end
	if mod:IsEnabled() and mod.db and mod.db.profile.copyIcon and frame:IsShown() then
		btn:Show()
	else
		btn:Hide()
	end
end

function mod:OnInitialize()
	self.db = Chatter.db:RegisterNamespace("CopyChat", defaults)
end

-- Keep the dialog out of the global window list until the first copy.
function mod:CreateCopyDialog()
	local frame = CreateFrame("Frame", "ChatterCopyFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate")
	tinsert(UISpecialFrames, "ChatterCopyFrame")
	frame:SetBackdrop(PaneBackdrop)
	frame:SetBackdropColor(0,0,0,1)
	frame:SetWidth(500)
	frame:SetHeight(400)
	frame:SetPoint("CENTER", UIParent, "CENTER")
	frame:Hide()
	frame:SetFrameStrata("DIALOG")
	self.frame = frame

	local scrollArea = CreateFrame("ScrollFrame", "ChatterCopyScroll", frame, "UIPanelScrollFrameTemplate")
	scrollArea:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -30)
	scrollArea:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, 8)

	local editBox = CreateFrame("EditBox", nil, frame)
	editBox:SetMultiLine(true)
	editBox:SetMaxLetters(99999)
	editBox:EnableMouse(true)
	editBox:SetAutoFocus(false)
	editBox:SetFontObject(ChatFontNormal)
	editBox:SetWidth(400)
	editBox:SetHeight(270)
	editBox:SetScript("OnEscapePressed", function() frame:Hide() end)
	self.editBox = editBox

	scrollArea:SetScrollChild(editBox)

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", frame, "TOPRIGHT")
end

local options
function mod:GetOptions()
	options = options or {
		guildNotes = {
			order=100,
			type = "toggle",
			name = L["Show copy icon"],
			desc = L["Toggle the copy icon on the chat frame."],
			get = function()
				return mod.db.profile.copyIcon
			end,
			set = function(info, v)
				mod.db.profile.copyIcon = v
				mod:HideCopyButton(v)
			end,
		},
	}
	return options
end

-- Parent copy buttons to UIParent so ChatFrame:GetChildren() stays clean for
-- Forever's GamePad FrameControlsManager.
function mod:Decorate(frame)
	if not frame then return end
	if not self.db.profile.copyIcon then return end
	self:MakeCopyButton(frame)
	if not self:IsHooked(frame, "OnShow") then
		self:SecureHookScript(frame, "OnShow", syncCopyButton)
	end
	if not self:IsHooked(frame, "OnHide") then
		self:SecureHookScript(frame, "OnHide", syncCopyButton)
	end
	syncCopyButton(frame)
end

function mod:OnEnable()
	Chatter:AddMenuHook(self, "Menu")
	if self.db.profile.copyIcon then
		for i = 1, NUM_CHAT_WINDOWS do
			self:Decorate(_G["ChatFrame" .. i])
		end
		for _, name in ipairs(self.TempChatFrames) do
			self:Decorate(_G[name])
		end
	end
end

function mod:OnDisable()
	Chatter:RemoveMenuHook(self)
	self:UnhookAll()
	for i = 1, #buttons do
		buttons[i]:Hide()
	end
end

function mod:HideCopyButton(val)
	if not val then
		for i = 1, #buttons do
			buttons[i]:Hide()
		end
	else
		for i = 1, NUM_CHAT_WINDOWS do
			self:Decorate(_G["ChatFrame" .. i])
		end
		for _, name in ipairs(self.TempChatFrames) do
			self:Decorate(_G[name])
		end
		for i = 1, #buttons do
			local owner = buttonOwner[buttons[i]]
			if owner then syncCopyButton(owner) end
		end
	end
end

function mod:MakeCopyButton(frame)
	if frameToButton[frame] then
		return frameToButton[frame]
	end
	local button = CreateFrame("Button", nil, UIParent)
	button:SetFrameStrata(frame:GetFrameStrata() or "LOW")
	button:SetFrameLevel((frame:GetFrameLevel() or 1) + 5)
	button:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, -5)
	button:SetHeight(10)
	button:SetWidth(10)
	button:SetNormalTexture(tex)
	button:SetHighlightTexture([[Interface\Buttons\ButtonHilight-Square]])
	button:SetScript("OnClick", function() mod:Copy(frame) end)
	button:SetScript("OnEnter", function(self)
		self:SetHeight(28)
		self:SetWidth(28)
		GameTooltip:SetOwner(self)
		GameTooltip:ClearLines()
		GameTooltip:AddLine(L["Copy text from this frame."])
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function(self)
		button:SetHeight(10)
		button:SetWidth(10)
		GameTooltip:Hide()
	end)
	button:Hide()
	buttonOwner[button] = frame
	frameToButton[frame] = button
	tinsert(buttons, button)
	return button
end

local menuButtons = {}
function mod:Menu(chatTab, button)
	if not chatTab or not chatTab.GetID then return nil end
	local id = chatTab:GetID()
	local frame = _G["ChatFrame" .. id]
	if not frame then return nil end

	local info = menuButtons[id]
	if not info then
		info = {}
		info.text = L["Copy Text"]
		info.func = function() mod:Copy(frame) end
		info.notCheckable = 1;
		menuButtons[id] = info
	end
	return info
end

local function clean(msg)
	msg = gsub(msg, "|T.-|t", "")
	msg = gsub(msg, "|c%x%x%x%x%x%x%x%x", "")
	msg = gsub(msg, "|r", "")
	return msg
end

function mod:Copy(frame)
	if not self.frame then self:CreateCopyDialog() end
	local lines = {}
	if frame.GetNumMessages and frame.GetMessageInfo then
		local num = frame:GetNumMessages() or 0
		for i = 1, num do
			local msg = frame:GetMessageInfo(i)
			if msg and type(msg) == "string" and not Chatter.IsSecretValue(msg) then
				tinsert(lines, clean(msg))
			end
		end
	elseif frame.visibleLines then
		for index, line in ipairs(frame.visibleLines) do
			local msg = line and line.messageInfo and line.messageInfo.message
			if msg and type(msg) == "string" and not Chatter.IsSecretValue(msg) then
				tinsert(lines, 1, clean(msg))
			end
		end
	end
	local text = table_concat(lines, "\n")
	self.frame:Show()
	self.editBox:SetText(text)
	self.editBox:HighlightText(0)
end

function mod:Info()
	return L["Lets you copy text out of your chat frames."]
end
