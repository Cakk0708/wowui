local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local mod = Chatter:NewModule("Sticky Channels")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)

mod.modName = L["Sticky Channels"]
mod.toggleLabel = L["Sticky Channels"]

local pairs = _G.pairs

local channels = {
	SAY = L["Say"],
	EMOTE = L["Emote"],
	YELL = L["Yell"],
	OFFICER = L["Officer"],
	RAID_WARNING = L["Raid Warning"],
	WHISPER = L["Whisper"],
	BN_WHISPER = L["RealID Whisper"],
	CHANNEL = L["Custom channels"]
}

local options = {}
local defaults = {profile = {}}

function mod:OnInitialize()
	self.db = Chatter.db:RegisterNamespace("StickyChannels", defaults)
	for k, v in pairs(channels) do
		defaults.profile[k] = true
		options[k] = {
			type = "toggle",
			name = v,
			desc = (L["Make %s sticky"]):format(v),
			get = function() return mod.db.profile[k] end,
			set = function(info, v)
				mod.db.profile[k] = v
				if ChatTypeInfo[k] then
					ChatTypeInfo[k].sticky = v and 1 or 0
				end
			end
		}
	end
end

function mod:OnEnable()
	for k, v in pairs(channels) do
		if ChatTypeInfo[k] then
			ChatTypeInfo[k].sticky = self.db.profile[k] and 1 or 0
		end
	end
end

function mod:OnDisable()
	for _, k in ipairs({"EMOTE", "YELL", "OFFICER", "RAID_WARNING", "WHISPER", "CHANNEL", "BN_WHISPER"}) do
		if ChatTypeInfo[k] then
			ChatTypeInfo[k].sticky = 0
		end
	end
end

function mod:GetOptions()
	return options
end

function mod:Info()
	return L["Makes channels you select sticky."]
end
