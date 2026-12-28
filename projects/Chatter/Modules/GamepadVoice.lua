local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):GetAddon(addon)
local mod = Chatter:NewModule("Gamepad Voice Input", "AceHook-3.0", "AceEvent-3.0", "AceConsole-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)
local Media = LibStub("LibSharedMedia-3.0", true)
local AceConfigDialog = LibStub("AceConfigDialog-3.0", true)

mod.modName = L["Gamepad Voice Input"]
mod.toggleLabel = L["Gamepad Voice Input"]

_G.BINDING_HEADER_CHATTER_VOICE_HEADER = "Chatter"
_G.BINDING_NAME_CHATTER_VOICE_INPUT = L["Open/Focus Gamepad Voice Input"]

local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local InCombatLockdown = _G.InCombatLockdown
local GetTime = _G.GetTime
local IsInRaid = _G.IsInRaid
local IsInGroup = _G.IsInGroup
local IsInGuild = _G.IsInGuild
local UnitExists = _G.UnitExists
local UnitIsPlayer = _G.UnitIsPlayer
local UnitIsFriend = _G.UnitIsFriend
local GetUnitName = _G.GetUnitName
local GetChannelList = _G.GetChannelList
local GetChatWindowInfo = _G.GetChatWindowInfo
local GetChatWindowMessages = _G.GetChatWindowMessages
local ChatTypeInfo = _G.ChatTypeInfo
local GameTooltip = _G.GameTooltip
local RegisterStateDriver = _G.RegisterStateDriver

local MAX_WHISPER_TARGETS = 6
local MAX_SENT_HISTORY = 10
local ACTION_DEBOUNCE_SEC = 0.06

local TRIGGER_KEY_VALUES = {
	PADRSTICK = L["Right Stick Hold (R3)"],
	PADLSTICK = L["Left Stick Hold (L3)"],
	PADBACK = L["View / Select Button"],
	NONE = L["Disabled (Use WoW Keybindings)"],
}

local ATTACH_VALUES = {
	BOTTOM = L["Chat Window Bottom"],
	TOP = L["Chat Window Top"],
	FREE = L["Free-floating"],
}

local defaults = {
	profile = {
		autoBindTrigger = true,
		triggerKey = "PADRSTICK",
		attach = "BOTTOM",
		showCornerIcon = true,
		syncTabChannel = true,
		appendOnRehold = false,
		smartChannelFilter = true,
		includeCustomChannels = true,
		rememberLastChannel = true,
		lastChannelKey = "AUTO",
		fontSize = 15,
		freeWidth = 460,
		point = "BOTTOMLEFT",
		relPoint = "BOTTOMLEFT",
		offsetX = 24,
		offsetY = 140,
	}
}

-- Internal state (never written onto Blizzard frames)
local isOpen = false
local isHoldingPTT = false
local isSending = false
local closeEpoch = 0
local pendingTriggerSync = false
local pendingModalClear = false
local currentChannelKey = "AUTO"
local dockedChatFrame = nil
local recentWhispers = {}
local whisperCursor = 1
local sentHistory = {}
local historyCursor = 0
local lastActionTime = {}

local voiceFrame = nil
local editBox = nil
local channelBtn = nil
local channelLabel = nil
local statusLabel = nil
local placeholderLabel = nil
local hintStrip = nil
local hintLabel = nil

local cornerButtons = {}
local frameToCornerBtn = {}
local cornerBtnOwner = {}

local triggerHandler = nil
local modalHandler = nil
local proxiesCreated = false

local MIC_ICON_TEXTURE = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(6673))
	or [[Interface\Icons\INV_Misc_Horn_01]]

local function nowTime()
	return (GetTime and GetTime()) or 0
end

local function inCombat()
	if InCombatLockdown then
		local ok, res = pcall(InCombatLockdown)
		if ok and res then return true end
	end
	return false
end

local function trimText(s)
	if type(s) ~= "string" then return "" end
	return (s:match("^%s*(.-)%s*$")) or ""
end

local function debounced(actionName)
	local t = nowTime()
	local prev = lastActionTime[actionName] or 0
	if (t - prev) < ACTION_DEBOUNCE_SEC then
		return false
	end
	lastActionTime[actionName] = t
	return true
end

local function getActiveChatFrame()
	local cf = _G.SELECTED_CHAT_FRAME or _G.DEFAULT_CHAT_FRAME or _G.ChatFrame1
	if cf and Chatter.IsCombatLog(cf) then
		cf = _G.DEFAULT_CHAT_FRAME or _G.ChatFrame1
	end
	return cf
end

local function isInstanceGroup()
	if not IsInGroup then return false end
	local cat = _G.LE_PARTY_CATEGORY_INSTANCE
	if cat then
		local ok, res = pcall(IsInGroup, cat)
		if ok and res then return true end
	end
	return false
end

local function isHomeRaid()
	if not IsInRaid then return false end
	local cat = _G.LE_PARTY_CATEGORY_HOME
	if cat then
		local ok, res = pcall(IsInRaid, cat)
		if ok then return res and true or false end
	end
	return IsInRaid() and true or false
end

local function isHomeParty()
	if not IsInGroup then return false end
	local cat = _G.LE_PARTY_CATEGORY_HOME
	if cat then
		local ok, res = pcall(IsInGroup, cat)
		if ok then return (res and not isHomeRaid()) and true or false end
	end
	return (IsInGroup() and not (IsInRaid and IsInRaid())) and true or false
end

local function getFriendlyPlayerTargetName()
	if not (UnitExists and UnitIsPlayer and GetUnitName) then return nil end
	local okEx, ex = pcall(UnitExists, "target")
	if not okEx or not ex or Chatter.IsSecretValue(ex) then return nil end
	local okPl, isPl = pcall(UnitIsPlayer, "target")
	if not okPl or not isPl or Chatter.IsSecretValue(isPl) then return nil end
	if UnitIsFriend then
		local okFr, isFr = pcall(UnitIsFriend, "player", "target")
		if okFr and not Chatter.IsSecretValue(isFr) and not isFr then
			return nil
		end
	end
	local okName, name = pcall(GetUnitName, "target", true)
	if not okName or Chatter.IsSecretValue(name) or type(name) ~= "string" or name == "" then
		return nil
	end
	return name
end

local function recordRecentWhisper(author)
	if Chatter.IsSecretValue(author) or type(author) ~= "string" or author == "" then
		return
	end
	for i = #recentWhispers, 1, -1 do
		if recentWhispers[i] == author then
			table.remove(recentWhispers, i)
		end
	end
	table.insert(recentWhispers, 1, author)
	while #recentWhispers > MAX_WHISPER_TARGETS do
		table.remove(recentWhispers)
	end
	whisperCursor = 1
