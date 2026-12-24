local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local mod = Chatter:NewModule("Group Say (/gr)", "AceHook-3.0", "AceConsole-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)

mod.modName = L["Group Say (/gr)"]
mod.toggleLabel = L["Group Say (/gr)"]

local IsInInstance = _G.IsInInstance
local IsInRaid = _G.IsInRaid
local IsInGroup = _G.IsInGroup

function mod:Decorate(frame)
	local eb = _G[frame:GetName().."EditBox"]
	if eb then
		self:SecureHookScript(eb, "OnTextChanged")
	end
end

function mod:OnEnable()
	for i = 1, NUM_CHAT_WINDOWS do
		local eb = _G["ChatFrame" .. i .. "EditBox"]
		if eb then
			self:SecureHookScript(eb, "OnTextChanged")
		end
	end
	for index,name in ipairs(self.TempChatFrames) do
		local cf = _G[name.."EditBox"]
		if cf then
			self:SecureHookScript(cf, "OnTextChanged")
		end
	end

	if not self.slashCommandRegistered then
		self:RegisterChatCommand("gr", "SendChatMessage")
		self.slashCommandRegistered = true
	end
end

function mod:OnTextChanged(obj)
	local text = obj:GetText()
	if Chatter.IsSecretValue(text) or type(text) ~= "string" then return end
	if text:sub(1, 4) == "/gr " then
		obj:SetText(self:GetGroupDistribution(true) .. text:sub(5));
		ChatEdit_ParseText(obj, 0)
	end
end

function mod:SendChatMessage(input)
	Chatter.SendChatMessage(input, self:GetGroupDistribution())
end

function mod:GetGroupDistribution(slash)
	if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
		return slash and "/i " or "INSTANCE_CHAT"
	elseif IsInRaid(LE_PARTY_CATEGORY_HOME) then
		return slash and "/ra " or "RAID"
	elseif IsInGroup(LE_PARTY_CATEGORY_HOME) then
		return slash and "/p " or "PARTY"
	else
		return slash and "/s " or "SAY"
	end
end

function mod:Info()
	return L["Provides a /gr slash command to let you speak in your group (raid, party, or battleground) automatically."]
end
