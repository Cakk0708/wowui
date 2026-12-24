local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon, true)
-- Do not RawHook ChatFrame1.AddMessage at file load time on Forever.
if Chatter and Chatter.IsForever() then return end

local frame = CreateFrame("Frame")

LibStub("AceHook-3.0"):Embed(frame)

local strmatch = strmatch

-- GUILD_MOTD_TEMPLATE = "Guild Message of the Day: %s"; -- %s is the guild MOTD

local pattern = (GUILD_MOTD_TEMPLATE or "Guild Message of the Day: %s"):
	gsub("[-%%+*.()%[%]]", "%%%1"):
	gsub("%%%%s", "(.+)")

local issecretvalue = _G.issecretvalue
local function isSecret(val)
	if type(issecretvalue) == "function" then
		local ok, res = pcall(issecretvalue, val)
		if ok and res then return true end
	end
	return false
end

local gmotdData

function frame:AddMessage(frame, text, ...)
	local gmotd
	if text and not isSecret(text) then
		gmotd = strmatch(text, pattern)
	end
	if gmotd then
		gmotdData = text
		self:UnhookAll()
	else
		return self.hooks[frame].AddMessage(frame, text, ...)
	end
end

if ChatFrame1 then
	frame:RawHook(ChatFrame1, "AddMessage", true)
end

local delay=10
frame:SetScript("OnUpdate", function(self, expired)
	delay=delay-expired
	if delay<0 then
		self:UnhookAll()
		self:Hide()
		if gmotdData then
			local r,g,b = GetMessageTypeColor("GUILD")
			ChatFrame1:AddMessage(gmotdData, r, g, b)
			gmotdData=nil
		end
	end
end)