end

local function getChatTypeColor(chatType)
	local info = ChatTypeInfo and chatType and ChatTypeInfo[chatType]
	if info and type(info.r) == "number" and type(info.g) == "number" and type(info.b) == "number" then
		return info.r, info.g, info.b
	end
	return 0.35, 0.85, 1.0
end

local function resolveAutoDistribution()
	if isInstanceGroup() then
		return "INSTANCE_CHAT", "副本"
	elseif isHomeRaid() then
		return "RAID", "团队"
	elseif isHomeParty() then
		return "PARTY", "小队"
	elseif IsInGuild and IsInGuild() then
		return "GUILD", "公会"
	end
	return "SAY", "说"
end

-- Infer preferred channel from the currently selected Chatter chat window tab
local function detectChatFrameChannelKey(cf)
	if not cf then return nil end
	local cType = cf.chatType
	local cTarget = cf.chatTarget
	if not Chatter.IsSecretValue(cType) and not Chatter.IsSecretValue(cTarget) then
		if (cType == "WHISPER" or cType == "BN_WHISPER") and type(cTarget) == "string" and cTarget ~= "" then
			recordRecentWhisper(cTarget)
			return "WHISPER_REPLY"
		end
	end

	local id = cf.GetID and cf:GetID()
	if not id or Chatter.IsSecretValue(id) or type(id) ~= "number" or id <= 2 then
		return nil
	end

	if GetChatWindowInfo then
		local ok, tabName = pcall(GetChatWindowInfo, id)
		if ok and not Chatter.IsSecretValue(tabName) and type(tabName) == "string" then
			local low = tabName:lower()
			if low:find("公会", 1, true) or low:find("guild", 1, true) then
				if IsInGuild and IsInGuild() then return "GUILD" end
			elseif low:find("小队", 1, true) or low:find("队伍", 1, true) or low:find("party", 1, true) then
				if IsInGroup and IsInGroup() then return "PARTY" end
			elseif low:find("团队", 1, true) or low:find("raid", 1, true) then
				if IsInRaid and IsInRaid() then return "RAID" end
			elseif low:find("密语", 1, true) or low:find("whisper", 1, true) then
				if #recentWhispers > 0 then return "WHISPER_REPLY" end
			end
		end
	end

	if GetChatWindowMessages then
		local ok, groups = pcall(function() return { GetChatWindowMessages(id) } end)
		if ok and type(groups) == "table" and #groups > 0 and #groups <= 4 then
			local hasGuild, hasParty, hasRaid, hasSay = false, false, false, false
			for _, g in ipairs(groups) do
				if not Chatter.IsSecretValue(g) and type(g) == "string" then
					if g == "GUILD" or g == "OFFICER" then hasGuild = true
					elseif g == "PARTY" or g == "PARTY_LEADER" then hasParty = true
					elseif g == "RAID" or g == "RAID_LEADER" then hasRaid = true
					elseif g == "SAY" then hasSay = true end
				end
			end
			if hasGuild and not hasSay and (IsInGuild and IsInGuild()) then return "GUILD" end
			if hasRaid and not hasSay and (IsInRaid and IsInRaid()) then return "RAID" end
			if hasParty and not hasSay and (IsInGroup and IsInGroup()) then return "PARTY" end
		end
	end
	return nil
end

