local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local mod = Chatter:NewModule("Tell Target (/tt)", "AceHook-3.0", "AceEvent-3.0", "AceConsole-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)

mod.modName = L["Tell Target (/tt)"]
mod.toggleLabel = L["Tell Target (/tt)"]

local UnitIsPlayer = _G.UnitIsPlayer
local UnitCanAssist = _G.UnitCanAssist
local UnitIsCharmed = _G.UnitIsCharmed
local UnitIsSameServer = _G.UnitIsSameServer
local UnitName = _G.UnitName

local gsub = _G.string.gsub

function mod:OnEnable()
	for i = 1, NUM_CHAT_WINDOWS do
		local eb = _G["ChatFrame" .. i .. "EditBox"]
		if eb then
			self:SecureHookScript(eb, "OnTextChanged")
		end
	end
	if not self.slashCommandRegistered then
		self:RegisterChatCommand("tt", "SendChatMessage")
		self.slashCommandRegistered = true
	end
end

function mod:OnTextChanged(obj)
	local text = obj:GetText()
	if Chatter.IsSecretValue(text) or type(text) ~= "string" then return end
	if text:sub(1, 4) == "/tt " then
		self:TellTarget(obj.chatFrame, text:sub(5))
	end
end

function mod:TellTarget(frame, msg)
	local unitname, realm
	if UnitIsPlayer("target") then
		unitname, realm = UnitName("target")
		if unitname then unitname = gsub(unitname, " ", "") end
		if realm then
			-- Since sometimes when using UnitName on people from your realm
			-- that aren't in your zone you get a empty string instead of nil
			-- we need an aditional check.
			if strlen(realm) > 2 then
				unitname = unitname .. "-" .. gsub(realm, " ", "")
			end
		end
	end
	local sendTell = (ChatFrameUtil and ChatFrameUtil.SendTell) or _G.ChatFrame_SendTell
	if sendTell then
		sendTell((unitname or "InvalidTarget"), frame)
	end
	local eb = frame and _G[frame:GetName() .. "EditBox"]
	if eb then
		eb:SetText(msg)
	end
end

function mod:Info()
	return L["Enables the /tt command to send a tell to your target."]
end

function mod:SendChatMessage(input)
	if UnitIsPlayer("target") and (UnitCanAssist("player", "target") or UnitIsCharmed("target")) then
		local unitname, realm = UnitName("target")
		if unitname then
			unitname = gsub(unitname, " ", "")
			if realm and strlen(realm) > 2 then
				unitname = unitname .. "-" .. gsub(realm, " ", "")
			end
			Chatter.SendChatMessage(input, "WHISPER", nil, unitname)
		end
	end
end

