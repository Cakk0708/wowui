local addon, private = ...
local Chatter = LibStub("AceAddon-3.0"):NewAddon(addon, "AceConsole-3.0", "AceHook-3.0", "AceTimer-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale(addon)
local AceConfig = LibStub("AceConfig-3.0")
local AceConfigDialog = LibStub("AceConfigDialog-3.0")
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent


local issecretvalue = _G.issecretvalue

function Chatter.IsForever()
  local toc = _G.GetBuildInfo and select(4, _G.GetBuildInfo())
  return type(toc) == "number" and toc >= 16000 and toc < 20000
end

function Chatter.IsClassic()
  return WOW_PROJECT_ID == WOW_PROJECT_CLASSIC
end

function Chatter.IsBCC()
  return WOW_PROJECT_ID == WOW_PROJECT_BURNING_CRUSADE_CLASSIC
end

function Chatter.IsRetail()
  return WOW_PROJECT_ID == WOW_PROJECT_MAINLINE or Chatter.IsForever()
end

function Chatter.IsSecretValue(val)
  if type(issecretvalue) == "function" then
    local ok, res = pcall(issecretvalue, val)
    if ok and res then
      return true
    end
  end
  return false
end

function Chatter.SendChatMessage(msg, chatType, language, target)
  if C_ChatInfo and C_ChatInfo.SendChatMessage then
    return C_ChatInfo.SendChatMessage(msg, chatType, language, target)
  elseif _G.SendChatMessage then
    return _G.SendChatMessage(msg, chatType, language, target)
  end
end

function Chatter.AddMessageEventFilter(event, fn)
  if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
    return ChatFrameUtil.AddMessageEventFilter(event, fn)
  elseif _G.ChatFrame_AddMessageEventFilter then
    return _G.ChatFrame_AddMessageEventFilter(event, fn)
  end
end

function Chatter.RemoveMessageEventFilter(event, fn)
  if ChatFrameUtil and ChatFrameUtil.RemoveMessageEventFilter then
    return ChatFrameUtil.RemoveMessageEventFilter(event, fn)
  elseif _G.ChatFrame_RemoveMessageEventFilter then
    return _G.ChatFrame_RemoveMessageEventFilter(event, fn)
  end
end

local options = {
	type = "group",
	args = {
		defaultArgs = {
			type = "group",
			name = L["Chatter"],
			args = {
				aceConfig = {
					type = "execute",
					name = L["Standalone Config"],
					desc = L["Open a standalone config window. You might consider installing |cffffff00BetterBlizzOptions|r to make the Blizzard UI options panel resizable."],
					func = function()
						AceConfigDialog:SetDefaultSize("Chatter", 500, 550)
						AceConfigDialog:Open("Chatter")
					end
				}
			}
		},
		config = {
			type = "execute",
			guiHidden = true,
			name = L["Configure"],
			desc = L["Configure"],
			func = Chatter.OpenConfig
		},
		modules = {
			type = "group",
			name = L["Modules"],
			desc = L["Modules"],
			args = {}
		}
	}
}

local defaults = {
	profile = {
		modules = {
			["Disable Fading"] = false,
			["Chat Autolog"] = false,
			["Automatic Whisper Windows"] = false,
			["Server Positioning"] = false,
		}
	}
}
--[[
	Creating a prototype for a Decorate/UnDecorate function
	Adding these in so after everything is loaded we can post decorate/undecorate the popup frames
--]]
local proto = {
	Decorate = function(self,chatframe) end,
	Popout = function(self,chatframe,srcChatFrame) end,
	TempChatFrames = {},
	AddTempChat = function(self,name) table.insert(self.TempChatFrames,name) end,
	AlwaysDecorate = function(self,chatframe) end,
}

Chatter:SetDefaultModulePrototype(proto)
Chatter:SetDefaultModuleState(false)

local optionFrames = {}
local ACD3 = LibStub("AceConfigDialog-3.0")

function Chatter:OnInitialize()
	self.db = LibStub("AceDB-3.0"):New("ChatterDB", defaults, "Default")

	LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable("Chatter", options)
	LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable("ChatterModules", options.args.modules)

	for k, v in self:IterateModules() do
		options.args.modules.args[k:gsub(" ", "_")] = {
			type = "group",
			name = (v.modName or k),
			args = nil
		}
		local t
		if v.GetOptions then
			t = v:GetOptions()
			t.settingsHeader = {
				type = "header",
				name = L["Settings"],
				order = 12
			}
		end
		t = t or {}
		t.toggle = {
			type = "toggle",
			name = v.toggleLabel or (L["Enable "] .. (v.modName or k)),
			width = "double",
			desc = v.Info and v:Info() or (L["Enable "] .. (v.modName or k)),
			order = 11,
			get = function()
				return Chatter.db.profile.modules[k] ~= false or false
			end,
			set = function(info, v)
				Chatter.db.profile.modules[k] = v
				if v then
					Chatter:EnableModule(k)
					-- L["Module"]
					Chatter:Print(L["Enabled"], k, L["Module"])
				else
					Chatter:DisableModule(k)
					Chatter:Print(L["Disabled"], k, L["Module"])
				end
			end
		}
		t.header = {
			type = "header",
			name = v.modName or k,
			order = 9
		}
		if v.Info then
			t.description = {
				type = "description",
				name = v:Info() .. "\n\n",
				order = 10
			}
		end
		options.args.modules.args[k:gsub(" ", "_")].args = t
	end

	self:RegisterChatCommand("chatter", "OpenConfig")

	self.db.RegisterCallback(self, "OnProfileChanged", "SetUpdateConfig")
	self.db.RegisterCallback(self, "OnProfileCopied", "SetUpdateConfig")
	self.db.RegisterCallback(self, "OnProfileReset", "SetUpdateConfig")

	self:AddMenuHook(self, {
		text = L["Chatter Settings"],
		func = Chatter.OpenConfig,
		notCheckable = 1
	})
	if _G.Menu and _G.Menu.ModifyMenu then
		self:InitModernTabMenu()
	elseif _G.FCF_Tab_OnClick then
		self:RawHook("FCF_Tab_OnClick", true)
	end
	if _G.FCF_OpenTemporaryWindow then
		self:RawHook("FCF_OpenTemporaryWindow", true)
	end
	pcall(ACD3.AddToBlizOptions, ACD3, "Chatter", "Chatter")
end

do
	local info = {}
	local menuHooks = {}
	local modernMenuHooked = false

	function Chatter:AddMenuHook(module, hook)
		menuHooks[module] = hook
	end

	function Chatter:RemoveMenuHook(module)
		menuHooks[module] = nil
	end

	function Chatter:InitModernTabMenu()
		if modernMenuHooked then return end
		modernMenuHooked = true
		pcall(_G.Menu.ModifyMenu, "MENU_CHAT_TAB", function(owner, rootDescription, contextData)
			for module, v in pairs(menuHooks) do
				local menu
				if type(v) == "table" then
					menu = v
				elseif type(module[v]) == "function" then
					menu = module[v](module, owner)
				end
				if menu and menu.text then
					rootDescription:CreateButton(menu.text, function()
						if menu.func then
							menu.func(owner)
						end
					end)
				end
			end
		end)
	end

	function Chatter:FCF_Tab_OnClick(...)
		self.hooks.FCF_Tab_OnClick(...)
		if not _G.UIDropDownMenu_AddButton then return end
		for module, v in pairs(menuHooks) do
			local menu
			if type(v) == "table" then
				menu = v
			else
				menu = module[v](module, ...)
			end
			if menu then
				_G.UIDropDownMenu_AddButton(menu)
			end
		end
	end
end

function Chatter:FCF_OpenTemporaryWindow(chatType, chatTarget, sourceChatFrame, selectWindow)
	local frame = self.hooks.FCF_OpenTemporaryWindow(chatType, chatTarget, sourceChatFrame, selectWindow)
	if frame then
		for k, v in self:IterateModules() do
			if not frame.isDecorated then
				v:AddTempChat(frame:GetName())
			end
			if v:IsEnabled() and not frame.isDecorated then
				v:Decorate(frame)
			end
			if v:IsEnabled() then
				v:Popout(frame,sourceChatFrame or DEFAULT_CHAT_FRAME)
			end
			v:AlwaysDecorate(frame)
		end
		frame.isDecorated = true
	end
	FCFDock_ForceReanchoring(GENERAL_CHAT_DOCK)
	return frame
end

function Chatter:OpenConfig(input)
    options.args.defaultArgs.guiHidden = true
    AceConfigDialog:SetDefaultSize("Chatter", 500, 550)
    AceConfigDialog:Open("Chatter")
end

do
	local timer, t = nil, 0
	local function update(frame, arg1)
		t = t + arg1
		if t > 0.5 then
			timer:SetScript("OnUpdate", nil)
			Chatter:UpdateConfig()
		end
	end
	function Chatter:SetUpdateConfig()
		t = 0
		timer = timer or CreateFrame("Frame", nil, UIParent)
		timer:SetScript("OnUpdate", update)
	end
end

function Chatter:UpdateConfig()
	for k, v in self:IterateModules() do
		if v:IsEnabled() then
			v:Disable()
			v:Enable()
		end
	end
end

function Chatter:OnEnable()
	if not self.db.profile.welcomeMessaged then
		self:Print(L["Welcome to Chatter! Type /chatter to configure."])
		self.db.profile.welcomeMessaged = true
	end

	for k, v in self:IterateModules() do
		if self.db.profile.modules[k] ~= false then
			v:Enable()
		end
	end

	if not options.args.Profiles then
        options.args.Profiles = LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db)
	end
end

function Chatter:OnDisable()
end
