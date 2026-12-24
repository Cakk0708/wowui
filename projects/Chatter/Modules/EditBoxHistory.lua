local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local mod = Chatter:NewModule("Editbox History", "AceHook-3.0" )
local L = LibStub("AceLocale-3.0"):GetLocale(addon)

mod.modName = L["Edit Box History"]
mod.toggleLabel = L["Edit Box History"]

local history, enabled
local defaults = { realm = { history = { } } }

function mod:OnInitialize()
	self.db = Chatter.db:RegisterNamespace("Editbox History", defaults)
	history = self.db.realm.history
end

function mod:OnEnable()
	local editbox = DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox
	if not editbox then return end
	if not self:IsHooked(editbox, "AddHistoryLine") then
		self:SecureHook(editbox, "AddHistoryLine")
	end
	-- Keeping state if we're enabled or not
	enabled = false
	for _, line in ipairs( history ) do
		if type(line) == "string" then
			editbox:AddHistoryLine( line )
		end
	end
	enabled = true
end

function mod:AddHistoryLine( object, line )
	-- While in 'OnEnable' this code just returns
	if not self:IsEnabled() or not enabled then return end
	if not line or type(line) ~= "string" or Chatter.IsSecretValue(line) then return end

	local history = history
	tinsert( history, line )

	-- clear out the excess values
	local maxLines = object.GetHistoryLines and object:GetHistoryLines() or 32
	for i=1, #history - maxLines do
		tremove( history, 1 )
	end
end

function mod:Info()
	return L["Remembers the history of the editbox across sessions."]
end