function mod:BuildChannelList()
	local profile = self.db and self.db.profile or defaults.profile
	local smart = profile.smartChannelFilter ~= false
	local list = {}

	local autoType, autoShort = resolveAutoDistribution()
	table.insert(list, {
		key = "AUTO",
		chatType = autoType,
		label = "[" .. autoShort .. "·智能]",
	})

	local targetPlayer = getFriendlyPlayerTargetName()
	if targetPlayer then
		table.insert(list, {
			key = "WHISPER_TARGET",
			chatType = "WHISPER",
			target = targetPlayer,
			label = "[密语 → " .. targetPlayer .. "]",
		})
	end

	if #recentWhispers > 0 then
		if whisperCursor < 1 or whisperCursor > #recentWhispers then
			whisperCursor = 1
		end
		local replyTarget = recentWhispers[whisperCursor]
		local suffix = (#recentWhispers > 1) and string.format(" %d/%d", whisperCursor, #recentWhispers) or ""
		table.insert(list, {
			key = "WHISPER_REPLY",
			chatType = "WHISPER",
			target = replyTarget,
			label = "[回复 → " .. replyTarget .. suffix .. "]",
		})
	end

	if not smart or isHomeParty() or (IsInGroup and IsInGroup()) then
		table.insert(list, { key = "PARTY", chatType = "PARTY", label = "[小队]" })
	end
	if not smart or isHomeRaid() or (IsInRaid and IsInRaid()) then
		table.insert(list, { key = "RAID", chatType = "RAID", label = "[团队]" })
	end
	if isInstanceGroup() then
		table.insert(list, { key = "INSTANCE_CHAT", chatType = "INSTANCE_CHAT", label = "[副本]" })
	end
	if not smart or (IsInGuild and IsInGuild()) then
		table.insert(list, { key = "GUILD", chatType = "GUILD", label = "[公会]" })
	end

	table.insert(list, { key = "SAY", chatType = "SAY", label = "[说]" })
	table.insert(list, { key = "YELL", chatType = "YELL", label = "[大喊]" })

	if profile.includeCustomChannels ~= false and GetChannelList then
		local ok, raw = pcall(function() return { GetChannelList() } end)
		if ok and type(raw) == "table" then
			local step = (type(raw[3]) == "boolean") and 3 or 2
			for i = 1, #raw, step do
				local id = raw[i]
				local cname = raw[i + 1]
				local disabled = (step == 3) and raw[i + 2] or false
				if not disabled
					and not Chatter.IsSecretValue(id)
					and not Chatter.IsSecretValue(cname)
					and type(id) == "number"
					and type(cname) == "string"
					and cname ~= "" then
					table.insert(list, {
						key = "CHANNEL:" .. tostring(id),
						chatType = "CHANNEL",
						target = id,
						label = string.format("[%d.%s]", id, cname),
					})
				end
			end
		end
	end

	return list
end

function mod:ResolveCurrentEntry()
	local list = self:BuildChannelList()
	for i, entry in ipairs(list) do
		if entry.key == currentChannelKey then
			return entry, i, list
		end
	end
	currentChannelKey = list[1].key
	return list[1], 1, list
end

function mod:UpdateVisualState(customStatus)
	if not voiceFrame then return end
	local entry = self:ResolveCurrentEntry()
	local r, g, b = getChatTypeColor(entry.chatType)

	if channelLabel then
		channelLabel:SetText(entry.label .. "：")
		channelLabel:SetTextColor(math.min(1, r + 0.12), math.min(1, g + 0.12), math.min(1, b + 0.12))
	end
	if channelBtn and channelLabel and channelLabel.GetStringWidth then
		local w = math.max(54, math.min(210, (channelLabel:GetStringWidth() or 54) + 8))
		channelBtn:SetWidth(w)
	end

	if isHoldingPTT then
		voiceFrame:SetBackdropBorderColor(1.0, 0.32, 0.32, 0.98)
	else
		voiceFrame:SetBackdropBorderColor(
			math.max(0.28, r * 0.92),
			math.max(0.28, g * 0.92),
			math.max(0.28, b * 0.92),
			0.92
		)
	end

	local curText = ""
	if editBox and editBox.GetText then
		local t = editBox:GetText()
		if not Chatter.IsSecretValue(t) and type(t) == "string" then
			curText = t
		end
	end

	if placeholderLabel then
		if curText == "" then
			if isHoldingPTT then
				placeholderLabel:SetText("|cffff6666● 正在录音，说完松开 R3 自动上屏…|r")
			else
				placeholderLabel:SetText("按住右摇杆 R3 说话，松手自动粘贴到这里…")
			end
			placeholderLabel:Show()
		else
			placeholderLabel:Hide()
		end
	end

	if statusLabel then
		if customStatus and customStatus ~= "" then
			statusLabel:SetText(customStatus)
		elseif isHoldingPTT then
			statusLabel:SetText("|cffff5555● 聆听中|r")
		elseif curText == "" then
			statusLabel:SetText("|cff7799bbR3语音|r")
		else
			local charLen = #(curText:gsub("[\128-\191]", ""))
			statusLabel:SetText(string.format("|cff66ee88%d字|r", charLen))
		end
	end
end

--------------------------------------------------------------------------------
-- Secure GamePad Binding Handlers (Zero-Taint, Atomic Combat Release)
--------------------------------------------------------------------------------
local function createProxyButton(name, clicks, fn)
	local btn = CreateFrame("Button", name, UIParent)
	btn:RegisterForClicks(unpack(clicks))
	btn:SetScript("OnClick", fn)
	return btn
end

function mod:EnsureSecureBindings()
	if proxiesCreated or not CreateFrame then return end
	if inCombat() then
		pendingTriggerSync = true
		return
	end

	-- Supports Press-and-Hold (AnyDown + AnyUp) on R3!
	createProxyButton("ChatterVoiceToggleProxy", { "AnyDown", "AnyUp" }, function(_, _, down)
		if down == false then
			mod:OnGamepadTriggerUp()
		else
			mod:OnGamepadTriggerDown()
		end
	end)
	createProxyButton("ChatterVoiceActSend", { "AnyDown" }, function()
		if debounced("SEND") then mod:SendCurrentText() end
	end)
	createProxyButton("ChatterVoiceActCancel", { "AnyDown" }, function()
		if debounced("CANCEL") then mod:CloseVoiceBar() end
	end)
	createProxyButton("ChatterVoiceActNextChan", { "AnyDown" }, function()
		if debounced("NEXT_CHAN") then mod:CycleChannel(1) end
	end)
	createProxyButton("ChatterVoiceActPrevChan", { "AnyDown" }, function()
		if debounced("PREV_CHAN") then mod:CycleChannel(-1) end
	end)
	createProxyButton("ChatterVoiceActClear", { "AnyDown" }, function()
		if debounced("CLEAR") then mod:ClearCurrentText() end
	end)
	createProxyButton("ChatterVoiceActUp", { "AnyDown" }, function()
		if debounced("CTX_UP") then mod:CycleContextUpDown(-1) end
	end)
	createProxyButton("ChatterVoiceActDown", { "AnyDown" }, function()
		if debounced("CTX_DOWN") then mod:CycleContextUpDown(1) end
	end)

	triggerHandler = CreateFrame("Frame", "ChatterVoiceTriggerHandler", UIParent, "SecureHandlerStateTemplate")
	triggerHandler:SetAttribute("toggle_btn", "ChatterVoiceToggleProxy")
	triggerHandler:SetAttribute("trigger_key", "NONE")
	triggerHandler:SetAttribute("_onstate-combat", [[
		if newstate == "on" then
			self:ClearBindings()
		else
			local k = self:GetAttribute("trigger_key")
			local b = self:GetAttribute("toggle_btn")
			if k and k ~= "" and k ~= "NONE" and b then
				self:SetBindingClick(true, k, b, "LeftButton")
			else
				self:ClearBindings()
			end
		end
	]])
	if RegisterStateDriver then
		RegisterStateDriver(triggerHandler, "combat", "[combat] on; [overridebar][vehicleui][possessbar] on; off")
	end

	modalHandler = CreateFrame("Frame", "ChatterVoiceModalHandler", UIParent, "SecureHandlerStateTemplate")
	modalHandler:SetAttribute("_onstate-combat", [[
		if newstate == "on" then
			self:ClearBindings()
		end
	]])
	if RegisterStateDriver then
		RegisterStateDriver(modalHandler, "combat", "[combat] on; off")
	end

	proxiesCreated = true
end

function mod:SyncTriggerBinding()
	self:EnsureSecureBindings()
	if not triggerHandler then return end
	if inCombat() then
		pendingTriggerSync = true
		return
	end
	pendingTriggerSync = false

	local profile = self.db and self.db.profile or defaults.profile
	local key = "NONE"
	if self:IsEnabled() and profile.autoBindTrigger ~= false and type(profile.triggerKey) == "string" then
		key = profile.triggerKey
	end

	triggerHandler:SetAttribute("trigger_key", key)
	triggerHandler:Execute([[
		self:ClearBindings()
		local k = self:GetAttribute("trigger_key")
		local b = self:GetAttribute("toggle_btn")
		if k and k ~= "" and k ~= "NONE" and b then
			self:SetBindingClick(true, k, b, "LeftButton")
		end
	]])
end

function mod:ApplyModalBindings()
	self:EnsureSecureBindings()
	if not modalHandler or inCombat() then return end
	modalHandler:Execute([[
		self:ClearBindings()
		self:SetBindingClick(true, "PAD1", "ChatterVoiceActSend", "LeftButton")
		self:SetBindingClick(true, "PAD2", "ChatterVoiceActCancel", "LeftButton")
		self:SetBindingClick(true, "PAD3", "ChatterVoiceActNextChan", "LeftButton")
		self:SetBindingClick(true, "PAD4", "ChatterVoiceActClear", "LeftButton")
		self:SetBindingClick(true, "PADLSHOULDER", "ChatterVoiceActPrevChan", "LeftButton")
		self:SetBindingClick(true, "PADRSHOULDER", "ChatterVoiceActNextChan", "LeftButton")
		self:SetBindingClick(true, "PADDUP", "ChatterVoiceActUp", "LeftButton")
		self:SetBindingClick(true, "PADDDOWN", "ChatterVoiceActDown", "LeftButton")
	]])
end

function mod:ClearModalBindings()
	if not modalHandler then return end
	if inCombat() then
		pendingModalClear = true
		return
	end
	pendingModalClear = false
	modalHandler:Execute([[ self:ClearBindings() ]])
end

--------------------------------------------------------------------------------
-- Docked Chatter Chat Window Input Bar & Corner Microphone Icon (Zero-Taint)
--------------------------------------------------------------------------------
function mod:HandlePadKeyDown(button)
	if not isOpen then return false end
	local profile = self.db and self.db.profile or defaults.profile
	local trig = profile.triggerKey or "PADRSTICK"

	if button == "PAD1" then
		if debounced("SEND") then self:SendCurrentText() end
		return true
	elseif button == "PAD2" then
		if debounced("CANCEL") then self:CloseVoiceBar() end
		return true
	elseif button == "PAD3" or button == "PADRSHOULDER" then
		if debounced("NEXT_CHAN") then self:CycleChannel(1) end
		return true
	elseif button == "PADLSHOULDER" then
		if debounced("PREV_CHAN") then self:CycleChannel(-1) end
		return true
	elseif button == "PAD4" then
		if debounced("CLEAR") then self:ClearCurrentText() end
		return true
	elseif button == "PADDUP" then
		if debounced("CTX_UP") then self:CycleContextUpDown(-1) end
		return true
	elseif button == "PADDDOWN" then
		if debounced("CTX_DOWN") then self:CycleContextUpDown(1) end
		return true
	elseif trig ~= "NONE" and button == trig then
		self:OnGamepadTriggerDown()
		return true
	end
	return false
end

function mod:HandlePadKeyUp(button)
	if not isOpen then return false end
	local profile = self.db and self.db.profile or defaults.profile
	local trig = profile.triggerKey or "PADRSTICK"
	if trig ~= "NONE" and button == trig then
		self:OnGamepadTriggerUp()
		return true
	end
	return false
end

function mod:ResolveAttachMode()
	local profile = self.db and self.db.profile or defaults.profile
	local mode = profile.attach
	if mode == "TOP" or mode == "BOTTOM" or mode == "FREE" then
		return mode
	end
	-- Follow Chatter's EditBox module attach setting if configured
	local ebMod = Chatter:GetModule("Edit Box Polish", true)
	local ebAttach = ebMod and ebMod.db and ebMod.db.profile and ebMod.db.profile.attach
	if ebAttach == "TOP" then
		return "TOP"
	end
	return "BOTTOM"
end

function mod:ApplyFrameLayout(targetChatFrame)
	if not voiceFrame then return end
	local profile = self.db and self.db.profile or defaults.profile
	local cf = targetChatFrame or dockedChatFrame or getActiveChatFrame()
	dockedChatFrame = cf

	local attachMode = self:ResolveAttachMode()
	local fsize = math.max(12, math.min(24, tonumber(profile.fontSize) or 15))

	-- Match Chatter's Borders/Background style when available
	local bgTex = [[Interface\ChatFrame\ChatFrameBackground]]
	local edgeTex = [[Interface\Tooltips\UI-Tooltip-Border]]
	local bgR, bgG, bgB, bgA = 0.03, 0.05, 0.08, 0.94
	local bordersMod = Chatter:GetModule("Borders/Background", true)
	if Media and bordersMod and bordersMod.db and bordersMod.db.profile and bordersMod.db.profile.frames then
		local fcfg = bordersMod.db.profile.frames.FRAME_1
		if fcfg then
			bgTex = Media:Fetch("background", fcfg.background) or bgTex
			edgeTex = Media:Fetch("border", fcfg.border) or edgeTex
			if fcfg.backgroundColor then
				bgR = fcfg.backgroundColor.r or bgR
				bgG = fcfg.backgroundColor.g or bgG
				bgB = fcfg.backgroundColor.b or bgB
				bgA = math.max(0.88, fcfg.backgroundColor.a or bgA)
			end
		end
	end
	if voiceFrame.SetBackdrop then
		voiceFrame:SetBackdrop({
			bgFile = bgTex,
			edgeFile = edgeTex,
			tile = true, tileSize = 16, edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		voiceFrame:SetBackdropColor(bgR, bgG, bgB, bgA)
	end

	voiceFrame:ClearAllPoints()
	hintStrip:ClearAllPoints()

	if attachMode == "FREE" or not cf then
		local width = math.max(320, math.min(760, tonumber(profile.freeWidth) or 460))
		voiceFrame:SetSize(width, 32)
		voiceFrame:SetMovable(true)
		voiceFrame:SetPoint(
			profile.point or "BOTTOMLEFT",
			UIParent,
			profile.relPoint or "BOTTOMLEFT",
			tonumber(profile.offsetX) or 24,
			tonumber(profile.offsetY) or 140
		)
		hintStrip:SetPoint("TOPLEFT", voiceFrame, "BOTTOMLEFT", 2, -1)
		hintStrip:SetPoint("TOPRIGHT", voiceFrame, "BOTTOMRIGHT", -2, -1)
	elseif attachMode == "TOP" then
		voiceFrame:SetHeight(32)
		voiceFrame:SetMovable(false)
		voiceFrame:SetPoint("BOTTOMLEFT", cf, "TOPLEFT", -5, 28)
		voiceFrame:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", 5, 28)
		hintStrip:SetPoint("BOTTOMLEFT", voiceFrame, "TOPLEFT", 2, 1)
		hintStrip:SetPoint("BOTTOMRIGHT", voiceFrame, "TOPRIGHT", -2, 1)
	else
		-- Standard Chatter Chat Window bottom EditBox slot
		voiceFrame:SetHeight(32)
		voiceFrame:SetMovable(false)
		voiceFrame:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -5, -11)
		voiceFrame:SetPoint("TOPRIGHT", cf, "BOTTOMRIGHT", 5, -11)
		hintStrip:SetPoint("TOPLEFT", voiceFrame, "BOTTOMLEFT", 2, -1)
		hintStrip:SetPoint("TOPRIGHT", voiceFrame, "BOTTOMRIGHT", -2, -1)
	end

	local fontPath, _, fontFlags = (cf and cf.GetFont and cf:GetFont())
	if not fontPath and _G.ChatFontNormal then
		fontPath, _, fontFlags = _G.ChatFontNormal:GetFont()
	end
	if fontPath and editBox then
		pcall(editBox.SetFont, editBox, fontPath, fsize, fontFlags or "")
	end
	if fontPath and placeholderLabel then
		pcall(placeholderLabel.SetFont, placeholderLabel, fontPath, math.max(12, fsize - 1), fontFlags or "")
	end
	if fontPath and channelLabel then
		pcall(channelLabel.SetFont, channelLabel, fontPath, math.max(12, fsize - 1), fontFlags or "")
	end
end

function mod:EnsureVoiceFrame()
	if voiceFrame or not CreateFrame then return end

	local f = CreateFrame("Frame", "ChatterGamepadVoiceFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate")
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(frame)
		if mod:ResolveAttachMode() == "FREE" then
			frame:StartMoving()
		end
	end)
	f:SetScript("OnDragStop", function(frame)
		if mod:ResolveAttachMode() == "FREE" then
			frame:StopMovingOrSizing()
			local point, _, relPoint, x, y = frame:GetPoint(1)
			if mod.db and mod.db.profile and point then
				mod.db.profile.point = point
				mod.db.profile.relPoint = relPoint or point
				mod.db.profile.offsetX = math.floor((x or 0) + 0.5)
				mod.db.profile.offsetY = math.floor((y or 0) + 0.5)
			end
		end
	end)
	if f.EnableGamePadButton then
		pcall(f.EnableGamePadButton, f, true)
	end
	f:SetScript("OnGamePadButtonDown", function(_, button)
		mod:HandlePadKeyDown(button)
	end)
	f:SetScript("OnGamePadButtonUp", function(_, button)
		mod:HandlePadKeyUp(button)
	end)
	f:Hide()
	voiceFrame = f

	-- Inline channel prefix (just like Chatter's native "[小队]：" header inside EditBox)
	local cBtn = CreateFrame("Button", nil, f)
	cBtn:SetHeight(24)
	cBtn:SetPoint("LEFT", f, "LEFT", 8, 0)
	cBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	cBtn:SetScript("OnClick", function(_, mouseBtn)
		mod:CycleChannel(mouseBtn == "RightButton" and -1 or 1)
		if editBox and editBox.SetFocus then editBox:SetFocus() end
	end)
	local cTxt = cBtn:CreateFontString(nil, "OVERLAY", "ChatFontNormal")
	cTxt:SetPoint("LEFT", cBtn, "LEFT", 0, 0)
	cTxt:SetJustifyH("LEFT")
	channelBtn = cBtn
	channelLabel = cTxt

	-- Compact status indicator & close button on the right edge of the bar
	local closeBtn = CreateFrame("Button", nil, f)
	closeBtn:SetSize(18, 18)
	closeBtn:SetPoint("RIGHT", f, "RIGHT", -6, 0)
	local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	closeTxt:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
	closeTxt:SetText("|cff8899aa×|r")
	closeBtn:SetScript("OnEnter", function() closeTxt:SetText("|cffffffff×|r") end)
	closeBtn:SetScript("OnLeave", function() closeTxt:SetText("|cff8899aa×|r") end)
	closeBtn:SetScript("OnClick", function() mod:CloseVoiceBar() end)

	local sTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	sTxt:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
	sTxt:SetJustifyH("RIGHT")
	statusLabel = sTxt

	-- Inline EditBox occupying the exact chat input bar slot
	local eb = CreateFrame("EditBox", "ChatterGamepadVoiceEditBox", f)
	eb:SetPoint("LEFT", cBtn, "RIGHT", 2, 0)
	eb:SetPoint("RIGHT", sTxt, "LEFT", -6, 0)
	eb:SetHeight(24)
	eb:SetAutoFocus(false)
	eb:EnableMouse(true)
	eb:SetMaxLetters(255)
	if _G.ChatFontNormal then
		eb:SetFontObject(_G.ChatFontNormal)
	end
	if eb.EnableGamePadButton then
		pcall(eb.EnableGamePadButton, eb, true)
	end

	local ph = f:CreateFontString(nil, "OVERLAY", "ChatFontNormal")
	ph:SetPoint("LEFT", eb, "LEFT", 1, 0)
	ph:SetPoint("RIGHT", eb, "RIGHT", -2, 0)
	ph:SetJustifyH("LEFT")
	ph:SetTextColor(0.50, 0.58, 0.68, 0.85)
	placeholderLabel = ph

	eb:SetScript("OnTextChanged", function()
		if not isOpen then
			-- Guard against late async paste after user pressed B to close!
			if eb.GetText and eb:GetText() ~= "" then
				eb:SetText("")
			end
			return
		end
		mod:UpdateVisualState()
	end)
	eb:SetScript("OnEnterPressed", function()
		if debounced("SEND") then mod:SendCurrentText() end
	end)
	eb:SetScript("OnEscapePressed", function()
		if debounced("CANCEL") then mod:CloseVoiceBar() end
	end)
	eb:SetScript("OnTabPressed", function()
		if debounced("NEXT_CHAN") then
			mod:CycleChannel(IsShiftKeyDown and IsShiftKeyDown() and -1 or 1)
		end
	end)
	eb:SetScript("OnGamePadButtonDown", function(_, button)
		mod:HandlePadKeyDown(button)
	end)
	eb:SetScript("OnGamePadButtonUp", function(_, button)
		mod:HandlePadKeyUp(button)
	end)
	eb:SetScript("OnKeyDown", function(_, key)
		if type(key) == "string" and key:sub(1, 3) == "PAD" then
			mod:HandlePadKeyDown(key)
		end
	end)
	eb:SetScript("OnKeyUp", function(_, key)
		if type(key) == "string" and key:sub(1, 3) == "PAD" then
			mod:HandlePadKeyUp(key)
		end
	end)
	editBox = eb

	-- Slim translucent keycap hint strip directly attached to the bar
	local hs = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate")
	hs:SetHeight(18)
	hs:EnableMouse(false)
	if hs.SetBackdrop then
		hs:SetBackdrop({
			bgFile = [[Interface\ChatFrame\ChatFrameBackground]],
		})
		hs:SetBackdropColor(0.02, 0.04, 0.07, 0.78)
	end
	local hLbl = hs:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hLbl:SetPoint("LEFT", hs, "LEFT", 6, 0)
	hLbl:SetPoint("RIGHT", hs, "RIGHT", -6, 0)
	hLbl:SetJustifyH("LEFT")
	hLbl:SetText("|cff66ddff[按住R3]|r说话  |cff66ddff[A]|r发送  |cff66ddff[Y]|r清空  |cff66ddff[LB/RB]|r频道  |cff66ddff[↑↓]|r密语/历史  |cff66ddff[B]|r关闭")
	hintStrip = hs
	hintLabel = hLbl

	self:ApplyFrameLayout()
end

-- Corner microphone button on Chatter chat windows (mirrors CopyChat.lua zero-taint pattern)
local function syncCornerButton(cf)
	local btn = frameToCornerBtn[cf]
	if not btn then return end
	local profile = mod.db and mod.db.profile
	if mod:IsEnabled() and profile and profile.showCornerIcon ~= false and cf:IsShown() and not Chatter.IsCombatLog(cf) then
		btn:Show()
	else
		btn:Hide()
	end
end

function mod:EnsureCornerButton(cf)
	if not cf or Chatter.IsCombatLog(cf) then return nil end
	if frameToCornerBtn[cf] then return frameToCornerBtn[cf] end

	local btn = CreateFrame("Button", nil, UIParent)
	btn:SetFrameStrata(cf:GetFrameStrata() or "LOW")
	btn:SetFrameLevel((cf:GetFrameLevel() or 1) + 5)
	-- Offset 15px left of CopyChat's BOTTOMRIGHT (0, -5) icon so both coexist cleanly
	btn:SetPoint("BOTTOMRIGHT", cf, "BOTTOMRIGHT", -15, -5)
	btn:SetSize(11, 11)
	btn:SetNormalTexture(MIC_ICON_TEXTURE)
	btn:SetAlpha(0.55)
	btn:SetHighlightTexture([[Interface\Buttons\ButtonHilight-Square]])
	btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	btn:SetScript("OnClick", function(_, mouseBtn)
		if mouseBtn == "RightButton" then
			if AceConfigDialog then
				AceConfigDialog:SetDefaultSize("Chatter", 500, 550)
				AceConfigDialog:Open("Chatter")
				pcall(AceConfigDialog.SelectGroup, AceConfigDialog, "Chatter", "modules", "Gamepad_Voice_Input")
			else
				Chatter:OpenConfig()
			end
		else
			if isOpen and dockedChatFrame == cf then
				mod:CloseVoiceBar()
			else
				mod:OpenVoiceBar(cf)
			end
		end
	end)
	btn:SetScript("OnEnter", function(self)
		self:SetSize(26, 26)
		self:SetAlpha(1.0)
		if GameTooltip then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:ClearLines()
			GameTooltip:AddLine("|cff55ddffChatter 手柄语音输入|r")
			GameTooltip:AddLine("左键：打开/关闭聊天框语音输入栏", 0.85, 0.9, 0.95)
			GameTooltip:AddLine("手柄：非战斗按住 R3 说话，松手自动上屏", 0.55, 0.92, 0.68)
			GameTooltip:AddLine("右键：打开语音输入设置", 0.7, 0.75, 0.82)
			GameTooltip:Show()
		end
	end)
	btn:SetScript("OnLeave", function(self)
		self:SetSize(11, 11)
		self:SetAlpha(0.55)
		if GameTooltip then GameTooltip:Hide() end
	end)
	btn:Hide()

	cornerBtnOwner[btn] = cf
	frameToCornerBtn[cf] = btn
	table.insert(cornerButtons, btn)

	if not self:IsHooked(cf, "OnShow") then
		self:SecureHookScript(cf, "OnShow", syncCornerButton)
	end
	if not self:IsHooked(cf, "OnHide") then
		self:SecureHookScript(cf, "OnHide", syncCornerButton)
	end
	syncCornerButton(cf)
	return btn
end

function mod:RefreshAllCornerButtons()
	for i = 1, (_G.NUM_CHAT_WINDOWS or 10) do
		local cf = _G["ChatFrame" .. i]
		if cf and not Chatter.IsCombatLog(cf) then
			self:EnsureCornerButton(cf)
			syncCornerButton(cf)
		end
	end
	for _, name in ipairs(self.TempChatFrames or {}) do
		local cf = _G[name]
		if cf and not Chatter.IsCombatLog(cf) then
			self:EnsureCornerButton(cf)
			syncCornerButton(cf)
		end
	end
end

function mod:Decorate(frame)
	if frame and not Chatter.IsCombatLog(frame) then
		self:EnsureCornerButton(frame)
		syncCornerButton(frame)
	end
end

function mod:OnChatTabSelected(_, chatFrame)
	if not isOpen or not voiceFrame then return end
	local cf = chatFrame or getActiveChatFrame()
	if cf and not Chatter.IsCombatLog(cf) then
		local profile = self.db and self.db.profile or defaults.profile
		if profile.syncTabChannel ~= false then
			local inferred = detectChatFrameChannelKey(cf)
			if inferred then
				currentChannelKey = inferred
			end
		end
		self:ApplyFrameLayout(cf)
		self:UpdateVisualState()
	end
end

--------------------------------------------------------------------------------
-- Actions: PTT Press/Release, Open, Clear, Cycle, Send, Close
--------------------------------------------------------------------------------
function mod:OpenVoiceBar(targetChatFrame, fromHold)
	if not self:IsEnabled() then
		Chatter:Print("手柄语音输入模块已禁用，请在 /chatter 模块中启用。")
		return false
	end
	if inCombat() then
		return false
	end

	self:EnsureVoiceFrame()
	if not voiceFrame or not editBox then return false end

	local cf = targetChatFrame or getActiveChatFrame()
	local profile = self.db and self.db.profile or defaults.profile

	local tabChan = (profile.syncTabChannel ~= false) and detectChatFrameChannelKey(cf) or nil
	if tabChan then
		currentChannelKey = tabChan
	elseif profile.rememberLastChannel ~= false and type(profile.lastChannelKey) == "string" then
		currentChannelKey = profile.lastChannelKey
	else
		currentChannelKey = "AUTO"
	end

	isOpen = true
	isHoldingPTT = fromHold and true or false
	isSending = false
	historyCursor = 0

	-- Always start completely clean so previous cancelled text can NEVER leak into a new session!
	editBox:SetText("")
	self:ApplyFrameLayout(cf)
	self:ApplyModalBindings()
	voiceFrame:Show()
	editBox:SetFocus()
	self:UpdateVisualState()
	return true
end

function mod:OnGamepadTriggerDown()
	if inCombat() or not self:IsEnabled() then return false end
	if not isOpen then
		return self:OpenVoiceBar(nil, true)
	end

	isHoldingPTT = true
	local profile = self.db and self.db.profile or defaults.profile
	if editBox then
		-- By default overwrite previous unsent text when pressing R3 again to re-speak cleanly
		if not profile.appendOnRehold then
			editBox:SetText("")
		end
		editBox:SetFocus()
	end
	self:UpdateVisualState()
	return true
end

function mod:OnGamepadTriggerUp()
	if not isOpen then return false end
	isHoldingPTT = false
	if editBox and editBox.SetFocus then
		editBox:SetFocus()
	end
	local cur = (editBox and editBox.GetText and editBox:GetText()) or ""
	if not Chatter.IsSecretValue(cur) and cur == "" then
		self:UpdateVisualState("|cffffcc66● 识别上屏中…|r")
		if _G.C_Timer and _G.C_Timer.After then
			local epochSnap = closeEpoch
			_G.C_Timer.After(0.9, function()
				if isOpen and not isHoldingPTT and closeEpoch == epochSnap then
					mod:UpdateVisualState()
				end
			end)
		end
	else
		self:UpdateVisualState()
	end
	return true
end

function mod:ToggleVoiceBar()
	if isOpen then
		return self:CloseVoiceBar()
	end
	return self:OpenVoiceBar(nil, false)
end

function mod:CloseVoiceBar()
	closeEpoch = closeEpoch + 1
	local myEpoch = closeEpoch
	isOpen = false
	isHoldingPTT = false
	isSending = false

	if editBox then
		if editBox.SetText then editBox:SetText("") end
		if editBox.ClearFocus then editBox:ClearFocus() end
	end
	if voiceFrame then
		voiceFrame:Hide()
	end
	self:ClearModalBindings()

	-- Multi-tick post-flush guarantees any in-flight clipboard paste arriving right as B is pressed is wiped
	if _G.C_Timer and _G.C_Timer.After then
		local function wipeIfClosed()
			if not isOpen and closeEpoch == myEpoch and editBox then
				editBox:SetText("")
			end
		end
		_G.C_Timer.After(0.06, wipeIfClosed)
		_G.C_Timer.After(0.25, wipeIfClosed)
	end
	return true
end

function mod:ClearCurrentText()
	if not isOpen or not editBox then return end
	historyCursor = 0
	editBox:SetText("")
	editBox:SetFocus()
	self:UpdateVisualState("|cffffcc55已清空|r")
end

function mod:CycleChannel(delta)
	if not isOpen then return end
	local _, idx, list = self:ResolveCurrentEntry()
	if #list <= 1 then
		self:UpdateVisualState()
		return
	end
	local nextIdx = ((idx - 1 + (delta or 1)) % #list) + 1
	currentChannelKey = list[nextIdx].key
	if self.db and self.db.profile and self.db.profile.rememberLastChannel ~= false then
		self.db.profile.lastChannelKey = currentChannelKey
	end
	self:UpdateVisualState()
end

function mod:CycleContextUpDown(delta)
	if not isOpen or not editBox then return end
	local entry = self:ResolveCurrentEntry()
	if entry and entry.key == "WHISPER_REPLY" and #recentWhispers > 1 then
		whisperCursor = ((whisperCursor - 1 + (delta or 1)) % #recentWhispers) + 1
		self:UpdateVisualState()
		return
	end
	if #sentHistory == 0 then
		self:UpdateVisualState("|cff8899aa无历史|r")
		return
	end
	if historyCursor == 0 then
		historyCursor = (delta and delta < 0) and 1 or #sentHistory
	else
		historyCursor = ((historyCursor - 1 + (delta or 1)) % #sentHistory) + 1
	end
	local msg = sentHistory[historyCursor] or ""
	editBox:SetText(msg)
	if editBox.SetCursorPosition then
		editBox:SetCursorPosition(#msg)
	end
	self:UpdateVisualState(string.format("|cff88ccff历史%d/%d|r", historyCursor, #sentHistory))
end

function mod:SendCurrentText()
	if not isOpen or not editBox or isSending then return false end
	local raw = editBox:GetText()
	if Chatter.IsSecretValue(raw) or type(raw) ~= "string" then
		raw = ""
	end
	local msg = trimText(raw)
	if msg == "" then
		editBox:SetFocus()
		self:UpdateVisualState("|cffffaa44按住R3说话|r")
		return false
	end

	isSending = true
	local entry = self:ResolveCurrentEntry()
	local chatType = entry.chatType or "SAY"
	local target = entry.target

	Chatter.SendChatMessage(msg, chatType, nil, target)

	if sentHistory[1] ~= msg then
		table.insert(sentHistory, 1, msg)
		while #sentHistory > MAX_SENT_HISTORY do
			table.remove(sentHistory)
		end
	end

	self:CloseVoiceBar()
	return true
end

--------------------------------------------------------------------------------
-- Events, Menu Hook, Slash Commands & AceConfig Options
--------------------------------------------------------------------------------
function mod:CHAT_MSG_WHISPER(_, _, author)
	recordRecentWhisper(author)
	if isOpen then self:UpdateVisualState() end
end

function mod:CHAT_MSG_WHISPER_INFORM(_, _, recipient)
	recordRecentWhisper(recipient)
	if isOpen then self:UpdateVisualState() end
end

function mod:PLAYER_REGEN_DISABLED()
	if isOpen then
		self:CloseVoiceBar()
	end
end

function mod:PLAYER_REGEN_ENABLED()
	if pendingModalClear then
		self:ClearModalBindings()
	end
	if pendingTriggerSync then
		self:SyncTriggerBinding()
	end
end

function mod:PLAYER_TARGET_CHANGED()
	if isOpen then self:UpdateVisualState() end
end

local tabMenus = {}
function mod:Menu(chatTab)
	if not chatTab or not chatTab.GetID then return nil end
	local id = chatTab:GetID()
	local cf = id and _G["ChatFrame" .. id]
	if not cf or Chatter.IsCombatLog(cf) then return nil end
	local info = tabMenus[id]
	if not info then
		info = {
			text = L["Gamepad Voice Input"],
			notCheckable = 1,
			func = function() mod:OpenVoiceBar(cf, false) end,
		}
		tabMenus[id] = info
	end
	return info
end

function mod:PrintVoiceStatus()
	local profile = self.db and self.db.profile or defaults.profile
	local trigLabel = TRIGGER_KEY_VALUES[profile.triggerKey or "PADRSTICK"] or tostring(profile.triggerKey)
	local attachLabel = ATTACH_VALUES[self:ResolveAttachMode()] or "BOTTOM"
	local list = self:BuildChannelList()
	local labels = {}
	for _, item in ipairs(list) do
		labels[#labels + 1] = item.label
	end
	Chatter:Print("手柄语音输入:", self:IsEnabled() and "开启" or "关闭",
		"| 位置:", attachLabel,
		"| 触发键:", trigLabel)
	Chatter:Print("当前可切频道 (" .. #labels .. "):", table.concat(labels, " "))
end

function mod:HandleSlashCommand(input)
	local cmd, rest = (type(input) == "string" and input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = (cmd or ""):lower()

	if cmd == "" or cmd == "open" or cmd == "toggle" then
		self:ToggleVoiceBar()
	elseif cmd == "close" or cmd == "hide" then
		self:CloseVoiceBar()
	elseif cmd == "status" then
		self:PrintVoiceStatus()
	elseif cmd == "key" then
		local upper = (rest or ""):upper()
		if TRIGGER_KEY_VALUES[upper] then
			self.db.profile.triggerKey = upper
			self.db.profile.autoBindTrigger = (upper ~= "NONE")
			self:SyncTriggerBinding()
			Chatter:Print("手柄语音呼出键已设为:", TRIGGER_KEY_VALUES[upper])
		else
			Chatter:Print("用法: /cv key <PADRSTICK|PADLSTICK|PADBACK|NONE>")
		end
	else
		Chatter:Print("命令: /cv (打开/关闭) | /cv status | /cv key <PADRSTICK|PADLSTICK|PADBACK|NONE>")
	end
end

function mod:OnInitialize()
	self.db = Chatter.db:RegisterNamespace("GamepadVoice", defaults)
end

function mod:OnEnable()
	self:RegisterEvent("CHAT_MSG_WHISPER")
	self:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
	self:RegisterEvent("PLAYER_REGEN_DISABLED")
	self:RegisterEvent("PLAYER_REGEN_ENABLED")
	self:RegisterEvent("PLAYER_TARGET_CHANGED")

	if _G.FCFDock_SelectWindow and not self:IsHooked("FCFDock_SelectWindow") then
		self:SecureHook("FCFDock_SelectWindow", "OnChatTabSelected")
	end

	Chatter:AddMenuHook(self, "Menu")
	self:RefreshAllCornerButtons()

	if not self.slashRegistered then
		self:RegisterChatCommand("cv", "HandleSlashCommand")
		self:RegisterChatCommand("cvoice", "HandleSlashCommand")
		self.slashRegistered = true
	end

	self:SyncTriggerBinding()
end

function mod:OnDisable()
	self:CloseVoiceBar()
	Chatter:RemoveMenuHook(self)
	for _, btn in ipairs(cornerButtons) do
		btn:Hide()
	end
	self:SyncTriggerBinding()
end

function mod:Info()
	return L["Zero-taint voice input bar docked directly onto Chatter's chat window. Hold R3 with ChatterVoice.app running to speak, release R3 to paste, A to send, B to clear & close."]
end

local options
function mod:GetOptions()
	if not options then
		options = {
			openNow = {
				type = "execute",
				name = L["Open Voice Input Bar"],
				desc = L["Open the docked voice input bar on the active chat window (out of combat)."],
				order = 20,
				func = function() mod:OpenVoiceBar(nil, false) end,
			},
			attach = {
				type = "select",
				name = L["Attach to..."],
				desc = L["Dock the voice input bar directly onto Chatter's active chat window or float freely."],
				order = 21,
				values = ATTACH_VALUES,
				get = function() return mod.db.profile.attach or "BOTTOM" end,
				set = function(_, v)
					mod.db.profile.attach = v
					mod:ApplyFrameLayout()
				end,
			},
			showCornerIcon = {
				type = "toggle",
				name = L["Show voice icon on chat window"],
				desc = L["Show a small microphone button at the bottom-right corner of Chatter chat windows."],
				width = "double",
				order = 22,
				get = function() return mod.db.profile.showCornerIcon ~= false end,
				set = function(_, v)
					mod.db.profile.showCornerIcon = v and true or false
					mod:RefreshAllCornerButtons()
				end,
			},
			syncTabChannel = {
				type = "toggle",
				name = L["Sync channel with active chat tab"],
				desc = L["Automatically select Guild, Party, Raid, or Whisper when opening voice input on a dedicated chat tab."],
				width = "double",
				order = 23,
				get = function() return mod.db.profile.syncTabChannel ~= false end,
				set = function(_, v)
					mod.db.profile.syncTabChannel = v and true or false
				end,
			},
			autoBindTrigger = {
				type = "toggle",
				name = L["Auto-bind GamePad trigger out of combat"],
				desc = L["Automatically bind the selected controller button out of combat and release it immediately when entering combat."],
				width = "double",
				order = 30,
				get = function() return mod.db.profile.autoBindTrigger ~= false end,
				set = function(_, v)
					mod.db.profile.autoBindTrigger = v and true or false
					mod:SyncTriggerBinding()
				end,
			},
			triggerKey = {
				type = "select",
				name = L["GamePad Trigger Button"],
				desc = L["Controller button held down to speak (Push-to-Talk) out of combat."],
				order = 31,
				values = TRIGGER_KEY_VALUES,
				get = function() return mod.db.profile.triggerKey or "PADRSTICK" end,
				set = function(_, v)
					mod.db.profile.triggerKey = v
					mod:SyncTriggerBinding()
				end,
			},
			appendOnRehold = {
				type = "toggle",
				name = L["Append when holding R3 again"],
				desc = L["When disabled (default), holding R3 again replaces unsent text so re-speaking never concatenates old words."],
				width = "double",
				order = 32,
				get = function() return mod.db.profile.appendOnRehold == true end,
				set = function(_, v)
					mod.db.profile.appendOnRehold = v and true or false
				end,
			},
			smartChannelFilter = {
				type = "toggle",
				name = L["Only cycle available channels"],
				desc = L["Skip Party/Raid/Guild when not currently in a group or guild, and automatically add Reply Whisper or Friendly Target Whisper."],
				width = "double",
				order = 40,
				get = function() return mod.db.profile.smartChannelFilter ~= false end,
				set = function(_, v)
					mod.db.profile.smartChannelFilter = v and true or false
					if isOpen then mod:UpdateVisualState() end
				end,
			},
			includeCustomChannels = {
				type = "toggle",
				name = L["Include joined numbered channels"],
				desc = L["Include joined public/world channels (such as [1. General] or World channel) at the end of the channel cycle."],
				width = "double",
				order = 41,
				get = function() return mod.db.profile.includeCustomChannels ~= false end,
				set = function(_, v)
					mod.db.profile.includeCustomChannels = v and true or false
					if isOpen then mod:UpdateVisualState() end
				end,
			},
			fontSize = {
				type = "range",
				name = L["Font size"],
				desc = L["Font size"],
				min = 12,
				max = 24,
				step = 1,
				order = 50,
				get = function() return mod.db.profile.fontSize or 15 end,
				set = function(_, v)
					mod.db.profile.fontSize = v
					mod:ApplyFrameLayout()
				end,
			},
		}
	end
	return options
end

_G.Chatter_ToggleGamepadVoice = function()
	mod:ToggleVoiceBar()
end
