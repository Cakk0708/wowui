local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local mod = Chatter:NewModule("Edit Box Polish", "AceHook-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)

mod.modName = L["Edit Box Polish"]
mod.toggleLabel = L["Edit Box Polish"]

local Media = LibStub("LibSharedMedia-3.0")
local backgrounds, borders, fonts = {}, {}, {}
local dragLeft, dragRight, backdropFrames, movedByChatter = {}, {}, {}, {}
local CreateFrame = _G.CreateFrame
local max = _G.max
local pairs = _G.pairs
local select = _G.select

-- GLOBALS: NUM_CHAT_WINDOWS ChatEdit_DeactivateChat

local VALID_ATTACH_POINTS = {
	TOP = L["Top"],
	BOTTOM = L["Bottom"],
	FREE = L["Free-floating"],
	LOCK = L["Free-floating, Locked"]
}

local function updateEditBox(method, ...)
	for i = 1, NUM_CHAT_WINDOWS do
		local f = _G["ChatFrame" .. i .. "EditBox"]
		if f and f[method] then
			f[method](f, ...)
		end
	end
	for index,name in ipairs(mod.TempChatFrames) do
		local cf = _G[name.."EditBox"]
		if cf and cf[method] then
			cf[method](cf,...)
		end
	end
end

local function isEditBoxActive(frame)
	if not frame then return false end
	if frame.HasFocus and frame:HasFocus() then return true end
	local active = (ChatFrameUtil and ChatFrameUtil.GetActiveWindow and ChatFrameUtil.GetActiveWindow())
		or (_G.ChatEdit_GetActiveWindow and _G.ChatEdit_GetActiveWindow())
	return active == frame
end

local options = {
	background = {
		type = "select",
		name = L["Background texture"],
		desc = L["Background texture"],
		values = Media:HashTable("background"),
		dialogControl = "LSM30_Background",
		get = function() return mod.db.profile.background end,
		set = function(info, v)
			mod.db.profile.background = v
			mod:SetBackdrop()
		end
	},
	border = {
		type = "select",
		name = L["Border texture"],
		desc = L["Border texture"],
		dialogControl = "LSM30_Border",
		values = Media:HashTable("border"),
		get = function() return mod.db.profile.border end,
		set = function(info, v)
			mod.db.profile.border = v
			mod:SetBackdrop()
		end
	},
	backgroundColor = {
		type = "color",
		name = L["Background color"],
		desc = L["Background color"],
		hasAlpha = true,
		get = function()
			local c = mod.db.profile.backgroundColor
			return c.r, c.g, c.b, c.a
		end,
		set = function(info, r, g, b, a)
			local c = mod.db.profile.backgroundColor
			c.r, c.g, c.b, c.a = r, g, b, a
			mod:SetBackdrop()
		end
	},
	borderColor = {
		type = "color",
		name = L["Border color"],
		desc = L["Border color"],
		hasAlpha = true,
		get = function()
			local c = mod.db.profile.borderColor
			return c.r, c.g, c.b, c.a
		end,
		set = function(info, r, g, b, a)
			local c = mod.db.profile.borderColor
			c.r, c.g, c.b, c.a = r, g, b, a
			mod:SetBackdrop()
		end
	},
	inset = {
		type = "range",
		name = L["Background Inset"],
		desc = L["Background Inset"],
		min = 1,
		max = 64,
		step = 1,
		bigStep = 1,
		get = function() return mod.db.profile.inset end,
		set = function(info, v)
			mod.db.profile.inset = v
			mod:SetBackdrop()
		end
	},
	tileSize = {
		type = "range",
		name = L["Tile Size"],
		desc = L["Tile Size"],
		min = 1,
		max = 64,
		step = 1,
		bigStep = 1,
		get = function() return mod.db.profile.tileSize end,
		set = function(info, v)
			mod.db.profile.tileSize = v
			mod:SetBackdrop()
		end
	},
	edgeSize = {
		type = "range",
		name = L["Edge Size"],
		desc = L["Edge Size"],
		min = 1,
		max = 64,
		step = 1,
		bigStep = 1,
		get = function() return mod.db.profile.edgeSize end,
		set = function(info, v)
			mod.db.profile.edgeSize = v
			mod:SetBackdrop()
		end
	},
	attach = {
		type = "select",
		name = L["Attach to..."],
		desc = L["Attach edit box to..."],
		get = function() return mod.db.profile.attach end,
		values = VALID_ATTACH_POINTS,
		set = function(info, v)
			mod.db.profile.attach = v
			-- we loop in set attach anyways
			mod:SetAttach()
		end
	},
	colorByChannel = {
		type = "toggle",
		name = L["Color border by channel"],
		desc = L["Sets the frame's border color to the color of your currently active channel"],
		get = function()
			return mod.db.profile.colorByChannel
		end,
		set = function(info, v)
			mod.db.profile.colorByChannel = v
			if v then
				if ChatFrameUtil and ChatFrameUtil.UpdateHeader and not mod:IsHooked(ChatFrameUtil, "UpdateHeader") then
					mod:SecureHook(ChatFrameUtil, "UpdateHeader", "SetBorderByChannel")
				elseif _G.ChatEdit_UpdateHeader and not mod:IsHooked("ChatEdit_UpdateHeader") then
					mod:SecureHook("ChatEdit_UpdateHeader", "SetBorderByChannel")
				end
			else
				if ChatFrameUtil and mod:IsHooked(ChatFrameUtil, "UpdateHeader") then
					mod:Unhook(ChatFrameUtil, "UpdateHeader")
				end
				if mod:IsHooked("ChatEdit_UpdateHeader") then
					mod:Unhook("ChatEdit_UpdateHeader")
				end
				local c = mod.db.profile.borderColor
				for _, frame in ipairs(mod.frames) do
					frame:SetBackdropBorderColor(c.r, c.g, c.b, c.a)
				end
			end
		end
	},
	useAltKey = {
		type = "toggle",
		name = L["Use Alt key for cursor movement"],
		desc = L["Requires the Alt key to be held down to move the cursor in chat"],
		get = function()
			return mod.db.profile.useAlt
		end,
		set = function(info, v)
			mod.db.profile.useAlt = v
			updateEditBox("SetAltArrowKeyMode", v)
		end
	},
	font = {
		type = "select",
		name = L["Font"],
		dialogControl = "LSM30_Font",
		desc = L["Select the font to use for the edit box"],
		values = Media:HashTable("font"),
		get = function() return mod.db.profile.font end,
		set = function(i, v)
			mod.db.profile.font = v
			local fontPath = Media:Fetch("font", v)
			if not fontPath then return end
			for idx = 1, NUM_CHAT_WINDOWS do
				local ff = _G["ChatFrame"..idx.."EditBox"]
				if ff then
					local _, s, m = ff:GetFont()
					ff:SetFont(fontPath, s, m)
				end
			end
		end
	},
	height = {
		type = "range",
		name = L["Height"],
		desc = L["Select the height of the edit box"],
		min = 5,
		max = 50,
		step = 1,
		bigStep = 1,
		get = function() return mod.db.profile.height end,
		set = function(i, v)
			mod.db.profile.height = v
			mod:UpdateHeight()
		end
	}
}

local defaults = {
	profile = {
		background = "Blizzard Tooltip",
		border = "Blizzard Tooltip",
		hideDialog = true,
		backgroundColor = {r = 0, g = 0, b = 0, a = 1},
		borderColor = {r = 1, g = 1, b = 1, a = 1},
		inset = 3,
		edgeSize = 12,
		tileSize = 16,
		height = 22,
		attach = "BOTTOM",
		colorByChannel = true,
		useAlt = false,
		font = (function()
			for i = 1, NUM_CHAT_WINDOWS do
				local ff = _G["ChatFrame"..i.."EditBox"]
				if ff then
					local f = ff:GetFont()
					for k,v in pairs(Media:HashTable("font")) do
						if v == f then return k end
					end
				end
			end
		end)()
	}
}

function mod:LibSharedMedia_Registered(mediaType, key)
	-- If we were missing this media, reset it now
	if mediaType == "font" and key == self.db.profile.font then
		for _, frame in ipairs(self.frames) do
			local f = frame:GetParent()
			if f then
				local font, s, m = f:GetFont()
				f:SetFont(Media:Fetch("font", self.db.profile.font), s, m)
			end
		end
	end
	if mediaType == "border" and key == self.db.profile.border then
		self:SetBackdrop()
	end
	if mediaType == "background" and key == self.db.profile.background then
		self:SetBackdrop()
	end
end

local function ensureEditBoxFrames(parent)
	if not parent then return nil end
	if backdropFrames[parent] then return backdropFrames[parent] end
	local frame = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate")
	frame:SetFrameStrata("DIALOG")
	frame:SetFrameLevel(max(0, parent:GetFrameLevel() - 1))
	frame:SetAllPoints(parent)
	frame:Hide()
	local lDrag = CreateFrame("Frame", nil, parent)
	lDrag:SetWidth(15)
	lDrag:SetPoint("TOPLEFT", parent, "TOPLEFT")
	lDrag:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT")
	lDrag.left = true
	local rDrag = CreateFrame("Frame", nil, parent)
	rDrag:SetWidth(15)
	rDrag:SetPoint("TOPRIGHT", parent, "TOPRIGHT")
	rDrag:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT")
	dragLeft[parent] = lDrag
	dragRight[parent] = rDrag
	backdropFrames[parent] = frame
	frame.editBox = parent
	tinsert(mod.frames, frame)
	return frame
end

local function hookEditBoxFocus(f)
	if not f then return end
	if not mod:IsHooked(f, "OnEditFocusGained") then
		mod:SecureHookScript(f, "OnEditFocusGained")
	end
	if not mod:IsHooked(f, "OnEditFocusLost") then
		mod:SecureHookScript(f, "OnEditFocusLost")
	end
end

function mod:OnInitialize()
	self.db = Chatter.db:RegisterNamespace("EditBox", defaults)
	self.frames = {}
	if Chatter:UsesNativeControl(self:GetName()) then return end
	Media.RegisterCallback(mod, "LibSharedMedia_Registered")
end

function mod:Decorate(chatframe)
	local name = chatframe and chatframe:GetName()
	local f = name and _G[name.."EditBox"]
	if not f then return end
	local frame = ensureEditBoxFrames(f)
	if _G[name.."EditBoxLeft"] then _G[name.."EditBoxLeft"]:Hide() end
	if _G[name.."EditBoxRight"] then _G[name.."EditBoxRight"]:Hide() end
	if _G[name.."EditBoxMid"] then _G[name.."EditBoxMid"]:Hide() end
	if _G[name.."EditBoxFocusLeft"] then _G[name.."EditBoxFocusLeft"]:SetTexture(nil) end
	if _G[name.."EditBoxFocusRight"] then _G[name.."EditBoxFocusRight"]:SetTexture(nil) end
	if _G[name.."EditBoxFocusMid"] then _G[name.."EditBoxFocusMid"]:SetTexture(nil) end
	if not isEditBoxActive(f) then f:Hide() end
	frame:Show()
	hookEditBoxFocus(f)
	local font, s, m = f:GetFont()
	f:SetFont(Media:Fetch("font", self.db.profile.font), s, m)
	self:SetAttach(nil, self.db.profile.editX, self.db.profile.editY, self.db.profile.editW)
	self:SetBackdrop()
	self:UpdateHeight()
end

function mod:OnEnable()
	self.frames = self.frames or {}
	Media.RegisterCallback(mod, "LibSharedMedia_Registered")
	self:LibSharedMedia_Registered()
	updateEditBox("SetAltArrowKeyMode", mod.db.profile.useAlt)
	for i = 1, NUM_CHAT_WINDOWS do
		local f = _G["ChatFrame"..i.."EditBox"]
		if f then
			local frame = ensureEditBoxFrames(f)
			if _G["ChatFrame"..i.."EditBoxLeft"] then _G["ChatFrame"..i.."EditBoxLeft"]:Hide() end
			if _G["ChatFrame"..i.."EditBoxRight"] then _G["ChatFrame"..i.."EditBoxRight"]:Hide() end
			if _G["ChatFrame"..i.."EditBoxMid"] then _G["ChatFrame"..i.."EditBoxMid"]:Hide() end
			if Chatter.IsRetail() then
				if _G["ChatFrame"..i.."EditBoxFocusLeft"] then _G["ChatFrame"..i.."EditBoxFocusLeft"]:SetTexture(nil) end
				if _G["ChatFrame"..i.."EditBoxFocusRight"] then _G["ChatFrame"..i.."EditBoxFocusRight"]:SetTexture(nil) end
				if _G["ChatFrame"..i.."EditBoxFocusMid"] then _G["ChatFrame"..i.."EditBoxFocusMid"]:SetTexture(nil) end
			end
			if not isEditBoxActive(f) then f:Hide() end
			if frame then frame:Show() end
			hookEditBoxFocus(f)
			local font, s, m = f:GetFont()
			f:SetFont(Media:Fetch("font", self.db.profile.font), s, m)
			self:SetAttach(nil, self.db.profile.editX, self.db.profile.editY, self.db.profile.editW)
		end
	end
	for index,name in ipairs(self.TempChatFrames) do
		local f = _G[name.."EditBox"]
		if f then
			local frame = ensureEditBoxFrames(f)
			if _G[name.."EditBoxLeft"] then _G[name.."EditBoxLeft"]:Hide() end
			if _G[name.."EditBoxRight"] then _G[name.."EditBoxRight"]:Hide() end
			if _G[name.."EditBoxMid"] then _G[name.."EditBoxMid"]:Hide() end
			if Chatter.IsRetail() then
				if _G[name.."EditBoxFocusLeft"] then _G[name.."EditBoxFocusLeft"]:SetTexture(nil) end
				if _G[name.."EditBoxFocusRight"] then _G[name.."EditBoxFocusRight"]:SetTexture(nil) end
				if _G[name.."EditBoxFocusMid"] then _G[name.."EditBoxFocusMid"]:SetTexture(nil) end
			end
			if not isEditBoxActive(f) then f:Hide() end
			if frame then frame:Show() end
			hookEditBoxFocus(f)
			local font, s, m = f:GetFont()
			f:SetFont(Media:Fetch("font", self.db.profile.font), s, m)
			self:SetAttach(nil, self.db.profile.editX, self.db.profile.editY, self.db.profile.editW)
		end
	end
	-- make sure they all show
	for index,frame in ipairs(self.frames) do
		frame:Show()
	end
	if ChatFrameUtil and ChatFrameUtil.ActivateChat then
		self:SecureHook(ChatFrameUtil, "ActivateChat", "ChatEdit_ActivateChat")
	elseif _G.ChatEdit_ActivateChat then
		self:SecureHook("ChatEdit_ActivateChat")
	end
	if ChatFrameUtil and ChatFrameUtil.DeactivateChat then
		self:SecureHook(ChatFrameUtil, "DeactivateChat", "ChatEdit_DeactivateChat")
	elseif _G.ChatEdit_DeactivateChat then
		self:SecureHook("ChatEdit_DeactivateChat")
	end
	if ChatFrameUtil and ChatFrameUtil.SetLastActiveWindow then
		self:SecureHook(ChatFrameUtil, "SetLastActiveWindow", "ChatEdit_SetLastActiveWindow")
	elseif _G.ChatEdit_SetLastActiveWindow then
		self:SecureHook("ChatEdit_SetLastActiveWindow")
	end
	self:SetBackdrop()
	self:UpdateHeight()
	if self.db.profile.colorByChannel then
		if ChatFrameUtil and ChatFrameUtil.UpdateHeader then
			self:SecureHook(ChatFrameUtil, "UpdateHeader", "SetBorderByChannel")
		elseif _G.ChatEdit_UpdateHeader then
			self:SecureHook("ChatEdit_UpdateHeader", "SetBorderByChannel")
		end
	end
	if _G.FCF_Tab_OnClick then
		self:SecureHook("FCF_Tab_OnClick")
	end
end

function mod:FCF_Tab_OnClick(frame,button)
	if self.db.profile.attach == "TOP" and GetCVar("chatStyle") ~= "classic" then
		local chatFrame = _G["ChatFrame"..frame:GetID()];
		if chatFrame and chatFrame.editBox and ChatEdit_DeactivateChat then
			ChatEdit_DeactivateChat(chatFrame.editBox)
		end
	end
end

function mod:OnDisable()
	self:UnhookAll()
	for i = 1, NUM_CHAT_WINDOWS do
		local f = _G["ChatFrame"..i.."EditBox"]
		if f then
			if _G["ChatFrame"..i.."EditBoxLeft"] then _G["ChatFrame"..i.."EditBoxLeft"]:Show() end
			if _G["ChatFrame"..i.."EditBoxRight"] then _G["ChatFrame"..i.."EditBoxRight"]:Show() end
			if _G["ChatFrame"..i.."EditBoxMid"] then _G["ChatFrame"..i.."EditBoxMid"]:Show() end
			f:SetAltArrowKeyMode(true)
			f:SetAlpha(1)
			f:EnableMouse(true)
			if backdropFrames[f] then backdropFrames[f]:Hide() end
			self:SetAttach("BOTTOM")
			f:SetFont(Media:Fetch("font", defaults.profile.font), 14, "")
		end
	end
	for index,name in ipairs(self.TempChatFrames) do
		local f = _G[name.."EditBox"]
		if f then
			if _G[name.."EditBoxLeft"] then _G[name.."EditBoxLeft"]:Show() end
			if _G[name.."EditBoxRight"] then _G[name.."EditBoxRight"]:Show() end
			if _G[name.."EditBoxMid"] then _G[name.."EditBoxMid"]:Show() end
			f:SetAltArrowKeyMode(true)
			f:SetAlpha(1)
			f:EnableMouse(true)
			if backdropFrames[f] then backdropFrames[f]:Hide() end
			self:SetAttach("BOTTOM")
			f:SetFont(Media:Fetch("font", defaults.profile.font), 14, "")
		end
	end
end

function mod:OnEditFocusGained(frame)
	if not frame or not self:IsEnabled() then return end
	frame:SetAlpha(1)
	frame:EnableMouse(true)
	local bg = backdropFrames[frame]
	if bg then bg:Show() end
end

function mod:OnEditFocusLost(frame)
	if not frame or not self:IsEnabled() then return end
	if self.db.profile.hideDialog and frame:IsShown() and not isEditBoxActive(frame) then
		frame:SetAlpha(0)
		frame:EnableMouse(false)
	end
end

function mod:ChatEdit_ActivateChat(frame)
	if not frame then return end
	frame:SetAlpha(1)
	frame:EnableMouse(true)
	local bg = backdropFrames[frame]
	if bg then bg:Show() end
end

-- Keep active edit boxes visible (alpha 1) even when Blizzard calls
-- SetLastActiveWindow after Show() in 11.x / 12.x / Forever.
function mod:ChatEdit_SetLastActiveWindow(frame)
	if not frame then return end
	if isEditBoxActive(frame) then
		frame:SetAlpha(1)
		frame:EnableMouse(true)
	elseif self.db.profile.hideDialog and frame:IsShown() then
		frame:SetAlpha(0)
		frame:EnableMouse(false)
	else
		frame:SetAlpha(1)
		frame:EnableMouse(true)
	end
end

function mod:ChatEdit_DeactivateChat(frame)
	if not frame then return end
	if self.db.profile.hideDialog and frame:IsShown() and not isEditBoxActive(frame) then
		frame:SetAlpha(0)
		frame:EnableMouse(false)
	end
end

function mod:GetOptions()
	return options
end

function mod:SetBackdrop()
	for _, frame in ipairs(self.frames) do
		-- Restore pre 9.0 backdrop functionality
		if not frame.SetBackdrop then
			Mixin(frame, BackdropTemplateMixin)
		end
		frame:SetBackdrop({
			bgFile = Media:Fetch("background", self.db.profile.background),
			edgeFile = Media:Fetch("border", self.db.profile.border),
			tile = true,
			tileSize = self.db.profile.tileSize,
			edgeSize = self.db.profile.edgeSize,
			insets = {left = self.db.profile.inset, right = self.db.profile.inset, top = self.db.profile.inset, bottom = self.db.profile.inset}
		})
		local c = self.db.profile.backgroundColor
		frame:SetBackdropColor(c.r, c.g, c.b, c.a)

		c = self.db.profile.borderColor
		frame:SetBackdropBorderColor(c.r, c.g, c.b, c.a)
	end
end

function mod:SetBorderByChannel()
	for index, frame in ipairs(self.frames) do
		local f = frame.editBox or _G["ChatFrame"..index.."EditBox"]
		if f and frame.SetBackdropBorderColor then
			local attr = f:GetAttribute("chatType")
			if attr == "CHANNEL" then
				local chan = ChatEdit_GetChannelTarget and ChatEdit_GetChannelTarget(f) or 0
				if chan == 0 then
					local c = self.db.profile.borderColor
					frame:SetBackdropBorderColor(c.r, c.g, c.b, c.a)
				else
					local r, g, b = GetMessageTypeColor("CHANNEL" .. chan)
					if r and g and b then
						frame:SetBackdropBorderColor(r, g, b, 1)
					end
				end
			elseif attr then
				local r, g, b = GetMessageTypeColor(attr)
				if r and g and b then
					frame:SetBackdropBorderColor(r, g, b, 1)
				end
			end
		end
	end
end

do
	local function startMoving(self)
		self:StartMoving()
	end

	local function stopMoving(self)
		self:StopMovingOrSizing()
		mod.db.profile.editX = self:GetLeft()
		mod.db.profile.editY = self:GetTop()
		mod.db.profile.editW = self:GetRight() - self:GetLeft()
	end

	local cfHeight
	local function constrainHeight(self)
		self:GetParent():SetHeight(cfHeight)
	end

	local function startDragging(self)
		cfHeight = self:GetParent():GetHeight()
		self:GetParent():StartSizing(not self.left and "TOPRIGHT" or "TOPLEFT")
		self:SetScript("OnUpdate", constrainHeight)
	end

	local function stopDragging(self)
		local parent = self:GetParent()
		parent:StopMovingOrSizing()
		self:SetScript("OnUpdate", nil)
		mod.db.profile.editX = parent:GetLeft()
		mod.db.profile.editY = parent:GetTop()
		mod.db.profile.editW = parent:GetWidth()
	end

	local function applyAttach(frame, chatFrame, val, x, y, w, isFirst)
		if not frame then return end
		local lDrag, rDrag = dragLeft[frame], dragRight[frame]
		if not x and val == "FREE" then
			if mod.db.profile.editX and mod.db.profile.editY then
				x, y, w = mod.db.profile.editX, mod.db.profile.editY, mod.db.profile.editW
			else
				x, y, w = frame:GetLeft(), frame:GetTop(), max(frame:GetWidth(), (frame:GetRight() or 0) - (frame:GetLeft() or 0))
			end
		end
		if not w or w < 10 then w = 100 end
		frame:ClearAllPoints()
		frame:SetClampedToScreen(true)
		if val ~= "FREE" then
			frame:SetMovable(false)
			if lDrag then
				lDrag:EnableMouse(false)
				lDrag:SetScript("OnMouseDown", nil)
				lDrag:SetScript("OnMouseUp", nil)
			end
			if rDrag then
				rDrag:EnableMouse(false)
				rDrag:SetScript("OnMouseDown", nil)
				rDrag:SetScript("OnMouseUp", nil)
			end
			if movedByChatter[frame] then
				frame:SetScript("OnMouseDown", nil)
				frame:SetScript("OnMouseUp", nil)
				movedByChatter[frame] = nil
			end
		end

		if val == "TOP" then
			frame:SetPoint("BOTTOMLEFT", chatFrame, "TOPLEFT", 0, 3)
			frame:SetPoint("BOTTOMRIGHT", chatFrame, "TOPRIGHT", 0, 3)
		elseif val == "BOTTOM" then
			frame:SetPoint("TOPLEFT", chatFrame, "BOTTOMLEFT", 0, -8)
			frame:SetPoint("TOPRIGHT", chatFrame, "BOTTOMRIGHT", 0, -8)
		elseif val == "FREE" then
			if isFirst then
				frame:SetFrameLevel(frame:GetFrameLevel()+1)
			end
			frame:EnableMouse(true)
			frame:SetMovable(true)
			frame:SetResizable(true)
			frame:SetScript("OnMouseDown", startMoving)
			frame:SetScript("OnMouseUp", stopMoving)
			movedByChatter[frame] = true
			frame:SetWidth(w)
			frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x or 0, y or 0)
			frame:SetResizeBounds(40, 1)

			if lDrag then
				lDrag:EnableMouse(true)
				lDrag:SetScript("OnMouseDown", startDragging)
				lDrag:SetScript("OnMouseUp", stopDragging)
			end
			if rDrag then
				rDrag:EnableMouse(true)
				rDrag:SetScript("OnMouseDown", startDragging)
				rDrag:SetScript("OnMouseUp", stopDragging)
			end
		elseif val == "LOCK" then
			frame:SetWidth(mod.db.profile.editW or w)
			frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", mod.db.profile.editX or x or 0, mod.db.profile.editY or y or 0)
		end
	end

	function mod:SetAttach(val, x, y, w)
		local attach = val or self.db.profile.attach
		for i = 1, NUM_CHAT_WINDOWS do
			local frame = _G["ChatFrame" .. i .. "EditBox"]
			if frame then
				applyAttach(frame, frame.chatFrame or _G["ChatFrame" .. i], attach, x, y, w, i == 1)
			end
		end
		for index,name in ipairs(self.TempChatFrames) do
			local frame = _G[name .. "EditBox"]
			if frame then
				applyAttach(frame, _G[name], attach, x, y, w, false)
			end
		end
	end
end

function mod:Info()
	return L["Lets you customize the position and look of the edit box"]
end

function mod:UpdateHeight()
	for i = 1, NUM_CHAT_WINDOWS do
		local ff = _G["ChatFrame"..i.."EditBox"]
		if ff then
			ff:SetHeight(mod.db.profile.height)
		end
	end
	for index,name in ipairs(self.TempChatFrames) do
		local ff = _G[name.."EditBox"]
		if ff then
			ff:SetHeight(mod.db.profile.height)
		end
	end
end
