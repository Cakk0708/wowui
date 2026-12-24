local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local mod = Chatter:NewModule("Disable Buttons", "AceHook-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)

mod.modName = L["Disable Buttons"]
mod.toggleLabel = L["Disable Buttons"]

-- Keep Blizzard's OnShow handlers intact when the dock changes pages.
local function hide(button)
	if not button.override then button:Hide() end
end

local function hideGlobalButton(button)
	if not button then return end
	if not mod:IsHooked(button, "OnShow") then
		mod:SecureHookScript(button, "OnShow", hide)
	end
	button:Hide()
end

local function showGlobalButton(button)
	if not button then return end
	mod:Unhook(button, "OnShow")
	button:Show()
end

local options = {
	bottomButton = {
		type = "toggle",
		name = L["Show bottom when scrolled"],
		desc = L["Show bottom button when scrolled up"],
		width = "double",
		get = function()
			return mod.db.profile.scrollReminder
		end,
		set = function(info, v)
			mod.db.profile.scrollReminder = v
			if v then
				mod:EnableBottomButton()
			else
				mod:DisableBottomButton()
			end
		end
	}
}

local bottomButtons = {}

local defaults = { profile = {} }
local clickFunc = function(self) self:GetParent():ScrollToBottom() end
function mod:OnInitialize()
	self.db = Chatter.db:RegisterNamespace("Buttons", defaults)
	if Chatter:UsesNativeControl(self:GetName()) then return end
	self:SecureHook("FCF_RestorePositionAndDimensions")
end

function mod:Decorate(frame)
	if bottomButtons[frame] then
		self:ApplyFrameChanges(frame)
		return
	end
	local button = CreateFrame("Button", nil, frame)
	button:SetNormalTexture([[Interface\ChatFrame\UI-ChatIcon-ScrollEnd-Up]])
	button:SetPushedTexture([[Interface\ChatFrame\UI-ChatIcon-ScrollEnd-Down]])
	button:SetDisabledTexture([[Interface\ChatFrame\UI-ChatIcon-ScrollEnd-Disabled]])
	button:SetHighlightTexture([[Interface\Buttons\UI-Common-MouseHilight]])
	button:SetWidth(20)
	button:SetHeight(20)
	button:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	button:SetScript("OnClick", clickFunc)
	button:Hide()
	bottomButtons[frame] = button
	-- Adjust the menu buttons
	self:ApplyFrameChanges(frame)
	if self.buttonsEnabled then self:ApplyBottomButton(frame) end
end

function mod:FCF_RestorePositionAndDimensions(chatFrame)
	if Chatter.db.profile.modules[mod:GetName()] then
		chatFrame:SetClampRectInsets(0, 0, 0, 0)
	end
end

function mod:ApplyFrameChanges(f)
	if not f then return end
	f:SetClampRectInsets(0, 0, 0, 0)
	hideGlobalButton(_G[f:GetName() .. "ButtonFrame"])
end

function mod:OnEnable()
	hideGlobalButton(_G.ChatFrameMenuButton)
	if Chatter.IsRetail() then
		hideGlobalButton(_G.QuickJoinToastButton)
	end
	hideGlobalButton(_G.ChatFrameChannelButton)
	if Chatter.IsRetail() then
		hideGlobalButton(_G.ChatFrameToggleVoiceDeafenButton)
		hideGlobalButton(_G.ChatFrameToggleVoiceMuteButton)
	end

	for i = 1, NUM_CHAT_WINDOWS do
		local f = _G["ChatFrame" .. i]
		if f then
			self:Decorate(f)
		end
	end

	for index,frame in ipairs(self.TempChatFrames) do
		local f = _G[frame]
		if f then
			self:Decorate(f)
		end
	end
	if self.db.profile.scrollReminder then self:EnableBottomButton() end
end

function mod:UnDecorate(frame)
	if not frame then return end
	frame:SetClampRectInsets(-35, 35, 26, -50)
	showGlobalButton(_G[frame:GetName() .. "ButtonFrame"])
end

function mod:OnDisable()
	showGlobalButton(_G.ChatFrameMenuButton)
	if Chatter.IsRetail() then
		showGlobalButton(_G.QuickJoinToastButton)
	end
	showGlobalButton(_G.ChatFrameChannelButton)
	if Chatter.IsRetail() then
		showGlobalButton(_G.ChatFrameToggleVoiceDeafenButton)
		showGlobalButton(_G.ChatFrameToggleVoiceMuteButton)
	end
	self:DisableBottomButton()
	for i = 1, NUM_CHAT_WINDOWS do
		local f = _G["ChatFrame" .. i]
		if f then
			self:UnDecorate(f)
		end
	end
	for index,frame in ipairs(self.TempChatFrames) do
		local f = _G[frame]
		if f then
			self:UnDecorate(f)
		end
	end
end

function mod:Info()
	return L["Hides the buttons attached to the chat frame"]
end

function mod:ApplyBottomButton(frame)
	if Chatter.IsCombatLog(frame) or self:IsHooked(frame,"ScrollUp") then
		return nil
	end
	self:SecureHook(frame, "ScrollUp")
	self:SecureHook(frame, "ScrollToTop", "ScrollUp")
	self:SecureHook(frame, "PageUp", "ScrollUp")
	self:SecureHook(frame, "ScrollDown")
	self:SecureHook(frame, "ScrollToBottom", "ScrollDownForce")
	self:SecureHook(frame, "PageDown", "ScrollDown")
	if not frame:AtBottom() then
		bottomButtons[frame]:Show()
	end
	self:SecureHook(frame, "AddMessage")
end

function mod:EnableBottomButton()
	if self.buttonsEnabled then return end
	self.buttonsEnabled = true
	for i = 1, NUM_CHAT_WINDOWS do
		local f = _G["ChatFrame" .. i]
		if f then
			self:ApplyBottomButton(f)
		end
	end
	for index,frame in ipairs(self.TempChatFrames) do
		local f = _G[frame]
		if f then
			self:ApplyBottomButton(f)
		end
	end
end

function mod:UnApplyBottomButton(f)
	self:Unhook(f, "ScrollUp")
	self:Unhook(f, "ScrollToTop")
	self:Unhook(f, "PageUp")
	self:Unhook(f, "ScrollDown")
	self:Unhook(f, "ScrollToBottom")
	self:Unhook(f, "PageDown")
	self:Unhook(f, "AddMessage")
	if bottomButtons[f] then bottomButtons[f]:Hide() end
end

function mod:DisableBottomButton()
	if not self.buttonsEnabled then return end
	self.buttonsEnabled = false
	for i = 1, NUM_CHAT_WINDOWS do
		local f = _G["ChatFrame" .. i]
		if f then
			self:UnApplyBottomButton(f)
		end
	end
	for index,frame in ipairs(self.TempChatFrames) do
		local f = _G[frame]
		if f then
			self:UnApplyBottomButton(f)
		end
	end
end

function mod:ScrollUp(frame)
	if not bottomButtons[frame] then return end
	bottomButtons[frame]:Show()
	bottomButtons[frame]:UnlockHighlight()
end

function mod:ScrollDown(frame)
	if not bottomButtons[frame] then return end
	if frame:AtBottom() then
		bottomButtons[frame]:Hide()
		bottomButtons[frame]:UnlockHighlight()
	end
end

function mod:ScrollDownForce(frame)
	if not bottomButtons[frame] then return end
	bottomButtons[frame]:Hide()
	bottomButtons[frame]:UnlockHighlight()
end

function mod:AddMessage(frame, text, ...)
	if not bottomButtons[frame] then return end
	if not frame:AtBottom() then
		bottomButtons[frame]:Show()
		bottomButtons[frame]:LockHighlight()
	else
		bottomButtons[frame]:Hide()
		bottomButtons[frame]:UnlockHighlight()
	end
end

function mod:GetOptions()
	return options
end
