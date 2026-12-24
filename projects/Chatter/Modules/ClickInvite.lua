local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local mod = Chatter:NewModule("Invite Links", "AceHook-3.0","AceEvent-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)

mod.modName = L["Invite Links"]
mod.toggleLabel = L["Invite Links"]

local gsub = string.gsub
local ipairs = ipairs
local fmt = string.format
local sub = string.sub
local InviteUnit = C_PartyInfo and C_PartyInfo.InviteUnit or _G.InviteUnit
local next = next
local type = type
local IsAltKeyDown = IsAltKeyDown
local match = string.match

local options = {
	addWord = {
		type = "input",
		name = L["Add Word"],
		desc = L["Add word to your invite trigger list"],
		get = function() end,
		set = function(info, v)
			mod.db.profile.words[v:lower()] = v
		end
	},
	removeWord = {
		type = "select",
		name = L["Remove Word"],
		desc = L["Remove a word from your invite trigger list"],
		get = function() end,
		set = function(info, v)
			mod.db.profile.words[v:lower()] = nil
		end,
		values = function() return mod.db.profile.words end,
		confirm = function(info, v) return (L["Remove this word from your trigger list?"]) end
	},
	altClick = {
		type = "toggle",
		name = L["Alt-click name to invite"],
		width = "double",
		desc = L["Lets you alt-click player names to invite them to your party."],
		get = function() return mod.db.profile.altClickToInvite end,
		set = function(i, v) mod.db.profile.altClickToInvite = v end
	}
}

local defaults = {
	profile = {
		words = {},
		altClickToInvite = true
	}
}

local words

local filterEvents = {
	"CHAT_MSG_SAY",
	"CHAT_MSG_CHANNEL",
	"CHAT_MSG_WHISPER",
	"CHAT_MSG_OFFICER",
	"CHAT_MSG_GUILD",
}

local style = "|cffffffff|Hinvite:%s|h[%s]|h|r"
local currentSender
local linkMatched

local function addLinks(m, t, p)
	if words and words[t:lower()] and p ~= "_" then
		linkMatched = true
		return fmt(style, currentSender, t) .. p
	end
	return m
end

local function replaceOutsideLinks(text)
	if not text:find("|H", 1, true) then
		return gsub(text, "(([%w\128-\255]+)(.?))", addLinks)
	end
	local out = {}
	local pos = 1
	local len = #text
	while pos <= len do
		local s, e = text:find("|H.-|h.-|h", pos)
		if s then
			if s > pos then
				out[#out + 1] = gsub(sub(text, pos, s - 1), "(([%w\128-\255]+)(.?))", addLinks)
			end
			out[#out + 1] = sub(text, s, e)
			pos = e + 1
		else
			out[#out + 1] = gsub(sub(text, pos), "(([%w\128-\255]+)(.?))", addLinks)
			break
		end
	end
	return table.concat(out)
end

local function filterMessage(frame, event, msg, sender, ...)
	if not words or not msg or not sender or Chatter.IsSecretValue(msg) or Chatter.IsSecretValue(sender) then
		return false
	end
	if type(msg) ~= "string" or type(sender) ~= "string" or sender == "" then
		return false
	end
	currentSender = sender
	linkMatched = false
	local newMsg = replaceOutsideLinks(msg)
	if linkMatched then
		return false, newMsg, sender, ...
	end
	return false
end

function mod:OnInitialize()
	self.db = Chatter.db:RegisterNamespace(self:GetName(), defaults)
end

function mod:OnEnable()
	words = self.db.profile.words
	if not next(words) then
		words[L["invite"]] = L["invite"]
		words[L["inv"]] = L["inv"]
	end
	for _, event in ipairs(filterEvents) do
		Chatter.AddMessageEventFilter(event, filterMessage)
	end
	if _G.SetItemRef then
		self:SecureHook("SetItemRef", "OnSetItemRef")
	elseif _G.ChatFrame_OnHyperlinkShow then
		self:RawHook("ChatFrame_OnHyperlinkShow", true)
	end
end

function mod:OnDisable()
	for _, event in ipairs(filterEvents) do
		Chatter.RemoveMessageEventFilter(event, filterMessage)
	end
end

function mod:OnSetItemRef(linkData, link, button)
	if not self:IsEnabled() or not linkData or Chatter.IsSecretValue(linkData) or type(linkData) ~= "string" then
		return
	end
	local linkType = sub(linkData, 1, 6)
	if IsAltKeyDown() and linkType == "player" and self.db.profile.altClickToInvite then
		local name = match(linkData, "player:([^:]+)")
		if name and name ~= "" then
			InviteUnit(name)
		end
	elseif linkType == "invite" then
		local name = sub(linkData, 8)
		if name and name ~= "" then
			InviteUnit(name)
		end
	end
end

function mod:ChatFrame_OnHyperlinkShow(frame, linkData, link, button)
	if not linkData or Chatter.IsSecretValue(linkData) then
		return self.hooks["ChatFrame_OnHyperlinkShow"](frame, linkData, link, button)
	end
	local linkType = sub(linkData, 1, 6)

	if IsAltKeyDown() and linkType == "player" and self.db.profile.altClickToInvite then
		local name = match(linkData, "player:([^:]+)")
		InviteUnit(name)
		return nil
	elseif linkType == "invite" then
		local name = sub(linkData, 8)
		InviteUnit(name)
		return nil
	else
		return self.hooks["ChatFrame_OnHyperlinkShow"](frame, linkData, link, button)
	end
end

function mod:Info()
	return L["Gives you more flexibility in how you invite people to your group."]
end

function mod:GetOptions()
	return options
end
