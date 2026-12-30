local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local mod = Chatter:NewModule("Borders/Background", "AceHook-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)

mod.modName = L["Borders/Background"]
mod.toggleLabel = L["Borders/Background"]

local Media = LibStub("LibSharedMedia-3.0")
local CreateFrame = _G.CreateFrame
local pairs = _G.pairs
local tinsert = _G.tinsert
local type = _G.type

local options = {}

local defaults = {
	profile = {
		frames = {}
	}
}

local frame_defaults = {
	enable = true,
	combatLogFix = false,
	background = "Blizzard Tooltip",
	border = "Blizzard Tooltip",
	inset = 3,
	tileSize = 16,
	edgeSize = 12,
	backgroundColor = { r = 0, g = 0, b = 0, a = 1 },
	borderColor = { r = 1, g = 1, b = 1, a = 1 },
}

local function deepcopy(tbl)
   local new = {}
   for key,value in pairs(tbl) do
      new[key] = type(value) == "table" and deepcopy(value) or value -- if it's a table, run deepCopy on it too, so we get a copy and not the original
   end
   return new
end

local frames = {}
local borderOwner = {}
local frameToBorder = {}

local function syncBorderVisibility(cf)
	local frame = frameToBorder[cf]
	if not frame then return end
	local profile = mod.db and mod.db.profile and mod.db.profile.frames and mod.db.profile.frames[frame.id]
	if mod:IsEnabled() and profile and profile.enable and cf:IsShown() then
		frame:Show()
	else
		frame:Hide()
	end
end

-- Parent border overlays to UIParent instead of ChatFrame so Blizzard's
-- GamePad FrameControlsManager never walks tainted addon child frames.
local function ensureBorder(cf, idKey)
	if not cf then return nil end
	local existing = frameToBorder[cf]
	if existing then return existing end
	local frame = CreateFrame("Frame", nil, UIParent, "ChatFrameBorderTemplate")
	frame:EnableMouse(false)
	frame:SetFrameStrata("BACKGROUND")
	frame:SetFrameLevel(1)
	frame:Hide()
	frame.id = idKey
	borderOwner[frame] = cf
	frameToBorder[cf] = frame
	tinsert(frames, frame)
	return frame
end

local function hookBorderVisibility(cf)
	if not cf then return end
	if not mod:IsHooked(cf, "OnShow") then
		mod:SecureHookScript(cf, "OnShow", syncBorderVisibility)
	end
	if not mod:IsHooked(cf, "OnHide") then
		mod:SecureHookScript(cf, "OnHide", syncBorderVisibility)
	end
end

function mod:OnInitialize()
	for i = 1, NUM_CHAT_WINDOWS do
		defaults.profile.frames["FRAME_" .. i] = deepcopy(frame_defaults)
		if Chatter.IsCombatLog(_G["ChatFrame" .. i]) then
			defaults.profile.frames["FRAME_" .. i].enable = false
		end
	end
	defaults.profile.frames.FRAME_2.combatLogFix = true

	self.db = Chatter.db:RegisterNamespace("ChatFrameBorders", defaults)

	for i = 1, NUM_CHAT_WINDOWS do
		local idKey = "FRAME_" .. i
		local t = {
			type = "group",
			name = L["Chat Frame "] .. i,
			desc = L["Chat Frame "] .. i,
			args = {
				enable = {
					type = "toggle",
					name = L["Enable"],
					desc = L["Enable borders on this frame"],
					order = 1,
					get = function()
						return mod.db.profile.frames[idKey].enable
					end,
					set = function(info, v)
						mod.db.profile.frames[idKey].enable = v
						local cf = _G["ChatFrame" .. i]
						if cf then syncBorderVisibility(cf) end
					end
				},
				combatLogFix = {
					type = "toggle",
					name = L["Combat Log Fix"],
					desc = L["Resize this border to fit the new combat log"],
					get = function() return mod.db.profile.frames[idKey].combatLogFix end,
					set = function(info, v)
						mod.db.profile.frames[idKey].combatLogFix = v
						local cf = _G["ChatFrame" .. i]
						local frame = cf and frameToBorder[cf]
						if frame then mod:SetAnchors(frame, v) end
					end
				},
				background = {
					type = "select",
					name = L["Background texture"],
					desc = L["Background texture"],
					dialogControl = "LSM30_Background",
					values = Media:HashTable("background"),
					get = function() return mod.db.profile.frames[idKey].background end,
					set = function(info, v)
						mod.db.profile.frames[idKey].background = v
						local cf = _G["ChatFrame" .. i]
						local frame = cf and frameToBorder[cf]
						if frame then mod:SetBackdrop(frame) end
					end
				},
				border = {
					type = "select",
					name = L["Border texture"],
					desc = L["Border texture"],
					dialogControl = "LSM30_Border",
					values = Media:HashTable("border"),
					get = function() return mod.db.profile.frames[idKey].border end,
					set = function(info, v)
						mod.db.profile.frames[idKey].border = v
						local cf = _G["ChatFrame" .. i]
						local frame = cf and frameToBorder[cf]
						if frame then mod:SetBackdrop(frame) end
					end
				},
				backgroundColor = {
					type = "color",
					name = L["Background color"],
					desc = L["Background color"],
					hasAlpha = true,
					get = function()
						local c = mod.db.profile.frames[idKey].backgroundColor
						return c.r, c.g, c.b, c.a
					end,
					set = function(info, r, g, b, a)
						local c = mod.db.profile.frames[idKey].backgroundColor
						c.r, c.g, c.b, c.a = r, g, b, a
						local cf = _G["ChatFrame" .. i]
						local frame = cf and frameToBorder[cf]
						if frame then mod:SetBackdrop(frame) end
					end
				},
				borderColor = {
					type = "color",
					name = L["Border color"],
					desc = L["Border color"],
					hasAlpha = true,
					get = function()
						local c = mod.db.profile.frames[idKey].borderColor
						return c.r, c.g, c.b, c.a
					end,
					set = function(info, r, g, b, a)
						local c = mod.db.profile.frames[idKey].borderColor
						c.r, c.g, c.b, c.a = r, g, b, a
						local cf = _G["ChatFrame" .. i]
						local frame = cf and frameToBorder[cf]
						if frame then mod:SetBackdrop(frame) end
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
					get = function() return mod.db.profile.frames[idKey].inset end,
					set = function(info, v)
						mod.db.profile.frames[idKey].inset = v
						local cf = _G["ChatFrame" .. i]
						local frame = cf and frameToBorder[cf]
						if frame then mod:SetBackdrop(frame) end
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
					get = function() return mod.db.profile.frames[idKey].tileSize or 16 end,
					set = function(info, v)
						mod.db.profile.frames[idKey].tileSize = v
						local cf = _G["ChatFrame" .. i]
						local frame = cf and frameToBorder[cf]
						if frame then mod:SetBackdrop(frame) end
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
					get = function() return mod.db.profile.frames[idKey].edgeSize end,
					set = function(info, v)
						mod.db.profile.frames[idKey].edgeSize = v
						local cf = _G["ChatFrame" .. i]
						local frame = cf and frameToBorder[cf]
						if frame then mod:SetBackdrop(frame) end
					end
				}
			}
		}
		options[idKey] = t
	end
end

function mod:LibSharedMedia_Registered()
	mod:SetBackdrops()
end

function mod:Decorate(cf)
	if not cf then return end
	local frame = ensureBorder(cf, "FRAME_1")
	hookBorderVisibility(cf)
	self:SetBackdrop(frame)
	self:SetAnchors(frame, self.db.profile.frames["FRAME_1"].combatLogFix)
	syncBorderVisibility(cf)
end

function mod:OnEnable()
	Media.RegisterCallback(mod, "LibSharedMedia_Registered")
	for i = 1, NUM_CHAT_WINDOWS do
		local cf = _G["ChatFrame" .. i]
		if cf then
			ensureBorder(cf, "FRAME_" .. i)
			hookBorderVisibility(cf)
		end
	end
	for _, name in ipairs(self.TempChatFrames) do
		local cf = _G[name]
		if cf then
			ensureBorder(cf, "FRAME_1")
			hookBorderVisibility(cf)
		end
	end
	self:SetBackdrops()
	for i = 1, #frames do
		local frame = frames[i]
		local profile = self.db.profile.frames and self.db.profile.frames[frame.id]
		if profile then
			mod:SetAnchors(frame, profile.combatLogFix)
		end
		local owner = borderOwner[frame]
		if owner then
			syncBorderVisibility(owner)
		end
	end
end

function mod:OnDisable()
	self:UnhookAll()
	for i = 1, #frames do
		frames[i]:Hide()
	end
end

function mod:SetBackdrops()
	for i = 1, #frames do
		self:SetBackdrop(frames[i])
	end
end

do
	function mod:SetBackdrop(frame)
		local profile = frame and self.db and self.db.profile.frames and self.db.profile.frames[frame.id]
		if not profile then return end
		local doTile = false
		if profile and profile.tileSize and profile.tileSize > 1 then
			doTile = true
		end
		-- Restore pre 9.0 backdrop functionality
		if not frame.SetBackdrop then
			Mixin(frame, BackdropTemplateMixin)
		end
		frame:SetBackdrop({
			bgFile = Media:Fetch("background", profile.background),
			edgeFile = Media:Fetch("border", profile.border),
			tile = doTile,
			tileSize = profile.tileSize,
			edgeSize = profile.edgeSize,
			insets = {left = profile.inset, right = profile.inset, top = profile.inset, bottom = profile.inset}
		})
		local cbackdrop = profile.backgroundColor
		frame:SetBackdropColor(cbackdrop.r, cbackdrop.g, cbackdrop.b, cbackdrop.a)

		local cborder = profile.borderColor
		frame:SetBackdropBorderColor(cborder.r, cborder.g, cborder.b, cborder.a)
	end
end

function mod:GetOptions()
	return options
end

function mod:SetAnchors(frame, fix)
	local p = borderOwner[frame]
	if not p then return end
	frame:ClearAllPoints()
	if fix then
		frame:SetPoint("TOPLEFT", p, "TOPLEFT", -5, 30)
		frame:SetPoint("TOPRIGHT", p, "TOPRIGHT", 5, 30)
		frame:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", -5, -10)
		frame:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 5, -10)
	else
		frame:SetPoint("TOPLEFT", p, "TOPLEFT", -5, 5)
		frame:SetPoint("TOPRIGHT", p, "TOPRIGHT", 5, 5)
		frame:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", -5, -10)
		frame:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 5, -10)
	end
end

function mod:Info()
	return L["Gives you finer control over the chat frame's background and border colors"]
end
