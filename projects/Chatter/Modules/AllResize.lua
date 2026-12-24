local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local mod = Chatter:NewModule("All Edge resizing","AceHook-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)

mod.modName = L["All Edge resizing"]
mod.toggleLabel = L["All Edge resizing"]

function mod:Info()
	return L["Allows you to use the edge for resizing, instead of just the lower right corner."]
end

local handles = {}
local anchorPoints = { "TopLeft", "TopRight", "BottomLeft", "BottomRight", "Top", "Right", "Left", "Bottom" }

function mod:OnInitialize()

end

local function ChatFrame_StartResizing(self)
	FCF_SetLocked(_G["ChatFrame1"], false)
	local chatFrame = self:GetParent()
	if chatFrame.isLocked then return end
	if chatFrame.isDocked and chatFrame ~= DEFAULT_CHAT_FRAME then return end
	chatFrame.resizing = 1
	chatFrame:StartSizing(self.anchorPoint)
end

local function ChatFrame_StopResizing(self)
	local chatFrame = self:GetParent()
    chatFrame:StopMovingOrSizing()

	if chatFrame == DEFAULT_CHAT_FRAME then
		FCF_DockUpdate()
    end

	chatFrame.resizing = nil
	FCF_SavePositionAndDimensions(chatFrame);
end

function mod:SetChatWindowLocked(index, locked, ...)
	local f = handles[_G["ChatFrame" .. index]]
	if not f then return end
	for _, v in ipairs(anchorPoints) do
		local k = "resize" .. v
		if f[k] then
			f[k]:EnableMouse(not locked)
		end
	end
end

function mod:MakeResizers(frame)
	local f = handles[frame]
	if not f then
		f = {}
		handles[frame] = f
		f.background = _G[("ChatFrame%dBackground"):format(frame:GetID())]
		for _, v in ipairs(anchorPoints) do
			local k = "resize" .. v
			f[k] = CreateFrame("Button", nil, frame)
			f[k].anchorPoint = v:upper()
			f[k]:SetWidth(26)
			f[k]:SetHeight(26)
			f[k]:SetScript("OnMouseDown", ChatFrame_StartResizing)
			f[k]:SetScript("OnMouseUp", ChatFrame_StopResizing)
			if LowerFrameLevel then
				LowerFrameLevel(f[k])
			end
		end
		f.resizeTopLeft:SetPoint("TOPLEFT", f.background, -20, 20)
		f.resizeTopRight:SetPoint("TOPRIGHT", f.background, 2, 2)
		f.resizeBottomLeft:SetPoint("BOTTOMLEFT", f.background, -2, -3)
		f.resizeBottomRight:SetPoint("BOTTOMRIGHT", f.background, 2, -3)
		f.resizeTop:SetPoint("LEFT", f.resizeTopLeft, "RIGHT", 20, 20)
		f.resizeTop:SetPoint("RIGHT", f.resizeTopRight, "LEFT", 0, 0)
		f.resizeRight:SetPoint("TOP", f.resizeTopRight, "BOTTOM", 0, 0)
		f.resizeRight:SetPoint("BOTTOM", f.resizeBottomRight, "TOP", 0, 0)
		f.resizeBottom:SetPoint("LEFT", f.resizeBottomLeft, "RIGHT", 0, 0)
		f.resizeBottom:SetPoint("RIGHT", f.resizeBottomRight, "LEFT", 0, 0)
		f.resizeLeft:SetPoint("TOP", f.resizeTopLeft, "BOTTOM", 0, 0)
		f.resizeLeft:SetPoint("BOTTOM", f.resizeBottomLeft, "TOP", 0, 0)
	else
		for _, point in ipairs(anchorPoints) do f["resize"..point]:Show() end
	end
end

local function getResizeButton(frame)
	if not frame then return nil end
	return frame.ResizeButton or _G[("ChatFrame%dResizeButton"):format(frame:GetID())]
end

local function hideResizeButton(button)
	button:Hide()
end

function mod:Decorate(frame)
	if not frame then return end
	self:MakeResizers(frame)
	local b = getResizeButton(frame)
	if b and not self:IsHooked(b, "OnShow") then
		self:SecureHookScript(b, "OnShow", hideResizeButton)
		b:Hide()
	end
end

function mod:OnEnable()
	for i = 1, NUM_CHAT_WINDOWS do
		self:Decorate(_G["ChatFrame"..i])
	end
	for _, name in ipairs(self.TempChatFrames) do
		self:Decorate(_G[name])
	end
	if _G.SetChatWindowLocked then self:SecureHook("SetChatWindowLocked") end
end

function mod:OnDisable()
	self:UnhookAll()
	for frame, group in pairs(handles) do
		for _, point in ipairs(anchorPoints) do group["resize"..point]:Hide() end
		local b = getResizeButton(frame)
		if b then b:Show() end
	end
end
